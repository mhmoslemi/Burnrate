import AppKit

/// Copies each vendor's own logo from its app installed on this Mac into `logosDirectory`, where the app and the
/// sandboxed widget read it. Nothing is bundled, so Burnrate never redistributes these trademarks; a vendor whose app
/// isn't installed simply shows its initial.
func installVendorLogos() {
    let fm = FileManager.default
    let extensions = fm.homeDirectoryForCurrentUser.appendingPathComponent(".vscode/extensions").path
    let antigravity = (try? fm.contentsOfDirectory(atPath: extensions))?
        .filter { $0.hasPrefix("google.google-antigravity-") }.sorted().last.map { "\(extensions)/\($0)/img" }
    let sources: [(name: String, path: String?)] = [
        ("Claude.png", "/Applications/Claude.app/Contents/Resources/electron.icns"),
        ("ClaudeGlyph.png", "/Applications/Claude.app/Contents/Resources/TrayIconTemplate@3x.png"),
        ("Codex.png", "/Applications/ChatGPT.app/Contents/Resources/icon-codex-light.png"),
        ("CodexGlyph.svg", "/Applications/ChatGPT.app/Contents/Resources/Spot.app/Contents/Resources/"
            + "Package_MainDotTranscript.bundle/Contents/Resources/codex.svg"),
        ("Antigravity.png", antigravity.map { "\($0)/logo.png" }),
        ("AntigravityGlyph.svg", antigravity.map { "\($0)/logo.svg" }),
    ]
    try? fm.createDirectory(at: logosDirectory, withIntermediateDirectories: true)
    for (name, path) in sources {
        guard let path, fm.fileExists(atPath: path) else { continue }
        let dest = logosDirectory.appendingPathComponent(name)
        try? fm.removeItem(at: dest)
        if name.contains("Glyph") {
            try? fm.copyItem(atPath: path, toPath: dest.path)  // small monochrome glyphs: keep as they are
        } else if let image = NSImage(contentsOfFile: path), let png = pngData(image, side: 256) {
            try? png.write(to: dest)  // app icons (icns or 1024 px png) -> 256 px png
        }
    }
}

private func pngData(_ image: NSImage, side: Int) -> Data? {
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                                     samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                     bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    image.draw(in: NSRect(x: 0, y: 0, width: side, height: side))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])
}

/// Opens Terminal running `agy login`, Antigravity's own sign-in flow; Burnrate never sees the credentials.
func openAntigravityLogin() {
    let script = FileManager.default.temporaryDirectory.appendingPathComponent("burnrate-antigravity-login.command")
    let agy = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".gemini/bin/agy").path
    try? "#!/bin/sh\nexec '\(agy)' login\n".write(to: script, atomically: true, encoding: .utf8)
    try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
    NSWorkspace.shared.open(script)
}
