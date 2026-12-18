import Foundation

/// A window whose reset time already passed has started over: 0% used, next reset unknown, same length.
func makeLimit(_ label: String, used: Double, resetsAt: Date?, window: TimeInterval?, now: Date) -> Limit {
    if let r = resetsAt, r <= now { return Limit(label: label, usedPercent: 0, resetsAt: nil, window: window) }
    return Limit(label: label, usedPercent: used, resetsAt: resetsAt, window: window)
}

// MARK: - Codex (local session logs)

/// One rollout JSONL line -> limits, or nil unless it is a token_count event carrying rate_limits.
func parseCodexLimits(line: String, now: Date) -> [Limit]? {
    guard let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
          obj["type"] as? String == "event_msg",
          let payload = obj["payload"] as? [String: Any],
          payload["type"] as? String == "token_count",
          let rateLimits = payload["rate_limits"] as? [String: Any] else { return nil }
    let limits = ["primary", "secondary"].compactMap { key -> Limit? in
        guard let w = rateLimits[key] as? [String: Any], let used = w["used_percent"] as? Double else { return nil }
        let minutes = w["window_minutes"] as? Int ?? 0
        let label = minutes == 300 ? "5h" : minutes == 10080 ? "Week" : "\(minutes / 60)h"
        let resetsAt = (w["resets_at"] as? Double).map { Date(timeIntervalSince1970: $0) }
        return makeLimit(label, used: used, resetsAt: resetsAt, window: minutes > 0 ? Double(minutes * 60) : nil, now: now)
    }
    // Both windows null carries no information, so let the reader keep looking at older lines.
    return limits.isEmpty ? nil : limits
}

/// Last parse, keyed by the newest rollout's path, size and modification date. Codex only appends to its log, so an
/// unchanged key means nothing new and the once-a-minute refresh reads no file at all.
private var codexCache: (key: String, limits: [Limit])?
private let codexLock = NSLock()

/// Newest rate_limits found in the tails of the most recently modified ~/.codex/sessions rollouts.
func readCodexLimits(now: Date) -> [Limit]? {
    let keys: [URLResourceKey] = [.contentModificationDateKey, .fileSizeKey]
    let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex/sessions")
    let files = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: keys)?
        .compactMap { $0 as? URL } ?? [])
        .filter { $0.lastPathComponent.hasPrefix("rollout-") && $0.pathExtension == "jsonl" }
        .map { url -> (url: URL, date: Date, size: Int) in
            let v = try? url.resourceValues(forKeys: Set(keys))
            return (url, v?.contentModificationDate ?? .distantPast, v?.fileSize ?? 0)
        }
        .sorted { $0.date > $1.date }
    guard let newest = files.first else { return nil }
    let key = "\(newest.url.path)|\(newest.size)|\(newest.date.timeIntervalSince1970)"
    return codexLock.withLock {
        if let cache = codexCache, cache.key == key {
            return cache.limits.map { makeLimit($0.label, used: $0.usedPercent, resetsAt: $0.resetsAt, window: $0.window, now: now) }
        }
        for file in files.prefix(5) {
            // The latest event is usually in the last few KB; tool outputs can push it ~2 MB back.
            for tail in [512 * 1024, 8 * 1024 * 1024] {
                if let limits = lastCodexLimits(in: file.url, tail: UInt64(tail), now: now) {
                    codexCache = (key, limits)
                    return limits
                }
                if file.size <= tail { break }
            }
        }
        return nil
    }
}

private func lastCodexLimits(in url: URL, tail: UInt64, now: Date) -> [Limit]? {
    guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
    defer { try? h.close() }
    let size = (try? h.seekToEnd()) ?? 0
    try? h.seek(toOffset: size > tail ? size - tail : 0)
    let text = String(decoding: (try? h.readToEnd()) ?? Data(), as: UTF8.self)
    for line in text.split(separator: "\n").reversed() where line.contains("\"rate_limits\"") {
        if let limits = parseCodexLimits(line: String(line), now: now) { return limits }
    }
    return nil
}

func fetchCodex() async -> ProviderUsage {
    let limits = readCodexLimits(now: Date())
    return ProviderUsage(name: "Codex", limits: limits ?? [], error: limits == nil ? "No Codex sessions yet" : nil, updatedAt: Date())
}

// MARK: - Claude (OAuth usage endpoint)

let claudeExpired = "Claude login expired – run `claude` once to refresh"

