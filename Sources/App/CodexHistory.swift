// Codex token history from the rollout logs in ~/.codex.
import Foundation

private let codexScanner = LogScanner(name: "codex")

/// Hourly token usage from ~/.codex/sessions logs for the last `statsRetentionDays` days, merged, oldest first.
func readCodexHistory() -> [TokenBucket] {
    let codex = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
    // Archiving a thread moves its rollout to archived_sessions, and about a week after its last write Codex replaces
    // rollout-….jsonl with rollout-….jsonl.zst; the dedupe key keeps either copy from counting twice.
    let files = ["sessions", "archived_sessions"].flatMap { dir in
        (FileManager.default.enumerator(at: codex.appendingPathComponent(dir), includingPropertiesForKeys: nil)?
            .compactMap { $0 as? URL } ?? [])
            .filter { $0.lastPathComponent.hasPrefix("rollout-") && ($0.path.hasSuffix(".jsonl") || $0.path.hasSuffix(".jsonl.zst")) }
    }
    // The quotes skip tool outputs that merely mention token_count: inside a JSON string they'd be escaped.
    return codexScanner.scan(files, needle: #""token_count""#, parse: codexUsageLine)
}

/// Compressed rollouts within retention that the last readCodexHistory() skipped because zstd isn't installed, so
/// the UI can suggest `brew install zstd`. Read it after readCodexHistory() returns, e.g. in the same task.
var codexArchivesSkipped: Int { codexScanner.archivesSkipped }

/// One rollout line -> the turn usage it reports, or nil unless it is a token_count event with a new running total.
/// `carry` is the file's last seen total_token_usage.total_tokens: Codex re-emits a total it already reported (with
/// last_token_usage repeated, or zeroed but for its total), and a lower total means a new context, which still counts.
func codexUsageLine(_ line: Substring, carry: inout Int) -> (hour: Date, usage: TokenBucket, key: String?)? {
    guard let obj = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
          obj["type"] as? String == "event_msg",
          let payload = obj["payload"] as? [String: Any], payload["type"] as? String == "token_count",
          let info = payload["info"] as? [String: Any],
          let total = (info["total_token_usage"] as? [String: Any])?["total_tokens"] as? Int, total != carry,
          let last = info["last_token_usage"] as? [String: Any],
          let stamp = obj["timestamp"] as? String,
          // Not parseISODate: at ~150 µs a call it was most of a first scan's time.
          let date = try? Date(stamp, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) else { return nil }
    carry = total
    func count(_ key: String) -> Int { last[key] as? Int ?? 0 }
    let cached = count("cached_input_tokens")
    // input_tokens includes the cached part; output_tokens already includes reasoning.
    let usage = TokenBucket(start: hourStart(date), input: max(0, count("input_tokens") - cached),
                            output: count("output_tokens"), cacheRead: cached)
    return (usage.start, usage, "\(stamp)|\(total)")
}
