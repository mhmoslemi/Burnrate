// Renders the README images (docs/hero.png, docs/widgets.png, docs/history.png) from the app's real SwiftUI views with sample data.
// Run Tools/make-screenshots.sh; it compiles this together with the app and widget sources.
import SwiftUI

let now = Date()
func inHours(_ h: Double) -> Date { now.addingTimeInterval(h * 3600) }
let fiveHours: TimeInterval = 5 * 3600, week: TimeInterval = 7 * 86400

let sample = Snapshot(providers: [
    ProviderUsage(name: "Claude", limits: [
        Limit(label: "5h", usedPercent: 42, resetsAt: inHours(2.2), window: fiveHours),
        Limit(label: "Week", usedPercent: 49, resetsAt: inHours(65), window: week),
        Limit(label: "Fable", usedPercent: 81, resetsAt: inHours(65), window: week),
    ], error: nil, updatedAt: now),
    ProviderUsage(name: "Codex", limits: [
        Limit(label: "5h", usedPercent: 18, resetsAt: inHours(3.4), window: fiveHours),
        Limit(label: "Week", usedPercent: 64, resetsAt: inHours(96), window: week),
    ], error: nil, updatedAt: now),
    ProviderUsage(name: "Antigravity", limits: [
        Limit(label: "Gemini 3 Pro", usedPercent: 27, resetsAt: inHours(2.9), window: fiveHours),
        Limit(label: "Claude Sonnet 4.5", usedPercent: 58, resetsAt: inHours(1.9), window: fiveHours),
    ], error: nil, updatedAt: now),
])

let ember = LinearGradient(colors: [Color(red: 0.07, green: 0.06, blue: 0.12), Color(red: 0.20, green: 0.08, blue: 0.13),
                                    Color(red: 0.42, green: 0.15, blue: 0.08)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)

/// The menu bar with Burnrate's item highlighted, as when its popover is open.
struct MenuBarShot: View {
    var body: some View {
        HStack(spacing: 20) {
            Image(systemName: "apple.logo")
            Text("Finder").fontWeight(.bold)
            Text("File"); Text("Edit"); Text("View")
            Spacer()
            HStack(spacing: 9) {
                ForEach(sample.providers, id: \.name) { p in
                    HStack(spacing: 3) {
                        if let glyph = logoImage("\(p.name)Glyph") {
                            Image(nsImage: glyph).renderingMode(.template).resizable().frame(width: 14, height: 14)
                        }
                        Text("\(Int(p.maxPercent ?? 0))%")
                    }
                }
            }
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background(.white.opacity(0.2), in: RoundedRectangle(cornerRadius: 5))
            Image(systemName: "wifi")
            Image(systemName: "battery.75percent")
            Text("Fri Dec 18  2:41 PM")
        }
        .font(.system(size: 13, weight: .medium)).monospacedDigit()
        .padding(.horizontal, 16).frame(height: 30)
        .background(.black.opacity(0.28))
    }
}

/// The popover as the app draws it (static footer: AppKit buttons can't be rendered to an image).
struct PopoverShot: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(sample.providers, id: \.name) { ProviderCard(usage: $0) }
            HStack(spacing: 14) {
                Text("Updated 2:41 PM").font(.caption)
                Spacer()
                Image(systemName: "arrow.clockwise")
                Image(systemName: "gearshape")
            }
            .foregroundStyle(.secondary).padding(.horizontal, 4)
        }
        .padding(12)
        .frame(width: 300)
        .background(Color(white: 0.13).opacity(0.97), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(.white.opacity(0.12)))
        .shadow(color: .black.opacity(0.5), radius: 30, y: 16)
    }
}

/// A widget as it sits on the desktop.
struct WidgetShot<Content: View>: View {
    let width: CGFloat, height: CGFloat
    @ViewBuilder let content: Content

    var body: some View {
        content
            .padding(16)
            .frame(width: width, height: height)
            .background(Color(white: 0.12).opacity(0.92), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(.white.opacity(0.08)))
            .shadow(color: .black.opacity(0.35), radius: 20, y: 10)
    }
}

