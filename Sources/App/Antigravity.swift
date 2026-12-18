import Foundation

// MARK: - Antigravity (local `agy --hub` RPC)
// Each running hub writes ~/.gemini/antigravity/daemon/hub_<port>.json {pid, httpPort, csrfToken, ...} and serves
// Connect-JSON on 127.0.0.1:<httpPort>. The hub holds the Google login and fetches quota itself; we never touch it.

/// RetrieveUserQuotaSummary body (what agy's /usage shows: groups of 5h/weekly buckets), else GetUserStatus body
/// (per-model clientModelConfigs[].quotaInfo). Disabled and count-based (remainingAmount) buckets are skipped.
func parseAntigravityLimits(data: Data, now: Date) -> [Limit] {
    guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
    func used(_ remaining: Double) -> Double { min(100, max(0, (1 - remaining) * 100)) }
    func date(_ v: Any?) -> Date? { (v as? String).flatMap(parseISODate) }
    if let groups = (obj["response"] as? [String: Any])?["groups"] as? [[String: Any]] {
        return groups.flatMap { g in
            (g["buckets"] as? [[String: Any]] ?? []).compactMap { b -> Limit? in
                guard b["disabled"] as? Bool != true, let remaining = b["remainingFraction"] as? Double else { return nil }
                let window = (b["window"] as? String).map { ["weekly": "Week", "daily": "Day"][$0.lowercased()] ?? $0 } ?? ""
                let name = g["displayName"] as? String ?? b["displayName"] as? String ?? ""
                let label = [name, window].filter { !$0.isEmpty }.joined(separator: " ")
                let length = (b["window"] as? String).flatMap {
                    (["5h": 5 * 3600, "weekly": 7 * 86400, "daily": 86400] as [String: TimeInterval])[$0.lowercased()]
                }
                return makeLimit(label, used: used(remaining), resetsAt: date(b["resetTime"]), window: length, now: now)
            }
        }
    }
    let modelData = (obj["userStatus"] as? [String: Any])?["cascadeModelConfigData"] as? [String: Any]
    return (modelData?["clientModelConfigs"] as? [[String: Any]] ?? []).compactMap { c in
        guard c["disabled"] as? Bool != true, let label = c["label"] as? String,
              let q = c["quotaInfo"] as? [String: Any] else { return nil }
        // proto3 JSON drops a 0 float, so quotaInfo without remainingFraction means none left.
        return makeLimit(label, used: used(q["remainingFraction"] as? Double ?? 0), resetsAt: date(q["resetTime"]), window: nil, now: now)
    }
}

/// The hub answers both RPCs with "...You are not logged into Antigravity." when signed out.
private func antigravitySignedOut(_ data: Data) -> Bool { String(decoding: data, as: UTF8.self).contains("not logged in") }

private struct AntigravityHub: Decodable { let pid: Int32; let httpPort: Int; let csrfToken: String }

/// Hubs whose process is alive; a crashed hub leaves its discovery file behind.
private func antigravityHubs() -> [AntigravityHub] {
    let dir = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".gemini/antigravity/daemon")
    return ((try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? [])
        .filter { $0.lastPathComponent.hasPrefix("hub_") && $0.pathExtension == "json" }
        .compactMap { try? JSONDecoder().decode(AntigravityHub.self, from: Data(contentsOf: $0)) }
        .filter { kill($0.pid, 0) == 0 }
}

/// Body of any HTTP answer (error bodies say "not logged in"), nil when the hub can't be reached.
private func antigravityCall(_ hub: AntigravityHub, _ method: String) async -> Data? {
    let url = URL(string: "http://127.0.0.1:\(hub.httpPort)/exa.language_server_pb.LanguageServerService/\(method)")!
    var req = URLRequest(url: url, timeoutInterval: 5)
    req.httpMethod = "POST"
    req.httpBody = Data("{}".utf8)
    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    req.setValue("1", forHTTPHeaderField: "Connect-Protocol-Version")
    req.setValue(hub.csrfToken, forHTTPHeaderField: "x-codeium-csrf-token")
    return try? await URLSession.shared.data(for: req).0
}

/// Shown when the hub runs but has no Google login; the popover offers a sign-in button for it.
let antigravityNotSignedIn = "Antigravity: not signed in"

