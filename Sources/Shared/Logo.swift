import SwiftUI

/// Official logo copied into the bundle by build.sh ("Claude", "Codex", "ClaudeGlyph", "CodexGlyph"); nil if the source app wasn't installed.
func logoImage(_ name: String) -> NSImage? { Bundle.main.image(forResource: name) }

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
