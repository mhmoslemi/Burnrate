// Widget extension: only reads the snapshot the app writes; never fetches anything itself.
import SwiftUI
import WidgetKit

@main
struct UsageWidgets: WidgetBundle {
    var body: some Widget { UsageWidget() }
}

struct UsageWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "UsageWidget", provider: Provider()) { UsageView(entry: $0) }
            .configurationDisplayName("AI Usage")
            .description("Claude & Codex limits")
            .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Timeline

struct Entry: TimelineEntry {
    let date: Date
    let snapshot: Snapshot?
}

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Entry { Entry(date: .now, snapshot: .sample) }

    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
        completion(Entry(date: .now, snapshot: context.isPreview ? .sample : Snapshot.load()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
        let now = Date.now
        // The app also calls reloadAllTimelines() on every data change; this is just the fallback.
        let snapshot = Snapshot.load()
        var entries = [Entry(date: now, snapshot: snapshot)]
        // A later entry turns the "stale" note on even if reloads stop (e.g. WidgetKit's reload budget runs out).
        if let newest = snapshot?.providers.map(\.updatedAt).max(), newest.addingTimeInterval(30 * 60 + 1) > now {
            entries.append(Entry(date: newest.addingTimeInterval(30 * 60 + 1), snapshot: snapshot))
        }
        completion(Timeline(entries: entries, policy: .after(now.addingTimeInterval(15 * 60))))
    }
}

extension Snapshot {
    static var sample: Snapshot {
        let now = Date.now
        return Snapshot(providers: [
            ProviderUsage(name: "Claude", limits: [
                Limit(label: "5h", usedPercent: 42, resetsAt: now.addingTimeInterval(2 * 3600 + 14 * 60)),
                Limit(label: "Week", usedPercent: 18, resetsAt: now.addingTimeInterval(4 * 86400)),
            ], error: nil, updatedAt: now),
            ProviderUsage(name: "Codex", limits: [
                Limit(label: "Week", usedPercent: 93, resetsAt: now.addingTimeInterval(86400 + 3 * 3600)),
            ], error: nil, updatedAt: now),
        ])
    }

    /// True when even the freshest provider is older than 30 minutes.
    func isStale(at now: Date) -> Bool {
        guard let newest = providers.map(\.updatedAt).max() else { return false }
        return now.timeIntervalSince(newest) > 30 * 60
    }
}

// MARK: - Views

struct UsageView: View {
    @Environment(\.widgetFamily) private var family
    let entry: Entry

    var body: some View {
        Group {
            if let s = entry.snapshot, !s.providers.isEmpty {
                VStack(spacing: 6) {
                    if family == .systemSmall { SmallView(snapshot: s) } else { MediumView(snapshot: s, now: entry.date) }
                    if s.isStale(at: entry.date) {
                        Label("stale", systemImage: "clock.badge.exclamationmark")
                            .font(.caption2).foregroundStyle(.secondary)
                    }
                }
            } else {
                Text("Open Burnrate").font(.callout).foregroundStyle(.secondary)
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }
}

struct SmallView: View {
    let snapshot: Snapshot

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(snapshot.providers, id: \.name) { p in
                VStack(spacing: 4) {
                    Ring(percent: p.maxPercent, name: p.name).frame(width: 58, height: 58)
                    Text(p.maxPercent.map { "\(Int($0.rounded()))%" } ?? "–")
                        .font(.system(.callout, design: .rounded).weight(.semibold)).monospacedDigit()
                    if p.limits.isEmpty, let error = p.error {
                        Text(error).font(.system(size: 9)).foregroundStyle(.secondary)
                            .multilineTextAlignment(.center).lineLimit(3)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

struct Ring: View {
    let percent: Double?
    let name: String

    var body: some View {
        ZStack {
            Circle().stroke(.quaternary, lineWidth: 6)
            if let percent {
                Circle().trim(from: 0, to: min(max(percent, 0), 100) / 100)
                    .stroke(usageColor(percent), style: StrokeStyle(lineWidth: 6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            ProviderIcon(name: name, size: 30)
        }
    }
}

struct MediumView: View {
    let snapshot: Snapshot
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(snapshot.providers, id: \.name) { p in
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        ProviderIcon(name: p.name, size: 22)
                        Text(p.name).font(.headline)
                    }
                    .frame(width: 84, alignment: .leading)
                    VStack(alignment: .leading, spacing: 4) {
                        if p.limits.isEmpty {
                            Text(p.error ?? "No data").font(.caption).foregroundStyle(.secondary)
                        }
                        ForEach(p.limits, id: \.label) { LimitRow(limit: $0, now: now) }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct LimitRow: View {
    let limit: Limit
    let now: Date

    var body: some View {
        HStack(spacing: 6) {
            Text(limit.label).font(.caption).foregroundStyle(.secondary).lineLimit(1).frame(width: 42, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.quaternary)
                    Capsule().fill(usageColor(limit.usedPercent))
                        .frame(width: g.size.width * min(max(limit.usedPercent, 0), 100) / 100)
                }
            }
            .frame(height: 5)
            Text("\(Int(limit.usedPercent.rounded()))%")
                .font(.caption.weight(.semibold)).monospacedDigit().frame(width: 34, alignment: .trailing)
            Group {
                // .relative keeps counting down between timeline reloads.
                if let r = limit.resetsAt, r > now { Text(r, style: .relative) } else { Text("—") }
            }
            .font(.caption2).foregroundStyle(.secondary).monospacedDigit()
            .lineLimit(1).frame(width: 70, alignment: .trailing)
        }
    }
}