func fetchAntigravity(previous: [Limit]) async -> ProviderUsage {
    // Kept numbers still respect resets that passed while we couldn't fetch.
    let previous = previous.map { makeLimit($0.label, used: $0.usedPercent, resetsAt: $0.resetsAt, window: $0.window, now: Date()) }
    func result(_ limits: [Limit], _ error: String?) -> ProviderUsage {
        ProviderUsage(name: "Antigravity", limits: limits, error: error, updatedAt: Date())
    }
    for hub in antigravityHubs() {
        guard let summary = await antigravityCall(hub, "RetrieveUserQuotaSummary") else { continue }
        if antigravitySignedOut(summary) { return result([], antigravityNotSignedIn) }
        var limits = parseAntigravityLimits(data: summary, now: Date())
        if limits.isEmpty, let status = await antigravityCall(hub, "GetUserStatus") {
            limits = parseAntigravityLimits(data: status, now: Date())
        }
        return limits.isEmpty ? result(previous, "Antigravity: no quota data") : result(limits, nil)
    }
    return result(previous, "Antigravity not running")
}

/// Parser checks, run by the unit tests. Fixtures follow agy 1.6.0's proto schema; the signed-out body is a real hub answer.
func antigravityChecks(_ check: (String, Bool) -> Void) {
    let now = Date(timeIntervalSince1970: 1797600000)  // 2026-12-18 13:20 UTC
    func near(_ a: Double?, _ b: Double) -> Bool { a.map { abs($0 - b) < 0.001 } ?? false }

    let summary = parseAntigravityLimits(data: Data(#"""
        {"response":{"groups":[
          {"displayName":"Gemini 3 Pro","buckets":[
            {"bucketId":"a","window":"5h","remainingFraction":0.75,"resetTime":"2026-12-18T21:00:00.123456789Z"},
            {"bucketId":"b","window":"weekly","remainingFraction":0.4,"resetTime":"2026-12-22T00:00:00Z"}]},
          {"displayName":"Claude Opus 4.5","buckets":[
            {"bucketId":"c","window":"5h","remainingFraction":0,"resetTime":"2026-12-18T21:00:00Z"},
            {"bucketId":"d","window":"weekly","remainingFraction":0.9,"resetTime":"2026-12-18T00:00:00Z"},
            {"bucketId":"e","window":"daily","remainingAmount":"12"},
            {"bucketId":"f","window":"5h","remainingFraction":1,"disabled":true}]}]},
         "overageInfo":{}}
        """#.utf8), now: now)
    check("antigravity summary labels/order, count + disabled buckets skipped",
          summary.map(\.label) == ["Gemini 3 Pro 5h", "Gemini 3 Pro Week", "Claude Opus 4.5 5h", "Claude Opus 4.5 Week"])
    check("antigravity summary used = (1 - remaining) * 100", summary.count == 4 && near(summary[0].usedPercent, 25)
          && near(summary[1].usedPercent, 60) && near(summary[2].usedPercent, 100))
    check("antigravity summary reset times", summary.count == 4 && near(summary[0].resetsAt?.timeIntervalSince1970, 1797627600.123)
          && near(summary[1].resetsAt?.timeIntervalSince1970, 1797897600))
    check("antigravity reset passed -> 0%, nil", summary.count == 4 && summary[3].usedPercent == 0 && summary[3].resetsAt == nil)
    check("antigravity summary windows: 5h, weekly, kept after reset", summary.map(\.window) == [18000, 604800, 18000, 604800])

    let models = parseAntigravityLimits(data: Data(#"""
        {"userStatus":{"cascadeModelConfigData":{"clientModelConfigs":[
          {"label":"Gemini 3 Pro (High)","modelOrAlias":{"model":"MODEL_X"},"quotaInfo":{"remainingFraction":0.8,"resetTime":"2026-12-18T21:00:00Z"}},
          {"label":"Claude Sonnet 4.5","quotaInfo":{"resetTime":"2026-12-18T21:00:00Z"}},
          {"label":"GPT-OSS 120B (Medium)"},
          {"label":"Old","disabled":true,"quotaInfo":{"remainingFraction":0.5}}]}}}
        """#.utf8), now: now)
    check("antigravity per-model labels, no-quota + disabled skipped", models.map(\.label) == ["Gemini 3 Pro (High)", "Claude Sonnet 4.5"])
    check("antigravity per-model used, missing fraction = exhausted", models.count == 2 && near(models[0].usedPercent, 20)
          && near(models[1].usedPercent, 100) && near(models[0].resetsAt?.timeIntervalSince1970, 1797627600))
    check("antigravity per-model window unknown", models.allSatisfy { $0.window == nil })

    let signedOut = Data(#"{"userStatus":{"cascadeModelConfigData":{"errorMessage":"error getting token source: You are not logged into Antigravity."}}}"#.utf8)
    check("antigravity signed-out body -> [] and detected", parseAntigravityLimits(data: signedOut, now: now).isEmpty && antigravitySignedOut(signedOut))
    check("antigravity garbage -> []", parseAntigravityLimits(data: Data("<html>".utf8), now: now).isEmpty)
}
