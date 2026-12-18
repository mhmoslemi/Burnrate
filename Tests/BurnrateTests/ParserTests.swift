import Foundation
import Testing
@testable import BurnrateCore

/// `true` when `date` is within 10 ms of `epoch`.
private func near(_ date: Date?, _ epoch: Double) -> Bool {
    date.map { abs($0.timeIntervalSince1970 - epoch) < 0.01 } ?? false
}

@Suite("Codex log parser")
struct CodexParserTests {
    // Real token_count line (trimmed). resets_at 1797970293 = 2026-12-22 20:11:33Z.
    let line = #"{"timestamp":"2026-12-18T18:54:08.607Z","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":9371403,"output_tokens":21674,"total_tokens":9393077},"model_context_window":258400},"rate_limits":{"limit_id":"codex","limit_name":null,"primary":{"used_percent":93.0,"window_minutes":10080,"resets_at":1797970293},"secondary":null,"credits":{"has_credits":false,"unlimited":false,"balance":null},"plan_type":"plus","rate_limit_reached_type":null}}}"#
    let before = Date(timeIntervalSince1970: 1797900000)

    @Test func weeklyLimitFromRealLine() throws {
        let limits = try #require(parseCodexLimits(line: line, now: before))
        #expect(limits.map(\.label) == ["Week"])
        #expect(limits[0].usedPercent == 93)
        #expect(near(limits[0].resetsAt, 1797970293))
        #expect(limits[0].window == 604800)
    }

    @Test func windowThatAlreadyResetReadsZero() throws {
        let limits = try #require(parseCodexLimits(line: line, now: Date(timeIntervalSince1970: 1798000000)))
        #expect(limits[0].usedPercent == 0)
        #expect(limits[0].resetsAt == nil)
        #expect(limits[0].window == 604800)
    }

    @Test func primaryAndSecondaryWindows() throws {
        let both = #"{"type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":12.5,"window_minutes":300,"resets_at":1797910000},"secondary":{"used_percent":40,"window_minutes":120}}}}"#
        let limits = try #require(parseCodexLimits(line: both, now: before))
        #expect(limits.map(\.label) == ["5h", "2h"])
        #expect(limits.map(\.usedPercent) == [12.5, 40])
        #expect(limits[1].resetsAt == nil)
        #expect(limits.map(\.window) == [18000, 7200])
    }

    @Test func missingWindowMinutesGivesNoWindow() throws {
        let noWindow = #"{"type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":5,"resets_at":1797910000}}}}"#
        #expect(try #require(parseCodexLimits(line: noWindow, now: before))[0].window == nil)
    }

    @Test(arguments: [
        #"{"type":"event_msg","payload":{"type":"token_count","rate_limits":null}}"#,
        #"{"type":"response_item","payload":{"type":"message"}}"#,
        #"{"type":"event_msg","payload":{"type":"token_count","rate"#,  // half-written last line
    ])
    func ignoresLinesWithoutLimits(_ line: String) {
        #expect(parseCodexLimits(line: line, now: before) == nil)
    }
}

@Suite("Claude usage parser")
struct ClaudeParserTests {
    let early = Date(timeIntervalSince1970: 1797620000)