/// Usage endpoint body -> limits. Prefers the `limits` array (session, weekly, per-model weekly such as Fable), in the
/// order the API gives. Falls back to the older top-level windows: every one with a numeric utilization, 5h and Week
/// first, then per-model ones alphabetically. extra_usage is spend, not a limit window.
func parseClaudeLimits(data: Data, now: Date) -> [Limit] {
    guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return [] }
    if let list = obj["limits"] as? [[String: Any]], !list.isEmpty {
        return list.compactMap { l in
            guard let used = l["percent"] as? Double else { return nil }
            let scope = l["scope"] as? [String: Any]
            func displayName(_ k: String) -> String? { (scope?[k] as? [String: Any])?["display_name"] as? String }
            let kind = l["kind"] as? String ?? ""
            let label = kind == "session" ? "5h" : kind == "weekly_all" ? "Week"
                : displayName("model") ?? displayName("surface") ?? claudeLabel((l["scope_key"] as? String) ?? kind)
            let window = (["session": 5 * 3600, "weekly_all": 7 * 86400, "weekly_scoped": 7 * 86400] as [String: TimeInterval])[kind]
            return makeLimit(label, used: used, resetsAt: (l["resets_at"] as? String).flatMap(parseISODate), window: window, now: now)
        }
    }
    func rank(_ k: String) -> Int { k == "five_hour" ? 0 : k == "seven_day" ? 1 : 2 }
    return obj.keys.filter { $0 != "extra_usage" }.sorted { (rank($0), $0) < (rank($1), $1) }.compactMap { key in
        guard let w = obj[key] as? [String: Any], let used = w["utilization"] as? Double else { return nil }
        let window: TimeInterval? = key.hasPrefix("five_hour") ? 5 * 3600 : key.hasPrefix("seven_day") ? 7 * 86400 : nil
        return makeLimit(claudeLabel(key), used: used, resetsAt: (w["resets_at"] as? String).flatMap(parseISODate), window: window, now: now)
    }
}

/// five_hour -> "5h", seven_day -> "Week", seven_day_fable -> "Fable", five_hour_opus -> "Opus 5h".
func claudeLabel(_ key: String) -> String {
    if key == "five_hour" { return "5h" }
    if key == "seven_day" { return "Week" }
    func pretty(_ s: Substring) -> String { s.replacingOccurrences(of: "_", with: " ").capitalized }
    if key.hasPrefix("seven_day_") { return pretty(key.dropFirst(10)) }
    if key.hasPrefix("five_hour_") { return pretty(key.dropFirst(10)) + " 5h" }
    return pretty(key[...])
}

func parseISODate(_ s: String) -> Date? {
    let f = ISO8601DateFormatter()
    // Some Foundation versions reject more than 3 fractional digits; the API sends 6.
    let trimmed = s.replacingOccurrences(of: #"(\.\d{3})\d+"#, with: "$1", options: .regularExpression)
    for options: ISO8601DateFormatter.Options in [[.withInternetDateTime, .withFractionalSeconds], [.withInternetDateTime]] {
        f.formatOptions = options
        if let d = f.date(from: s) ?? f.date(from: trimmed) { return d }
    }
    return nil
}

/// Claude Code's stored credentials JSON. Never printed, logged or stored.
private func keychainCredentials() -> Data? {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: "/usr/bin/security")
    p.arguments = ["find-generic-password", "-s", "Claude Code-credentials", "-w"]
    let out = Pipe()
    p.standardOutput = out
    p.standardError = FileHandle.nullDevice
    guard (try? p.run()) != nil else { return nil }
    let data = out.fileHandleForReading.readDataToEndOfFile()  // read before waiting, or a full pipe deadlocks
    p.waitUntilExit()
    return p.terminationStatus == 0 ? data : nil
}

func fetchClaude(previous: [Limit]) async -> ProviderUsage {
    // Kept numbers still respect resets that passed while we couldn't fetch.
    let previous = previous.map { makeLimit($0.label, used: $0.usedPercent, resetsAt: $0.resetsAt, window: $0.window, now: Date()) }
    func result(_ limits: [Limit], _ error: String?) -> ProviderUsage {
        ProviderUsage(name: "Claude", limits: limits, error: error, updatedAt: Date())
    }
    guard let raw = keychainCredentials(),
          let json = try? JSONSerialization.jsonObject(with: raw) as? [String: Any],
          let oauth = json["claudeAiOauth"] as? [String: Any],
          let token = oauth["accessToken"] as? String, !token.isEmpty
    else { return result([], "Claude Code login not found") }
    if let ms = oauth["expiresAt"] as? Double, Date(timeIntervalSince1970: ms / 1000) <= Date() {
        return result([], claudeExpired)
    }

    var req = URLRequest(url: URL(string: "https://api.anthropic.com/api/oauth/usage")!, timeoutInterval: 15)
    req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
    req.setValue("oauth-2025-04-20", forHTTPHeaderField: "anthropic-beta")
    req.setValue("application/json", forHTTPHeaderField: "Accept")
    guard let (data, response) = try? await URLSession.shared.data(for: req),
          let http = response as? HTTPURLResponse
    else { return result(previous, "Offline") }

    switch http.statusCode {
    case 200:
        // Last raw answer (usage numbers only, no token) next to usage.json, for debugging new limit windows.
        try? data.write(to: Snapshot.url.deletingLastPathComponent().appendingPathComponent("claude-usage-raw.json"))
        let limits = parseClaudeLimits(data: data, now: Date())
        return limits.isEmpty ? result(previous, "Unexpected response") : result(limits, nil)
    case 401, 403: return result([], claudeExpired)
    case 429: return result(previous, "Rate limited – will retry")
    default: return result(previous, "HTTP \(http.statusCode)")
    }
}

/// "resets in 2h 33m" / "6d 3h" / "12m"
func resetText(_ date: Date?, now: Date) -> String? {
    date.map { "resets in " + durationText($0.timeIntervalSince(now)) }
}
