// "Usage History" widget: tokens per day and hour from stats.json, which the app writes; never reads logs itself.
import SwiftUI
import WidgetKit

struct UsageHistoryWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: historyWidgetKind, provider: HistoryProvider()) { HistoryView(entry: $0) }
            .configurationDisplayName("Usage History")
            .description("Tokens your Claude Code and Codex sessions used, per day and per hour.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Timeline

struct HistoryEntry: TimelineEntry {
    let date: Date
    let stats: StatsSnapshot?
}

struct HistoryProvider: TimelineProvider {
    func placeholder(in context: Context) -> HistoryEntry { HistoryEntry(date: .now, stats: .sample()) }

    func getSnapshot(in context: Context, completion: @escaping (HistoryEntry) -> Void) {
        completion(HistoryEntry(date: .now, stats: context.isPreview ? .sample() : StatsSnapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<HistoryEntry>) -> Void) {
        // The app reloads this kind whenever the numbers change; this is the fallback.
        let now = Date.now, next = now.addingTimeInterval(30 * 60)
        let stats = StatsSnapshot.load()
        var entries = [HistoryEntry(date: now, stats: stats)]
        // Charts end at the entry's date, so an entry at midnight starts the new "today" without a reload.
        let midnight = Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now))!
        if midnight < next { entries.append(HistoryEntry(date: midnight, stats: stats)) }
        completion(Timeline(entries: entries, policy: .after(next)))
    }
}

extension StatsSnapshot {
    /// Made-up but plausible history for the widget gallery: Claude 2–6M tokens a day, Codex 0.5–3M, nights off.
    static func sample(now: Date = .now) -> StatsSnapshot {
        var seed: UInt64 = 0x9E37_79B9_7F4A_7C15
        func random() -> Double {  // xorshift, so the gallery shows the same bars every time
            seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
            return Double(seed % 10_000) / 10_000
        }
        let calendar = Calendar.current, today = calendar.startOfDay(for: now), thisHour = hourStart(now)
        func history(perDay: ClosedRange<Double>, hours: ClosedRange<Int>) -> [TokenBucket] {
            (0..<statsRetentionDays).reversed().flatMap { daysAgo -> [TokenBucket] in
                let day = calendar.date(byAdding: .day, value: -daysAgo, to: today)!
                let target = perDay.lowerBound + random() * (perDay.upperBound - perDay.lowerBound)
                let active = hours.filter { _ in random() > 0.3 }
                return active.compactMap { h in
                    let start = calendar.date(byAdding: .hour, value: h, to: day)!
                    let tokens = Int(target / Double(active.count) * (0.3 + random() * 1.4))
                    guard start <= thisHour else { return nil }
                    return TokenBucket(start: start, input: tokens * 7 / 10, output: tokens * 3 / 10, cacheRead: tokens * 14)
                }
            }
        }
        return StatsSnapshot(providers: [
            ProviderHistory(name: "Claude", hourly: history(perDay: 2_000_000...6_000_000, hours: 9...23)),
            ProviderHistory(name: "Codex", hourly: history(perDay: 500_000...3_000_000, hours: 10...19)),
        ], updatedAt: now)
    }
}

// MARK: - Views

struct HistoryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: HistoryEntry

    var body: some View {
        Group {
            if let stats = entry.stats {
                switch family {
                case .systemSmall: HistorySmallView(stats: stats, now: entry.date)
                case .systemMedium: HistoryMediumView(stats: stats, now: entry.date)
                default: HistoryLargeView(stats: stats, now: entry.date)
                }
            } else {
                Text("Open Burnrate").font(.callout).foregroundStyle(.secondary)
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

/// Today's total, each tool's share, and a 7-day sparkline.
struct HistorySmallView: View {
    let stats: StatsSnapshot
    let now: Date

    var body: some View {
        let week = stats.series(.week, now: now)
        let today = week.map { (name: $0.name, tokens: $0.buckets.last?.total ?? 0) }
        VStack(alignment: .leading, spacing: 0) {
            Text("Today").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(compactTokens(today.reduce(0) { $0 + $1.tokens }))
                .font(.system(size: 30, weight: .semibold, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
            HStack(spacing: 8) {
                ForEach(today, id: \.name) { t in
                    HStack(spacing: 3) {
                        Circle().fill(historyColor(t.name)).frame(width: 6, height: 6)
                        Text(compactTokens(t.tokens))
                    }
                }
            }
            .font(.caption2.weight(.medium)).foregroundStyle(.secondary).monospacedDigit()
            Spacer(minLength: 8)
            HistoryChart(series: week, range: .week, axes: false).frame(height: 44)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The week's total and each tool's, beside 7 days of stacked bars.
struct HistoryMediumView: View {
    let stats: StatsSnapshot
    let now: Date

    var body: some View {
        let week = stats.series(.week, now: now)
        HStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                SectionTotal(title: "Last 7 days", series: week)
                Spacer(minLength: 6)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(week, id: \.name) { ToolTotal(name: $0.name, tokens: $0.buckets.totalTokens) }
                }
            }
            .frame(width: 112)
            HistoryChart(series: week, range: .week)
        }
    }
}

/// 7 days of stacked bars with totals, then the last 24 hours by hour.
struct HistoryLargeView: View {
    let stats: StatsSnapshot
    let now: Date

    var body: some View {
        let week = stats.series(.week, now: now), day = stats.series(.day, now: now)
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                SectionTotal(title: "Last 7 days", series: week)
                Spacer(minLength: 16)
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(week, id: \.name) { ToolTotal(name: $0.name, tokens: $0.buckets.totalTokens) }
                }
                .frame(width: 120)
            }
            HistoryChart(series: week, range: .week)
            Divider().padding(.vertical, 2)
            HStack(alignment: .firstTextBaseline) {
                Text("Last 24 hours").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                Text(compactTokens(day.reduce(0) { $0 + $1.buckets.totalTokens }))
                    .font(.system(.callout, design: .rounded).weight(.semibold)).monospacedDigit()
            }
            HistoryChart(series: day, range: .day).frame(height: 92)
        }
    }
}

private struct SectionTotal: View {
    let title: String
    let series: [HistorySeries]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(compactTokens(series.reduce(0) { $0 + $1.buckets.totalTokens }))
                .font(.system(size: 26, weight: .semibold, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
        }
    }
}

/// Logo, name and total of one tool; the dot is its colour in the chart.
private struct ToolTotal: View {
    let name: String
    let tokens: Int

    var body: some View {
        HStack(spacing: 5) {
            ProviderIcon(name: name, size: 16)
            Text(name).font(.caption).lineLimit(1)
            Circle().fill(historyColor(name)).frame(width: 6, height: 6)
            Spacer(minLength: 4)
            Text(compactTokens(tokens)).font(.caption.weight(.semibold)).monospacedDigit()
        }
    }
}