    // Current API shape (trimmed from a real answer): the `limits` array wins over the legacy top-level windows.
    @Test func limitsArrayIncludingFable() {
        let body = Data(#"{"five_hour":{"utilization":32.0,"resets_at":"2026-12-18T22:00:00+00:00"},"seven_day_omelette":null,"limits":[{"kind":"session","group":"session","percent":32,"resets_at":"2026-12-18T22:00:00+00:00","scope":null},{"kind":"weekly_all","group":"weekly","percent":48,"resets_at":"2026-12-21T13:00:00+00:00","scope":null},{"kind":"weekly_scoped","group":"weekly","percent":80,"severity":"warning","resets_at":"2026-12-21T13:00:00+00:00","scope":{"model":{"id":null,"display_name":"Fable"},"surface":null},"scope_key":"fable"},{"kind":"weekly_scoped","percent":5,"scope":null,"scope_key":"some_new_thing"}]}"#.utf8)
        let limits = parseClaudeLimits(data: body, now: early)
        #expect(limits.map(\.label) == ["5h", "Week", "Fable", "Some New Thing"])
        #expect(limits.map(\.usedPercent) == [32, 48, 80, 5])
        #expect(near(limits[2].resetsAt, 1797858000))
        #expect(limits.map(\.window) == [18000, 604800, 604800, 604800])
    }

    @Test func unknownKindHasNoWindow() {
        let body = Data(#"{"limits":[{"kind":"monthly","percent":5}]}"#.utf8)
        #expect(parseClaudeLimits(data: body, now: early).map(\.window) == [nil])
    }

    // Older shape: top-level windows, 6 fractional digits, offsets, nulls, unknown keys, extra_usage ignored.
    let legacy = Data(#"{"five_hour":{"utilization":42.0,"resets_at":"2026-12-18T21:00:00.123456+00:00"},"seven_day":{"utilization":12,"resets_at":"2026-12-18T23:30:00+02:30"},"seven_day_opus":null,"seven_day_sonnet":{"utilization":5.5,"resets_at":null},"seven_day_fable":{"utilization":61,"resets_at":"2026-12-19T09:00:00Z"},"extra_usage":{"is_enabled":true,"utilization":80}}"#.utf8)

    @Test func legacyWindows() {
        let limits = parseClaudeLimits(data: legacy, now: early)
        #expect(limits.map(\.label) == ["5h", "Week", "Fable", "Sonnet"])
        #expect(limits.map(\.usedPercent) == [42, 12, 61, 5.5])
        #expect(near(limits[0].resetsAt, 1797627600.123))  // 6-digit fraction
        #expect(near(limits[1].resetsAt, 1797627600))      // +02:30 offset
        #expect(near(limits[2].resetsAt, 1797670800))
        #expect(limits[3].resetsAt == nil)
        #expect(limits.map(\.window) == [18000, 604800, 604800, 604800])
    }

    @Test func windowsThatAlreadyResetReadZero() {
        let limits = parseClaudeLimits(data: legacy, now: Date(timeIntervalSince1970: 1797627700))
        #expect(limits[0].usedPercent == 0 && limits[0].resetsAt == nil && limits[0].window == 18000)
        #expect(limits[1].usedPercent == 0)
    }

    @Test func garbageGivesNoLimits() {
        #expect(parseClaudeLimits(data: Data("<html>".utf8), now: early).isEmpty)
    }

    @Test func labelsForUnknownKeys() {
        #expect(claudeLabel("five_hour") == "5h")
        #expect(claudeLabel("seven_day") == "Week")
        #expect(claudeLabel("five_hour_opus") == "Opus 5h")
        #expect(claudeLabel("seven_day_oauth_apps") == "Oauth Apps")
    }
}

@Suite("Formatting")
struct FormattingTests {
    @Test func isoDates() {
        #expect(near(parseISODate("2026-12-18T21:00:00.123Z"), 1797627600.123))
        #expect(near(parseISODate("2026-12-18T21:00:00Z"), 1797627600))
        #expect(parseISODate("not a date") == nil)
    }

    @Test func resetCountdown() {
        let now = Date(timeIntervalSince1970: 0)
        #expect(resetText(Date(timeIntervalSince1970: 9180), now: now) == "resets in 2h 33m")
        #expect(resetText(Date(timeIntervalSince1970: 540_000), now: now) == "resets in 6d 6h")
        #expect(resetText(Date(timeIntervalSince1970: 720), now: now) == "resets in 12m")
        #expect(resetText(nil, now: now) == nil)
    }

    @Test func snapshotRoundTrips() throws {
        let snapshot = Snapshot(providers: [
            ProviderUsage(name: "Claude", limits: [Limit(label: "5h", usedPercent: 42, resetsAt: Date(timeIntervalSince1970: 1797627600), window: 18000)],
                          error: nil, updatedAt: Date(timeIntervalSince1970: 1797620000)),
        ])
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        let decoded = try d.decode(Snapshot.self, from: e.encode(snapshot))
        #expect(decoded.providers == snapshot.providers)
        #expect(decoded.providers[0].maxPercent == 42)
    }

    @Test func oldSnapshotWithoutWindowDecodes() throws {
        let old = #"{"providers":[{"name":"Codex","limits":[{"label":"Week","usedPercent":93,"resetsAt":"2026-12-22T20:11:33Z"}],"updatedAt":"2026-12-18T13:20:00Z"}]}"#
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        let limit = try d.decode(Snapshot.self, from: Data(old.utf8)).providers[0].limits[0]
        #expect(limit == Limit(label: "Week", usedPercent: 93, resetsAt: Date(timeIntervalSince1970: 1797970293)))
        #expect(limit.window == nil)
    }
}
