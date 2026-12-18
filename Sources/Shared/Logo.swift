import SwiftUI

/// Folder where the app copies the vendors' logos from their installed apps; the sandboxed widget reads it too.
var logosDirectory: URL { Snapshot.url.deletingLastPathComponent().appendingPathComponent("Logos") }

private var logoCache: [String: NSImage?] = [:]
private let logoLock = NSLock()

/// Official logo ("Claude", "ClaudeGlyph", "Codex", …) as png or svg; nil if that vendor's app isn't installed.
/// Read from disk once per process, since the menu bar redraws it every minute.
func logoImage(_ name: String) -> NSImage? {
    logoLock.withLock {
        if let cached = logoCache[name] { return cached }
        let image = ["png", "svg"].lazy
            .compactMap { NSImage(contentsOf: logosDirectory.appendingPathComponent("\(name).\($0)")) }.first
        logoCache[name] = image
        return image
    }
}

/// Colour app icon for a provider, falling back to its initial in a circle.
struct ProviderIcon: View {
    let name: String
    var size: CGFloat = 22

    var body: some View {
        // A CGImage, not Image(nsImage:): WidgetKit can't archive file-backed NSImages and shows a redacted placeholder.
        if let cg = logoImage(name)?.cgImage(forProposedRect: nil, context: nil, hints: nil) {
            Image(decorative: cg, scale: 1).resizable().interpolation(.high).frame(width: size, height: size)
        } else {
            Text(name.prefix(1)).font(.system(size: size * 0.5, weight: .bold))
                .frame(width: size, height: size).background(.quaternary, in: Circle())
        }
    }
}

func usageColor(_ percent: Double) -> Color {
    percent < 70 ? .green : percent < 90 ? .orange : .red
}

extension Pace {
    /// Whether this projection is worth interrupting for (the limit runs out before it resets, or already has).
    var isWarning: Bool { if case .onTrack = self { false } else { true } }
}

/// Burn-rate line under a limit: quiet when on track, orange when the limit will run out before it resets.
struct PaceLabel: View {
    let pace: Pace
    var now = Date()

    var body: some View {
        let (symbol, color): (String, Color) = switch pace {
        case .onTrack: ("checkmark.circle", .secondary)
        case .hitsLimit: ("flame.fill", .orange)
        case .limitReached: ("exclamationmark.octagon.fill", .red)
        }
        Label(paceText(pace, now: now), systemImage: symbol)
            .font(.caption2)
            .foregroundStyle(color)
            .lineLimit(1)
    }
}

/// Thin rounded bar filled to `percent` (0–100) in the usage colour; pure SwiftUI so widgets and snapshots can draw it.
struct UsageMeter: View {
    let percent: Double

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.quaternary)
                Capsule().fill(usageColor(percent)).frame(width: g.size.width * min(max(percent, 0), 100) / 100)
            }
        }
        .frame(height: 5)
    }
}
