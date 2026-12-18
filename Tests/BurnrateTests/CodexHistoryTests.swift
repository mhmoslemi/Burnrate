import Foundation
import Testing
@testable import BurnrateCore

@Suite("Codex history parser")
struct CodexHistoryTests {
    // Synthetic token_count line in the real rollout shape. 18:54:08.607Z = 1797620048.607.
    static func line(total: Int, input: Int = 1000, cached: Int = 600, output: Int = 50, reasoning: Int = 7,
                     stamp: String = "2026-12-18T18:54:08.607Z") -> Substring {
        #"{"timestamp":"\#(stamp)","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"input_tokens":\#(total - 40),"cached_input_tokens":0,"cache_write_input_tokens":0,"output_tokens":40,"reasoning_output_tokens":0,"total_tokens":\#(total)},"last_token_usage":{"input_tokens":\#(input),"cached_input_tokens":\#(cached),"cache_write_input_tokens":0,"output_tokens":\#(output),"reasoning_output_tokens":\#(reasoning),"total_tokens":\#(input + output)},"last_usage_includes_reasoning":true,"model_context_window":258400},"rate_limits":null}}"#[...]
    }

    @Test func normalEvent() throws {
        var carry = 0
        let r = try #require(codexUsageLine(Self.line(total: 5000), carry: &carry))
        let hour = hourStart(Date(timeIntervalSince1970: 1797620048.607))
        #expect(r.hour == hour)
        #expect(r.usage == TokenBucket(start: hour, input: 400, output: 50, cacheRead: 600))
        #expect(carry == 5000)
    }

    @Test func keyIsTimestampAndTotal() throws {
        var carry = 0
        #expect(codexUsageLine(Self.line(total: 5000), carry: &carry)?.key == "2026-12-18T18:54:08.607Z|5000")
    }

    @Test func repeatedTotalIsSkipped() {
        var carry = 0
        #expect(codexUsageLine(Self.line(total: 5000), carry: &carry) != nil)
        #expect(codexUsageLine(Self.line(total: 5000, stamp: "2026-12-18T18:54:09.001Z"), carry: &carry) == nil)
        // Codex also re-emits a total with last_token_usage zeroed but for its total_tokens.
        #expect(codexUsageLine(Self.line(total: 5000, input: 0, cached: 0, output: 0, reasoning: 0), carry: &carry) == nil)
        #expect(carry == 5000)
    }

    @Test func lowerTotalIsANewContextAndCounts() throws {
        var carry = 9000
        let r = try #require(codexUsageLine(Self.line(total: 1200, input: 1000, cached: 0, output: 200), carry: &carry))
        #expect(r.usage.input == 1000 && r.usage.output == 200)
        #expect(carry == 1200)
    }

    @Test func freshInputExcludesCacheAndNeverGoesNegative() throws {
        var carry = 0
        let all = try #require(codexUsageLine(Self.line(total: 100, input: 800, cached: 800), carry: &carry))
        #expect(all.usage.input == 0 && all.usage.cacheRead == 800)
        let over = try #require(codexUsageLine(Self.line(total: 200, input: 500, cached: 900), carry: &carry))
        #expect(over.usage.input == 0 && over.usage.cacheRead == 900)
    }

    @Test(.enabled(if: zstdPath != nil)) func compressedRolloutAddsOnlyEventsNotYetCounted() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("CodexHistoryTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let log = dir.appendingPathComponent("rollout-x.jsonl")
        let s = LogScanner(name: "test", directory: dir)
        s.now = { Date(timeIntervalSince1970: 1797620048.607) }
        func total(_ file: URL) -> Int {
            s.scan([file], needle: #""token_count""#, parse: codexUsageLine).reduce(0) { $0 + $1.total }
        }
        // 450 tokens per new total; the repeated 5000 doesn't count.
        let lines = [5000, 5000, 9000, 12000].enumerated()
            .map { Self.line(total: $1, stamp: "2026-12-18T18:54:0\($0).607Z") + "\n" }
        try lines[..<3].joined().write(to: log, atomically: false, encoding: .utf8)
        #expect(total(log) == 900)
        // Codex wrote one more event after that scan, then compressed the rollout under a new name.
        try lines.joined().write(to: log, atomically: false, encoding: .utf8)
        try compress(log)
        #expect(total(log.appendingPathExtension("zst")) == 1350)
    }

    @Test(arguments: [
        #"{"timestamp":"2026-12-18T18:54:08.607Z","type":"event_msg","payload":{"type":"token_count","info":null,"rate_limits":null}}"#,
        #"{"timestamp":"2026-12-18T18:54:08.607Z","type":"event_msg","payload":{"type":"agent_message","message":"x"}}"#,
        // A tool output that merely mentions token_count.
        #"{"timestamp":"2026-12-18T18:54:08.607Z","type":"response_item","payload":{"type":"function_call_output","output":"{\"type\":\"token_count\"}"}}"#,
        #"{"timestamp":"2026-12-18T18:54:08.607Z","type":"event_msg","payload":{"type":"token_count","info":{"tot"#,  // half-written
    ])
    func ignoresLinesWithoutNewUsage(_ line: String) {
        var carry = 7
        #expect(codexUsageLine(line[...], carry: &carry) == nil)
        #expect(carry == 7)
    }
}