struct Hero: View {
    let history = StatsSnapshot.sample(now: now)

    var body: some View {
        ZStack(alignment: .top) {
            ember
            RadialGradient(colors: [Color(red: 1, green: 0.45, blue: 0.15).opacity(0.35), .clear],
                           center: UnitPoint(x: 0.2, y: 1.0), startRadius: 0, endRadius: 650)
            VStack(spacing: 0) {
                MenuBarShot()
                HStack(alignment: .top, spacing: 0) {
                    VStack(alignment: .leading, spacing: 30) {
                        HStack(spacing: 18) {
                            Image(nsImage: NSImage(contentsOfFile: "docs/icon.png")!).resizable().frame(width: 92, height: 92)
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Burnrate").font(.system(size: 52, weight: .bold, design: .rounded))
                                Text("Your AI limits, at a glance.").font(.system(size: 22, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.7))
                            }
                        }
                        VStack(alignment: .leading, spacing: 18) {
                            HStack(alignment: .top, spacing: 18) {
                                WidgetShot(width: 170, height: 170) { SmallView(snapshot: sample) }
                                WidgetShot(width: 364, height: 170) { MediumView(snapshot: sample, now: now) }
                            }
                            HStack(alignment: .top, spacing: 18) {
                                WidgetShot(width: 170, height: 170) { HistorySmallView(stats: history, now: now) }
                                WidgetShot(width: 364, height: 170) { HistoryMediumView(stats: history, now: now) }
                            }
                        }
                    }
                    .padding(.top, 64)
                    Spacer()
                    PopoverShot().padding(.top, 6).padding(.trailing, 176)
                }
                .padding(.leading, 64)
            }
        }
        .frame(width: 1400, height: 600)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }
}

struct WidgetsShot: View {
    var body: some View {
        ZStack {
            ember
            HStack(alignment: .top, spacing: 22) {
                VStack(spacing: 22) {
                    HStack(spacing: 22) {
                        WidgetShot(width: 170, height: 170) { SmallView(snapshot: sample) }
                        WidgetShot(width: 170, height: 170) {
                            SmallView(snapshot: Snapshot(providers: Array(sample.providers.prefix(2))))
                        }
                    }
                    WidgetShot(width: 364, height: 170) { MediumView(snapshot: sample, now: now) }
                }
                WidgetShot(width: 364, height: 382) { LargeView(snapshot: sample, now: now) }
            }
        }
        .frame(width: 900, height: 470)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }
}

/// The Usage History widget in all three sizes, with plausible sample history.
struct HistoryShot: View {
    let stats = StatsSnapshot.sample(now: now)

    var body: some View {
        ZStack {
            ember
            HStack(alignment: .top, spacing: 22) {
                VStack(spacing: 22) {
                    WidgetShot(width: 364, height: 170) { HistoryMediumView(stats: stats, now: now) }
                    HStack(spacing: 22) {
                        WidgetShot(width: 170, height: 170) { HistorySmallView(stats: stats, now: now) }
                        WidgetShot(width: 170, height: 170) { SmallView(snapshot: sample) }
                    }
                }
                WidgetShot(width: 364, height: 382) { HistoryLargeView(stats: stats, now: now) }
            }
        }
        .frame(width: 900, height: 470)
        .foregroundStyle(.white)
        .environment(\.colorScheme, .dark)
    }
}

@MainActor func save<V: View>(_ view: V, _ path: String) {
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2
    let png = NSBitmapImageRep(cgImage: renderer.cgImage!).representation(using: .png, properties: [:])!
    try! png.write(to: URL(fileURLWithPath: path))
    print("wrote \(path)")
}

MainActor.assumeIsolated {
    save(Hero(), "docs/hero.png")
    save(WidgetsShot(), "docs/widgets.png")
    save(HistoryShot(), "docs/history.png")
}
