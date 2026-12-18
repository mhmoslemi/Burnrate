import Foundation

@main enum Main {
    @MainActor static func main() {
        if CommandLine.arguments.contains("--selftest") { exit(selfTest() ? 0 : 1) }
        BurnrateApp.main()
    }

    /// Checks the pure parsers against inline fixtures, then prints what the real Codex reader finds (informational).
    static func selfTest() -> Bool {
        var failures = 0
        func check(_ ok: Bool, _ name: String) {
            print(ok ? "PASS" : "FAIL", name)
            if !ok { failures += 1 }
        }
        func near(_ a: Date?, _ epoch: Double) -> Bool { a.map { abs($0.timeIntervalSince1970 - epoch) < 0.01 } ?? false }

        // Codex: real line from this Mac (trimmed). resets_at 1797970293 = 2026-12-22 20:11:33Z.
        let codex = #"{"timestamp":"2026-12-18T18:54:08.607Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":9371403,"output_tokens":21674,"total_tokens":9393077},"model_context_window":258400},"rate_limits":{"limit_id":"codex","limit_name":null,"primary":{"used_percent":93.0,"window_minutes":10080,"resets_at":1797970293},"secondary":null,"credits":{"has_credits":false,"unlimited":false,"balance":null},"plan_type":"plus","rate_limit_reached_type":null}}}"#
        let before = Date(timeIntervalSince1970: 1797900000), after = Date(timeIntervalSince1970: 1798000000)
        let c1 = parseCodexLimits(line: codex, now: before)
        check(c1?.count == 1 && c1?[0].label == "Week" && c1?[0].usedPercent == 93 && near(c1?[0].resetsAt, 1797970293),
              "codex real fixture -> Week 93%")
        let c2 = parseCodexLimits(line: codex, now: after)
        check(c2?.count == 1 && c2?[0].usedPercent == 0 && c2?[0].resetsAt == nil, "codex reset passed -> 0%, nil")
        let both = #"{"type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":12.5,"window_minutes":300,"resets_at":1797910000},"secondary":{"used_percent":40,"window_minutes":120}}}}"#
        let c3 = parseCodexLimits(line: both, now: before)
        check(c3?.map(\.label) == ["5h", "2h"] && c3?[0].usedPercent == 12.5 && c3?[1].usedPercent == 40 && c3?[1].resetsAt == nil,
              "codex primary+secondary, labels 5h/2h")
        check(parseCodexLimits(line: #"{"type":"event_msg","payload":{"type":"token_count","rate_limits":null}}"#, now: before) == nil,
              "codex null rate_limits -> nil")
        check(parseCodexLimits(line: #"{"type":"response_item","payload":{"type":"message"}}"#, now: before) == nil, "codex other event -> nil")
        check(parseCodexLimits(line: #"{"type":"event_msg","payload":{"type":"token_count","rate"#, now: before) == nil, "codex truncated line -> nil")

        // Claude: 6 fractional digits + offset, null opus, missing-vs-null handling, unknown keys.
        let claude = Data(#"{"five_hour":{"utilization":42.0,"resets_at":"2026-12-18T21:00:00.123456+00:00"},"seven_day":{"utilization":12,"resets_at":"2026-12-18T23:30:00+02:30"},"seven_day_opus":null,"seven_day_sonnet":{"utilization":5.5,"resets_at":null},"seven_day_fable":{"utilization":61,"resets_at":"2026-12-19T09:00:00Z"},"extra_usage":{"is_enabled":true,"utilization":80}}"#.utf8)
        let early = Date(timeIntervalSince1970: 1797620000)
        let l1 = parseClaudeLimits(data: claude, now: early)
        check(l1.map(\.label) == ["5h", "Week", "Fable", "Sonnet"], "claude labels/order: Fable picked up, null opus + extra_usage skipped")
        check(l1.first?.usedPercent == 42 && near(l1.first?.resetsAt, 1797627600.123), "claude 6-digit fractional date")
        check(l1.count == 4 && l1[1].usedPercent == 12 && near(l1[1].resetsAt, 1797627600), "claude offset date, integer utilization")
        check(l1.count == 4 && l1[3].usedPercent == 5.5 && l1[3].resetsAt == nil, "claude null resets_at")
        check(l1.count == 4 && l1[2].usedPercent == 61 && near(l1[2].resetsAt, 1797670800), "claude fable window")
        check(claudeLabel("five_hour_opus") == "Opus 5h" && claudeLabel("seven_day_oauth_apps") == "Oauth Apps", "claude labels for unknown keys")
        check(near(parseISODate("2026-12-18T21:00:00.123Z"), 1797627600.123) && near(parseISODate("2026-12-18T21:00:00Z"), 1797627600),
              "iso 3-digit and no-fraction dates")
        let l2 = parseClaudeLimits(data: claude, now: Date(timeIntervalSince1970: 1797627700))
        check(l2.first?.usedPercent == 0 && l2.first?.resetsAt == nil && l2[1].usedPercent == 0, "claude reset passed -> 0%, nil")
        check(parseClaudeLimits(data: Data("<html>".utf8), now: early).isEmpty, "claude garbage -> []")
        // Current API shape (trimmed from a real answer): the `limits` array wins over the legacy top-level windows.
        let modern = Data(#"{"five_hour":{"utilization":32.0,"resets_at":"2026-12-18T22:00:00+00:00"},"seven_day_omelette":null,"limits":[{"kind":"session","group":"session","percent":32,"resets_at":"2026-12-18T22:00:00+00:00","scope":null},{"kind":"weekly_all","group":"weekly","percent":48,"resets_at":"2026-12-21T13:00:00+00:00","scope":null},{"kind":"weekly_scoped","group":"weekly","percent":80,"severity":"warning","resets_at":"2026-12-21T13:00:00+00:00","scope":{"model":{"id":null,"display_name":"Fable"},"surface":null},"scope_key":"fable"},{"kind":"weekly_scoped","percent":5,"scope":null,"scope_key":"some_new_thing"}]}"#.utf8)
        let m = parseClaudeLimits(data: modern, now: early)
        check(m.map(\.label) == ["5h", "Week", "Fable", "Some New Thing"] && m.map(\.usedPercent) == [32, 48, 80, 5]
              && near(m[2].resetsAt, 1797858000), "claude limits array: session, weekly, Fable, unknown scope")

        let now = Date(timeIntervalSince1970: 0)
        check(resetText(Date(timeIntervalSince1970: 9180), now: now) == "resets in 2h 33m"
              && resetText(Date(timeIntervalSince1970: 540_000), now: now) == "resets in 6d 6h"
              && resetText(Date(timeIntervalSince1970: 720), now: now) == "resets in 12m"
              && resetText(nil, now: now) == nil, "reset text")

        // Informational: does the reader find this Mac's real Codex limits?
        let start = Date()
        if let real = readCodexLimits(now: Date()) {
            let desc = real.map { "\($0.label) \($0.usedPercent)% \(resetText($0.resetsAt, now: Date()) ?? "no reset time")" }
            print("INFO codex reader (\(Int(Date().timeIntervalSince(start) * 1000)) ms): \(desc.joined(separator: "; "))")
        } else {
            print("INFO codex reader: No Codex sessions yet")
        }

        print(failures == 0 ? "ALL PASS" : "\(failures) FAILED")
        return failures == 0
    }
}
