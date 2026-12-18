import Foundation
import Testing
@testable import BurnrateCore

@Suite("Burn-rate projection")
struct PaceTests {
    let now = Date(timeIntervalSince1970: 1797600000)
    let hour: TimeInterval = 3600, fiveHours: TimeInterval = 5 * 3600, week: TimeInterval = 7 * 86400

    /// A limit `elapsed` seconds into a window of length `window`.
    func limit(_ used: Double, window: TimeInterval?, elapsed: TimeInterval) -> Limit {
        Limit(label: "x", usedPercent: used, resetsAt: now.addingTimeInterval((window ?? fiveHours) - elapsed), window: window)
    }
    func projected(_ p: Pace?) -> Double? { if case .onTrack(let x) = p { return x }; return nil }
    func hitsIn(_ p: Pace?) -> TimeInterval? { if case .hitsLimit(let d) = p { return d.timeIntervalSince(now) }; return nil }

    @Test func tooEarlyToJudge() {
        #expect(pace(of: limit(5, window: fiveHours, elapsed: 10 * 60), now: now) == nil)  // under the 15 min floor
        #expect(pace(of: limit(5, window: week, elapsed: 8 * hour), now: now) == nil)      // under 5 % of a week (8.4 h)
        #expect(pace(of: limit(5, window: week, elapsed: 9 * hour), now: now) != nil)
    }

    @Test func steadyPaceIsOnTrack() throws {
        // 30 % after 2 h of 5 h -> 15 %/h -> 30 + 45 at reset.
        let p = try #require(projected(pace(of: limit(30, window: fiveHours, elapsed: 2 * hour), now: now)))
        #expect(abs(p - 75) < 1e-9)
        #expect(projected(pace(of: limit(0, window: fiveHours, elapsed: 2 * hour), now: now)) == 0)
    }

    @Test func fastBurnHitsLimitBeforeReset() throws {
        // 40 % after 1 h -> 40 %/h -> the remaining 60 % lasts 1.5 h, well before the reset in 4 h.
        let t = try #require(hitsIn(pace(of: limit(40, window: fiveHours, elapsed: hour), now: now)))
        #expect(abs(t - 1.5 * hour) < 0.001)
    }

    @Test func fullIsLimitReached() {
        #expect(pace(of: limit(100, window: fiveHours, elapsed: hour), now: now) == .limitReached)
        #expect(pace(of: limit(130, window: fiveHours, elapsed: hour), now: now) == .limitReached)
        #expect(pace(of: Limit(label: "x", usedPercent: 100, resetsAt: nil), now: now) == .limitReached)
    }

    @Test func missingOrInconsistentDataGivesNil() {
        #expect(pace(of: limit(40, window: nil, elapsed: hour), now: now) == nil)
        #expect(pace(of: Limit(label: "x", usedPercent: 40, resetsAt: nil, window: fiveHours), now: now) == nil)
        #expect(pace(of: limit(40, window: fiveHours, elapsed: -hour), now: now) == nil)            // reset beyond the window
        #expect(pace(of: limit(40, window: fiveHours, elapsed: fiveHours + hour), now: now) == nil)  // reset already passed
    }

    @Test func text() {
        #expect(paceText(.onTrack(projectedPercent: 78.6), now: now) == "On pace · ~79% by reset")
        #expect(paceText(.hitsLimit(at: now.addingTimeInterval(86400 + 3 * hour + 20 * 60)), now: now) == "Limit in ~1d 3h at this pace")
        #expect(paceText(.hitsLimit(at: now.addingTimeInterval(1.5 * hour)), now: now) == "Limit in ~1h 30m at this pace")
        #expect(paceText(.hitsLimit(at: now.addingTimeInterval(12 * 60)), now: now) == "Limit in ~12m at this pace")
        #expect(paceText(.limitReached, now: now) == "Limit reached")
    }

    // Realistic numbers, end to end.
    @Test func realisticExamples() throws {
        func say(_ l: Limit, _ at: Date) throws -> String { paceText(try #require(pace(of: l, now: at)), now: at) }
        // Claude: session 32 % with 2 h to go; weekly 48 % and Fable 80 % with 2d 23h to go.
        #expect(try say(limit(32, window: fiveHours, elapsed: 3 * hour), now) == "On pace · ~53% by reset")
        #expect(try say(limit(48, window: week, elapsed: week - 71 * hour), now) == "On pace · ~83% by reset")
        #expect(try say(limit(80, window: week, elapsed: week - 71 * hour), now) == "Limit in ~1d 0h at this pace")
        // Codex: the real 93 % weekly line from CodexParserTests, 19.5 h before its reset.
        let line = #"{"type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":93.0,"window_minutes":10080,"resets_at":1797970293}}}}"#
        let codexNow = Date(timeIntervalSince1970: 1797900000)
        let codex = try #require(parseCodexLimits(line: line, now: codexNow)?.first)
        #expect(try say(codex, codexNow) == "Limit in ~11h 10m at this pace")
    }
}
