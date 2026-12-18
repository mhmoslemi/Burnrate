// Token-history chart and its helpers, shared by the popover's History tab and the Usage History widget.
import Charts
import SwiftUI

let historyWidgetKind = "UsageHistoryWidget"

/// "3.4M", "812K": localized, so "3,4 Mio." in German.
func compactTokens(_ n: Int) -> String { n.formatted(.number.notation(.compactName)) }

/// Chart colour of a tool: Claude terracotta, Codex indigo.
func historyColor(_ name: String) -> Color {
    name == "Codex" ? Color(red: 0.39, green: 0.40, blue: 0.95) : Color(red: 0.85, green: 0.47, blue: 0.34)
}

enum HistoryRange: String, CaseIterable, Identifiable {
    case day = "24h", week = "7d", month = "30d"

    var id: Self { self }
    var title: String { self == .day ? "Last 24 hours" : self == .week ? "Last 7 days" : "Last 30 days" }
    /// What one bar covers.
    var unit: Calendar.Component { self == .day ? .hour : .day }
    var perUnit: String { self == .day ? "/h" : "/day" }

    func series(_ hourly: [TokenBucket], now: Date) -> [TokenBucket] {
        switch self {
        case .day: hourly.lastHours(24, now: now)
        case .week: hourly.lastDays(7, now: now)
        case .month: hourly.lastDays(30, now: now)
        }
    }

    /// One bar's name: "3 PM", "Tue", "Dec 4".
    var barFormat: Date.FormatStyle {
        switch self {
        case .day: .dateTime.hour()
        case .week: .dateTime.weekday(.abbreviated)
        case .month: .dateTime.month(.abbreviated).day()
        }
    }

    /// Whether the bar starting at `start` gets an x-axis label: every 6 hours, every day, or each week's first day.
    func isLabeled(_ start: Date) -> Bool {
        let calendar = Calendar.current
        switch self {
        case .day: return calendar.component(.hour, from: start) % 6 == 0
        case .week: return true
        case .month: return calendar.component(.weekday, from: start) == calendar.firstWeekday
        }
    }
}

typealias HistorySeries = (name: String, buckets: [TokenBucket])

extension StatsSnapshot {
    /// Each tool's bars for `range`, ending at `now`.
    func series(_ range: HistoryRange, now: Date) -> [HistorySeries] {
        providers.map { ($0.name, range.series($0.hourly, now: now)) }
    }
}

extension Array where Element == TokenBucket {
    var totalTokens: Int { reduce(0) { $0 + $1.total } }
}

/// Stacked bars of tokens per hour or day, one colour per tool.
struct HistoryChart: View {
    let series: [HistorySeries]
    let range: HistoryRange
    var highlight: Date? = nil  // dims every other bar (hover)
    var axes = true             // false: a bare sparkline

    var body: some View {
        Chart {
            ForEach(series, id: \.name) { s in
                ForEach(s.buckets, id: \.start) { b in
                    BarMark(x: .value("Time", b.start, unit: range.unit), y: .value("Tokens", b.total),
                            width: .ratio(range == .week ? 0.6 : 0.75))
                        .foregroundStyle(by: .value("Tool", s.name))
                        .cornerRadius(range == .week ? 3 : 1.5)
                        .opacity(highlight == nil || highlight == b.start ? 1 : 0.35)
                }
            }
        }
        .chartForegroundStyleScale(domain: series.map(\.name), range: series.map { historyColor($0.name) })
        .chartLegend(.hidden)
        .chartXAxis(axes ? .visible : .hidden)
        .chartYAxis(axes ? .visible : .hidden)
        .chartXAxis {
            // At mid-bar: `centered: true` centres between marks instead, and drops the last label.
            let half: TimeInterval = range == .day ? 1800 : 43200
            AxisMarks(values: (series.first?.buckets ?? []).map(\.start).filter(range.isLabeled).map { $0 + half }) { _ in
                AxisValueLabel(format: range.barFormat, centered: false, anchor: .top)
            }
        }
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { value in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5, dash: [2, 3]))
                AxisValueLabel { if let n = value.as(Int.self) { Text(compactTokens(n)) } }
            }
        }
    }
}
