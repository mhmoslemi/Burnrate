import Foundation

/// Reads only the complete lines appended to JSONL logs since the last scan, remembering each file's progress across
/// launches in ~/Library/Application Support/Burnrate/<name>-scan.json. A zstd-compressed log (.zst) is read whole
/// once through Homebrew's zstd and then only again if its size or mtime change.
final class LogScanner {
    /// <name>-scan.json: {"version", "files": {path: {"offset", "size", "mtime", "carry", "hours": [{"usage": TokenBucket,
    /// "keys": base64 of the 8-byte FNV-1a hashes of the dedupe keys first counted in that hour}]}}}, including files
    /// that are gone but still have hours within retention. Bump `version` when a reader's counting changes, so caches
    /// written by older builds are rebuilt from the logs.
    private struct Cache: Codable {
        var version: Int
        var files: [String: FileState]
    }

    private struct FileState: Codable, Equatable {
        var offset = 0      // end of the last complete line read (in the decompressed stream, for a .zst)
        var size = 0        // size and mtime at the last scan; unchanged means nothing to read
        var mtime = 0.0
        var carry = 0
        var hours: [Hour] = []
    }

    private struct Hour: Codable, Equatable {
        var usage: TokenBucket
        var keys = Data()

        var hashes: [UInt64] {
            keys.withUnsafeBytes { b in (0..<b.count / 8).map { b.loadUnaligned(fromByteOffset: $0 * 8, as: UInt64.self) } }
        }
    }

    private static let version = 2
    private let url: URL
    private let lock = NSLock()
    private var state: [String: FileState]?  // loaded from `url` on the first scan
    var now = { Date() }                      // tests move the clock
    /// Looked up on each scan, so installing zstd needs no relaunch; tests replace it.
    var zstd: () -> String? = { ["/opt/homebrew/bin/zstd", "/usr/local/bin/zstd"].first(where: FileManager.default.isExecutableFile) }
    /// .zst logs within retention that the last scan couldn't read for lack of zstd, not counting those whose
    /// uncompressed file was read before (its hours are kept). Read it after `scan` returns.
    private(set) var archivesSkipped = 0

    convenience init(name: String) {
        self.init(name: name, directory: Snapshot.url.deletingLastPathComponent())
    }

    init(name: String, directory: URL) {
        url = directory.appendingPathComponent("\(name)-scan.json")
    }

    /// Scans `files`. Lines containing `needle` (byte-level prefilter) go to `parse`, which returns the hour bucket and
    /// usage of that line, plus an optional dedupe `key`: a key seen before (any file, any launch, within retention)
    /// is counted once. `carry` is a per-file Int that `parse` may use (e.g. last running total); it persists.
    /// A file no longer listed (deleted, or compressed under a new name) keeps its hours and keys until they age out.
    /// Returns hourly buckets across all files for the last `statsRetentionDays` days, merged, oldest first.
    func scan(_ files: [URL], needle: String,
              parse: (Substring, inout Int) -> (hour: Date, usage: TokenBucket, key: String?)?) -> [TokenBucket] {
        lock.lock(); defer { lock.unlock() }
        let old = state ?? load()
        let cutoff = hourStart(now().addingTimeInterval(-Double(statsRetentionDays) * 86400))
        let zstd = zstd()
        // Codex compresses a rollout to a new .zst name a week after its last write and Claude Code deletes old logs,
        // so files not listed below keep their hours, and the keys that stop a later copy from counting again.
        var next = old.compactMapValues { f -> FileState? in
            var f = f
            f.hours.removeAll { $0.usage.start < cutoff }
            return f.hours.isEmpty ? nil : f
        }
        var changed: [(url: URL, size: Int, mtime: Double)] = []
        var skipped = 0
        for file in files {
            var st = stat()
            guard stat(file.path, &st) == 0 else { continue }
            let size = Int(st.st_size)
            let mtime = Double(st.st_mtimespec.tv_sec) + Double(st.st_mtimespec.tv_nsec) / 1e9
            guard mtime >= cutoff.timeIntervalSince1970 else { continue }  // nothing in it is recent enough
            var f = old[file.path] ?? FileState()
            let unchanged = size == f.size && mtime == f.mtime
            if file.pathExtension == "zst" {
                guard unchanged || zstd != nil else {  // can't read it; what an earlier read counted stays in `next`
                    if old[file.deletingPathExtension().path] == nil { skipped += 1 }
                    continue
                }
                if !unchanged { f = FileState() }  // can't resume mid-stream, so any change means reading it all again
            } else if f.offset < 0 || size < f.offset || size < f.size || mtime < f.mtime {
                f = FileState()  // rewritten: its old hours and keys go, so they can't hide its lines
            }
            f.hours.removeAll { $0.usage.start < cutoff }
            next[file.path] = f
            if !unchanged { changed.append((file, size, mtime)) }
        }
        if !changed.isEmpty {
            var seen = Set(next.values.flatMap { $0.hours.flatMap(\.hashes) })
            for c in changed where read(c.url, into: &next[c.url.path]!, zstd: zstd, needle: Array(needle.utf8),
                                         cutoff: cutoff, seen: &seen, parse: parse) {
                next[c.url.path]!.size = c.size
                next[c.url.path]!.mtime = c.mtime
            }
        }
        archivesSkipped = skipped
        if next != old { save(next) }
        state = next
        return next.values.flatMap { $0.hours.map(\.usage) }.merged()
    }

