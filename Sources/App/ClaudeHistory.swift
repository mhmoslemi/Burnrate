import Foundation

private let claudeScanner = LogScanner(name: "claude")
/// Claude Code's millisecond timestamps. Hundreds of times faster than `parseISODate`, which made a first scan of
/// 8k lines take 1.4 s; that stays as the fallback for other shapes.
private let claudeTimestamp = Date.ISO8601FormatStyle(includingFractionalSeconds: true)

/// Hourly token usage from ~/.claude/projects logs for the last `statsRetentionDays` days, merged, oldest first.
func readClaudeHistory() -> [TokenBucket] {
    let root = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".claude/projects")
    let files = (FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil)?
        .compactMap { $0 as? URL } ?? [])
        .filter { $0.pathExtension == "jsonl" }
    return claudeScanner.scan(files, needle: #""usage""#, parse: claudeUsageLine)
}

/// One Claude Code log line -> its hour, tokens and dedupe key, or nil unless it is an assistant message with usage.
/// Claude Code repeats a message on one line per content block, and resumed sessions copy old messages into new files,
/// so message id + request id identifies an API call across all logs (as ccusage does).
func claudeUsageLine(_ line: Substring, carry: inout Int) -> (hour: Date, usage: TokenBucket, key: String?)? {
    guard let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
          obj["type"] as? String == "assistant",
          let message = obj["message"] as? [String: Any],
          let usage = message["usage"] as? [String: Any],
          let stamp = obj["timestamp"] as? String,
          let date = (try? claudeTimestamp.parse(stamp)) ?? parseISODate(stamp) else { return nil }
    func n(_ key: String) -> Int { usage[key] as? Int ?? 0 }
    let hour = hourStart(date)
    let key = (message["id"] as? String).flatMap { id in (obj["requestId"] as? String).map { id + ":" + $0 } }
    return (hour, TokenBucket(start: hour, input: n("input_tokens") + n("cache_creation_input_tokens"),
                              output: n("output_tokens"), cacheRead: n("cache_read_input_tokens")), key)
}
