import Foundation
import Testing
@testable import BurnrateCore

private typealias Parsed = (hour: Date, usage: TokenBucket, key: String?)
private let day = 86400.0

/// Synthetic log line: `n` tokens at `at`, with an optional dedupe key.
private func line(_ at: Date, _ n: Int, key: String? = nil) -> String {
    #"{"at":\#(at.timeIntervalSince1970),"n":\#(n)"# + (key.map { #","k":"\#($0)""# } ?? "") + "}\n"
}

private func parse(_ line: Substring, _ carry: inout Int) -> Parsed? {
    guard let o = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
          let at = o["at"] as? Double, let n = o["n"] as? Int else { return nil }
    let hour = hourStart(Date(timeIntervalSince1970: at))
    return (hour, TokenBucket(start: hour, input: n), o["k"] as? String)
}

/// Homebrew's zstd, as the scanner finds it; tests that make archives are skipped without it.
let zstdPath = LogScanner(name: "probe", directory: FileManager.default.temporaryDirectory).zstd()

/// Replaces `url` with `url.zst`, as Codex does a week after a rollout's last write.
func compress(_ url: URL) throws {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: zstdPath!)
    p.arguments = ["-qf", "--rm", "--", url.path]
    try p.run()
    p.waitUntilExit()
    #expect(p.terminationStatus == 0)
}

@Suite("Log scanner")
final class LogScannerTests {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent("LogScannerTests-\(UUID().uuidString)")
    let now = Date()

