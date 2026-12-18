import Charts
import SwiftUI

/// The popover's History tab: tokens per hour or day, stacked by tool, then each tool's total for the range.
struct StatsView: View {
    let stats: StatsSnapshot?
    var codexArchivesSkipped = 0
    @AppStorage("historyRange") private var range = HistoryRange.week
    @State private var hovered: Date?  // start of the bar under the pointer

    var body: some View {
        let series = stats?.series(range, now: Date()) ?? []
        let total = series.reduce(0) { $0 + $1.buckets.totalTokens }
        let hoveredTotal = hovered.map { h in series.reduce(0) { $0 + ($1.buckets.first { $0.start == h }?.total ?? 0) } }
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(hovered.map { $0.formatted(hoverFormat) } ?? range.title)
                        .font(.caption).foregroundStyle(.secondary)
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text(stats == nil ? "–" : compactTokens(hoveredTotal ?? total))
                            .font(.system(.title2, design: .rounded).weight(.semibold)).monospacedDigit()
                        Text("tokens").font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Picker("Range", selection: $range) {
                    ForEach(HistoryRange.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented).labelsHidden().controlSize(.small).fixedSize()
            }
            if stats == nil {
                Text("Reading local logs…").font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 140)
            } else {
                HistoryChart(series: series, range: range, highlight: hovered)
                    .frame(height: 140)
                    .chartOverlay { proxy in
                        GeometryReader { geo in
                            Color.clear.contentShape(Rectangle()).onContinuousHover { phase in
                                var bar: Date?
                                if case .active(let p) = phase, let plot = proxy.plotFrame,
                                   let x: Date = proxy.value(atX: p.x - geo[plot].minX) {
                                    bar = series.first?.buckets.last { $0.start <= x }?.start
                                }
                                if bar != hovered { hovered = bar }
                            }
                        }
                    }
            }
            VStack(spacing: 10) {
                ForEach(series, id: \.name) { s in
                    ToolRow(name: s.name, value: compactTokens(s.buckets.totalTokens), detail: summary(s.buckets))
                }
                ToolRow(name: "Antigravity", value: nil, detail: "No local token logs to chart")
            }
            .padding(10)
            .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
            let cached = series.reduce(0) { $0 + $1.buckets.reduce(0) { $0 + $1.cacheRead } }
            Text(cached > 0 ? "Totals exclude cache reads (\(compactTokens(cached)) this range)" : "Totals exclude cache reads")
                .font(.caption2).foregroundStyle(.tertiary).padding(.horizontal, 4)
            if codexArchivesSkipped > 0 {
                // Codex compresses logs after about a week; without zstd those days are missing.
                Label("Older Codex logs are compressed. Run `brew install zstd` for the full 30 days.",
                      systemImage: "info.circle")
                    .font(.caption2).foregroundStyle(.secondary).padding(.horizontal, 4)
            }
        }
    }

    private var hoverFormat: Date.FormatStyle {
        range == .day ? .dateTime.weekday(.abbreviated).hour().minute() : .dateTime.weekday(.abbreviated).month(.abbreviated).day()
    }

    /// "avg 3.1M/day · peak Tue"
    private func summary(_ buckets: [TokenBucket]) -> String {
        let total = buckets.totalTokens
        guard total > 0, let peak = buckets.max(by: { $0.total < $1.total }) else { return "No usage" }
        let when = peak.start.formatted(range == .day ? .dateTime.hour().minute() : range.barFormat)  // "15:00", not "15"
        return "avg \(compactTokens(total / buckets.count))\(range.perUnit) · peak \(when)"
    }
}

private struct ToolRow: View {
    let name: String
    let value: String?
    let detail: String

    var body: some View {
        HStack(spacing: 8) {
            ProviderIcon(name: name, size: 24)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 5) {
                    Text(name).font(.subheadline.weight(.semibold))
                    if value != nil { Circle().fill(historyColor(name)).frame(width: 7, height: 7) }
                }
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer()
            if let value { Text(value).font(.system(.headline, design: .rounded)).monospacedDigit() }
        }
    }
}
