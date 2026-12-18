import Foundation
import Testing
@testable import BurnrateCore

/// Synthetic Claude Code assistant line: the real field layout with made-up ids and text.
private func assistant(id: String = "msg_1", request: String = "req_1", at: String = "2026-12-18T19:01:29.876Z",
                       output: Int = 50) -> String {
    #"{"parentUuid":"u0","isSidechain":false,"type":"assistant","timestamp":"\#(at)","requestId":"\#(request)","message":{"id":"\#(id)","type":"message","role":"assistant","model":"claude-test","content":[{"type":"text","text":"synthetic"}],"usage":{"input_tokens":2,"cache_creation_input_tokens":300,"cache_read_input_tokens":4000,"output_tokens":\#(output),"service_tier":"standard"}},"uuid":"u1"}"#
}

@Suite("Claude history")
struct ClaudeHistoryTests {
    @Test func parsesAssistantUsage() throws {
        var carry = 0
        let r = try #require(claudeUsageLine(assistant()[...], carry: &carry))
        #expect(r.hour == hourStart(try #require(parseISODate("2026-12-18T19:01:29.876Z"))))
        #expect(r.usage == TokenBucket(start: r.hour, input: 302, output: 50, cacheRead: 4000))
        #expect(r.key == "msg_1:req_1")
    }

    @Test(arguments: [
        #"{"type":"user","timestamp":"2026-12-18T19:01:29.876Z","message":{"role":"user","content":"synthetic usage"}}"#,
        #"{"type":"summary","summary":"synthetic","leafUuid":"u1"}"#,
        #"{"type":"assistant","timestamp":"2026-12-18T19:01:29.876Z","message":{"id":"msg_1","content":[]}}"#,
        assistant(at: "yesterday"),
        String(assistant().dropLast(20)),  // half-written line
    ])
    func ignoresLinesWithoutUsage(_ line: String) {
        var carry = 0
        let r = claudeUsageLine(line[...], carry: &carry)
        #expect(r?.hour == nil)
    }

    @Test func repeatedMessageCountsOnce() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ClaudeHistoryTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let now = ISO8601DateFormatter().string(from: Date())
        let first = assistant(id: "msg_1", at: now, output: 50), second = assistant(id: "msg_2", request: "req_2", at: now, output: 7)
        // One line per content block, then a resumed session that copies both messages into a new file.
        let session = dir.appendingPathComponent("session.jsonl"), resumed = dir.appendingPathComponent("resumed.jsonl")
        try [first, first, second].map { $0 + "\n" }.joined().write(to: session, atomically: false, encoding: .utf8)
        try [first, second].map { $0 + "\n" }.joined().write(to: resumed, atomically: false, encoding: .utf8)
        let buckets = LogScanner(name: "claude", directory: dir).scan([session, resumed], needle: #""usage""#,
                                                                       parse: claudeUsageLine)
        let total = buckets.reduce(0) { $0 + $1.total }, cacheRead = buckets.reduce(0) { $0 + $1.cacheRead }
        #expect(total == 352 + 309)
        #expect(cacheRead == 8000)
    }
}