    /// Feeds each complete line after `f.offset` that contains `needle` to `parse` and counts it into `f.hours`.
    /// A .zst streams through `zstd -dc` from the start. False if the file couldn't be opened, so it's tried again.
    private func read(_ file: URL, into f: inout FileState, zstd: String?, needle: [UInt8], cutoff: Date,
                      seen: inout Set<UInt64>,
                      parse: (Substring, inout Int) -> (hour: Date, usage: TokenBucket, key: String?)?) -> Bool {
        let handle: FileHandle
        var exited: DispatchSemaphore?  // set for a .zst, whose zstd process is reaped after its output is read
        if file.pathExtension == "zst" {
            let p = Process(), pipe = Pipe(), done = DispatchSemaphore(value: 0)
            p.executableURL = URL(fileURLWithPath: zstd!)
            p.arguments = ["-dcq", "--", file.path]
            p.standardOutput = pipe
            p.standardError = FileHandle.nullDevice
            p.qualityOfService = .utility
            p.terminationHandler = { _ in done.signal() }  // waitUntilExit polls the run loop: ~65 ms per archive
            guard (try? p.run()) != nil else { return false }
            (handle, exited) = (pipe.fileHandleForReading, done)
        } else {
            guard let h = try? FileHandle(forReadingFrom: file) else { return false }
            handle = h
        }
        // Closing the pipe first ends a zstd we stopped reading, which would otherwise block on a full pipe forever.
        defer { try? handle.close(); exited?.wait() }
        guard exited != nil || (try? handle.seek(toOffset: UInt64(f.offset))) != nil else { return false }
        var hours = Dictionary(f.hours.map { ($0.usage.start, $0) }, uniquingKeysWith: { a, _ in a })
        // Memory stays near one chunk plus the longest line, which must be held whole. The pool frees each chunk's
        // Foundation temporaries (read buffers, parsed JSON), which a background task would otherwise keep to the end.
        var buffer: [UInt8] = []
        var more = true
        while more { more = autoreleasepool { () -> Bool in
            guard let chunk = try? handle.read(upToCount: 4 << 20), !chunk.isEmpty else { return false }
            let start = buffer.count
            buffer.append(contentsOf: chunk)
            guard let last = buffer[start...].lastIndex(of: 0x0A) else { return true }  // a trailing partial line waits
            buffer.withUnsafeBytes { raw in
                let base = raw.baseAddress!
                var pos = 0
                while pos < last, let hit = memmem(base + pos, last - pos, needle, needle.count) {
                    let i = base.distance(to: hit)
                    var lineStart = i
                    while lineStart > pos && raw[lineStart - 1] != 0x0A { lineStart -= 1 }
                    let lineEnd = base.distance(to: memchr(base + i, 0x0A, last + 1 - i)!)
                    pos = lineEnd + 1
                    let line = String(decoding: UnsafeRawBufferPointer(rebasing: raw[lineStart..<lineEnd]), as: UTF8.self)
                    guard let r = parse(line[...], &f.carry), r.hour >= cutoff else { continue }
                    let hash = r.key.map(fnv1a)
                    if let hash, !seen.insert(hash).inserted { continue }
                    var hour = hours[r.hour] ?? Hour(usage: TokenBucket(start: r.hour))
                    hour.usage = hour.usage + r.usage
                    if let hash { withUnsafeBytes(of: hash) { hour.keys.append(contentsOf: $0) } }
                    hours[r.hour] = hour
                }
            }
            f.offset += last + 1
            buffer.removeFirst(last + 1)
            return true
        } }
        f.hours = hours.values.sorted { $0.usage.start < $1.usage.start }
        return true
    }

    private func load() -> [String: FileState] {
        guard let data = try? Data(contentsOf: url), let cache = try? JSONDecoder().decode(Cache.self, from: data),
              cache.version == Self.version else { return [:] }
        return cache.files
    }

    private func save(_ files: [String: FileState]) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(Cache(version: Self.version, files: files)).write(to: url, options: .atomic)
    }
}

/// FNV-1a 64: stable across launches, unlike `hashValue`.
private func fnv1a(_ s: String) -> UInt64 {
    s.utf8.reduce(0xcbf29ce484222325 as UInt64) { ($0 ^ UInt64($1)) &* 0x100000001b3 }
}
