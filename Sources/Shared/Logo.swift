import SwiftUI

/// Folder where the app copies the vendors' logos from their installed apps; the sandboxed widget reads it too.
var logosDirectory: URL { Snapshot.url.deletingLastPathComponent().appendingPathComponent("Logos") }

/// Official logo ("Claude", "ClaudeGlyph", "Codex", …) as png or svg; nil if that vendor's app isn't installed.
func logoImage(_ name: String) -> NSImage? {
    ["png", "svg"].lazy.compactMap { NSImage(contentsOf: logosDirectory.appendingPathComponent("\(name).\($0)")) }.first
}

/// Colour app icon for a provider, falling back to its initial in a circle.
struct ProviderIcon: View {
    let name: String
    var size: CGFloat = 22

    var body: some View {
        if let img = logoImage(name) {
            Image(nsImage: img).resizable().interpolation(.high).frame(width: size, height: size)
        } else {
            Text(name.prefix(1)).font(.system(size: size * 0.5, weight: .bold))
                .frame(width: size, height: size).background(.quaternary, in: Circle())
        }
    }
}

func usageColor(_ percent: Double) -> Color {
    percent < 70 ? .green : percent < 90 ? .orange : .red
}