    init() throws { try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true) }
    deinit { try? FileManager.default.removeItem(at: dir) }

    func file(_ name: String) -> URL { dir.appendingPathComponent(name) }
    func scanner() -> LogScanner { LogScanner(name: "test", directory: dir) }

    func write(_ text: String, to name: String) throws {
        try text.write(to: file(name), atomically: false, encoding: .utf8)
    }

    func append(_ text: String, to name: String) throws {
        let h = try FileHandle(forWritingTo: file(name))
        defer { try? h.close() }
        try h.seekToEnd()
        try h.write(contentsOf: Data(text.utf8))
    }

    /// Scans `names` and returns the total tokens and how many lines reached the parser.
    private func scan(_ s: LogScanner, _ names: String...,
                      parse p: (Substring, inout Int) -> Parsed? = parse) -> (total: Int, parsed: Int) {
        var parsed = 0
        let buckets = s.scan(names.map(file), needle: #""n""#) { parsed += 1; return p($0, &$1) }
        return (buckets.reduce(0) { $0 + $1.total }, parsed)
    }

    @Test func secondScanReadsOnlyAppendedLines() throws {
        try write(line(now, 10) + #"{"noise":1}"# + "\n" + line(now, 5), to: "a.jsonl")
        let s = scanner()
        #expect(scan(s, "a.jsonl") == (15, 2))
        try append(line(now, 7), to: "a.jsonl")
        #expect(scan(s, "a.jsonl") == (22, 1))
        #expect(scan(s, "a.jsonl") == (22, 0))
    }

    @Test func partialLastLineWaitsUntilComplete() throws {
        let last = line(now, 3, key: "x")
        try write(line(now, 1) + last.dropLast(3), to: "a.jsonl")
        let s = scanner()
        #expect(scan(s, "a.jsonl") == (1, 1))
        try append(String(last.suffix(3)), to: "a.jsonl")
        #expect(scan(s, "a.jsonl") == (4, 1))
    }

    @Test func keyIsCountedOnceAcrossFilesAndLaunches() throws {
        try write(line(now, 4, key: "m1") + line(now, 4, key: "m1"), to: "a.jsonl")
        try write(line(now, 4, key: "m1") + line(now, 6, key: "m2") + line(now, 1), to: "b.jsonl")
        #expect(scan(scanner(), "a.jsonl", "b.jsonl").total == 11)
        try append(line(now, 6, key: "m2") + line(now, 1), to: "a.jsonl")
        #expect(scan(scanner(), "a.jsonl", "b.jsonl").total == 12)
    }

    @Test func shrunkFileIsRescanned() throws {
        try write(line(now, 1, key: "a") + line(now, 2, key: "b") + line(now, 4, key: "c"), to: "a.jsonl")
        let s = scanner()
        #expect(scan(s, "a.jsonl").total == 7)
        try write(line(now, 1, key: "a"), to: "a.jsonl")  // its own earlier keys must not hide it
        #expect(scan(s, "a.jsonl") == (1, 1))
    }

    @Test func dropsHoursPastRetentionAndForgetsTheirKeys() throws {
        try write(line(now - 30 * day, 100, key: "old") + line(now, 1) + line(now - 40 * day, 1000), to: "a.jsonl")
        try write(line(now, 5), to: "stale.jsonl")
        try FileManager.default.setAttributes([.modificationDate: now - 40 * day], ofItemAtPath: file("stale.jsonl").path)
        let s = scanner()
        #expect(scan(s, "a.jsonl", "stale.jsonl") == (101, 3))  // the stale file isn't even read
        let later = now + 2 * day
        s.now = { later }
        #expect(scan(s, "a.jsonl", "stale.jsonl") == (1, 0))
        try append(line(now + day, 100, key: "old"), to: "a.jsonl")
        #expect(scan(s, "a.jsonl").total == 101)
    }

    @Test func carryPersistsAcrossLaunches() throws {
        // Lines hold a running total, like Codex's token_count events.
        func running(_ line: Substring, _ carry: inout Int) -> Parsed? {
            guard var r = parse(line, &carry) else { return nil }
            (r.usage.input, carry) = (r.usage.input - carry, r.usage.input)
            return r
        }
        try write(line(now, 10) + line(now, 25), to: "a.jsonl")
        #expect(scan(scanner(), "a.jsonl", parse: running).total == 25)
        try append(line(now, 40), to: "a.jsonl")
        #expect(scan(scanner(), "a.jsonl", parse: running) == (40, 1))
    }

    @Test func vanishedFileKeepsItsHoursAndKeys() throws {
        try write(line(now - 20 * day, 3, key: "a") + line(now, 4, key: "b"), to: "a.jsonl")
        let s = scanner()
        #expect(scan(s, "a.jsonl").total == 7)
        try FileManager.default.removeItem(at: file("a.jsonl"))
        #expect(scan(s).total == 7)
        // A copy of its events (a resumed session) adds only what's new, in this launch and the next.
        try write(line(now - 20 * day, 3, key: "a") + line(now, 4, key: "b") + line(now, 5, key: "c"), to: "b.jsonl")
        #expect(scan(scanner(), "b.jsonl").total == 12)
    }

    @Test func vanishedFileIsForgottenOnceItsHoursAgeOut() throws {
        try write(line(now, 4, key: "a"), to: "gone.jsonl")
        let s = scanner()
        #expect(scan(s, "gone.jsonl").total == 4)
        try FileManager.default.removeItem(at: file("gone.jsonl"))
        #expect(scan(s).total == 4)
        let cache = file("test-scan.json")
        #expect(try String(contentsOf: cache, encoding: .utf8).contains("gone.jsonl"))
        let later = now + 32 * day
        s.now = { later }
        #expect(scan(s).total == 0)
        #expect(try !String(contentsOf: cache, encoding: .utf8).contains("gone.jsonl"))
    }

    @Test(.enabled(if: zstdPath != nil)) func archiveIsReadOnceAndWholeAgainIfReplaced() throws {
        try write(line(now, 2, key: "a") + line(now, 3), to: "z.jsonl")
        try compress(file("z.jsonl"))
        let s = scanner()
        #expect(scan(s, "z.jsonl.zst") == (5, 2))
        #expect(scan(s, "z.jsonl.zst") == (5, 0))  // unchanged: not decompressed again
        try write(line(now, 2, key: "a") + line(now, 3) + line(now, 7, key: "b"), to: "z.jsonl")
        try compress(file("z.jsonl"))
        #expect(scan(s, "z.jsonl.zst") == (12, 3))  // its own earlier counts are replaced, not added to
    }

    @Test func withoutZstdArchivesAreSkippedAndCounted() throws {
        try write(line(now, 2, key: "a"), to: "old.jsonl")
        let s = scanner()
        s.zstd = { nil }
        #expect(scan(s, "old.jsonl").total == 2)
        try FileManager.default.removeItem(at: file("old.jsonl"))
        try write("never read", to: "old.jsonl.zst")
        try write("never read", to: "new.jsonl.zst")
        #expect(scan(s, "old.jsonl.zst", "new.jsonl.zst") == (2, 0))
        #expect(s.archivesSkipped == 1)  // old.jsonl's hours are kept, so only new.jsonl.zst leaves a gap
    }

    @Test func corruptCacheStartsFresh() throws {
        try write("not json", to: "test-scan.json")
        try write(line(now, 9), to: "a.jsonl")
        #expect(scan(scanner(), "a.jsonl") == (9, 1))
        #expect(scan(scanner(), "a.jsonl") == (9, 0))  // and the rewritten cache loads
    }
}
