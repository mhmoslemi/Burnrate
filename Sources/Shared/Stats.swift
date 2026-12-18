// Token-usage history, compiled into both the app and the widget. The app builds it from local logs and writes
// stats.json; the widget only reads it.
import Foundation

/// Tokens a tool used in one hour (or, after `lastDays`, one day), as counted in its local logs.
struct TokenBucket: Codable, Hashable {
    var start: Date      // start of the hour/day, in local time
    var input = 0        // fresh input, including cache writes; excludes cache reads
    var output = 0       // output, including reasoning/thinking
    var cacheRead = 0    // input served from the prompt cache (cheap, so charts leave it out)

    /// What the charts show.
    var total: Int { input + output }

    static func + (a: TokenBucket, b: TokenBucket) -> TokenBucket {
        TokenBucket(start: a.start, input: a.input + b.input, output: a.output + b.output, cacheRead: a.cacheRead + b.cacheRead)
    }
}

/// How much history the app keeps and charts.
let statsRetentionDays = 31

/// Start of the local hour containing `date`: the key log readers bucket usage by.
func hourStart(_ date: Date, calendar: Calendar = .current) -> Date {
    calendar.dateInterval(of: .hour, for: date)!.start
}

extension Array where Element == TokenBucket {
    /// Sums buckets that share a start (e.g. the same hour from several log files), sorted oldest first.
    func merged() -> [TokenBucket] {
        Dictionary(grouping: self, by: \.start)
            .map { start, group in group.dropFirst().reduce(group[0]) { $0 + $1 } }
            .sorted { $0.start < $1.start }
    }

    /// One bucket per hour for the `hours` hours up to and including the current one, oldest first, zero-filled.
    func lastHours(_ hours: Int, now: Date, calendar: Calendar = .current) -> [TokenBucket] {
        let current = calendar.dateInterval(of: .hour, for: now)!.start
        return series(count: hours, step: .hour, end: current, calendar: calendar)
    }

    /// One bucket per local day for the `days` days up to and including today, oldest first, zero-filled.
    func lastDays(_ days: Int, now: Date, calendar: Calendar = .current) -> [TokenBucket] {
        series(count: days, step: .day, end: calendar.startOfDay(for: now), calendar: calendar)
    }

    private func series(count: Int, step: Calendar.Component, end: Date, calendar: Calendar) -> [TokenBucket] {
        let starts = (0..<count).reversed().map { calendar.date(byAdding: step, value: -$0, to: end)! }
        var sums = Dictionary(uniqueKeysWithValues: starts.map { ($0, TokenBucket(start: $0)) })
        for b in self {
            guard let key = calendar.dateInterval(of: step, for: b.start)?.start, let sum = sums[key] else { continue }
            sums[key] = TokenBucket(start: key, input: sum.input + b.input, output: sum.output + b.output,
                                    cacheRead: sum.cacheRead + b.cacheRead)
        }
        return starts.map { sums[$0]! }
    }
}

/// Hourly token history of one tool for the last `statsRetentionDays` days.
struct ProviderHistory: Codable, Hashable {
    var name: String           // "Claude", "Codex"
    var hourly: [TokenBucket]  // sorted oldest first; hours with no usage are left out
}

/// What stats.json holds: written by the app every few minutes, read by the popover and the history widget.
struct StatsSnapshot: Codable {
    var providers: [ProviderHistory]
    var updatedAt: Date

    static var url: URL { Snapshot.url.deletingLastPathComponent().appendingPathComponent("stats.json") }

    static func load() -> StatsSnapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        return try? d.decode(StatsSnapshot.self, from: data)
    }

    func save() throws {
        try FileManager.default.createDirectory(at: Self.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        try e.encode(self).write(to: Self.url, options: .atomic)
    }
}
