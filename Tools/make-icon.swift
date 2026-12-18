// Renders the Burnrate app icon (gauge ring + flame) to a 1024 px PNG. Regenerate Resources/AppIcon.icns and docs/icon.png
// with Tools/make-icon.sh after changing it.
import SwiftUI

struct Flame: Shape {
    func path(in r: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height) }
        var path = Path()
        path.move(to: p(0.50, 1.00))
        path.addCurve(to: p(0.06, 0.62), control1: p(0.24, 1.00), control2: p(0.06, 0.86))
        path.addCurve(to: p(0.28, 0.20), control1: p(0.06, 0.44), control2: p(0.18, 0.32))
        path.addCurve(to: p(0.40, 0.44), control1: p(0.29, 0.32), control2: p(0.33, 0.40))
        path.addCurve(to: p(0.58, 0.00), control1: p(0.46, 0.28), control2: p(0.58, 0.14))
        path.addCurve(to: p(0.94, 0.60), control1: p(0.78, 0.16), control2: p(0.96, 0.36))
        path.addCurve(to: p(0.50, 1.00), control1: p(0.94, 0.86), control2: p(0.76, 1.00))
        path.closeSubpath()
        return path
    }
}

struct Icon: View {
    var body: some View {
        ZStack {
            // macOS icon grid: 824 pt body on a 1024 canvas
            RoundedRectangle(cornerRadius: 185, style: .continuous)
                .fill(LinearGradient(colors: [Color(red: 0.16, green: 0.13, blue: 0.20), Color(red: 0.05, green: 0.04, blue: 0.07)],
                                     startPoint: .top, endPoint: .bottom))
                .overlay(
                    RoundedRectangle(cornerRadius: 185, style: .continuous)
                        .fill(RadialGradient(colors: [Color(red: 1, green: 0.42, blue: 0.15).opacity(0.35), .clear],
                                             center: UnitPoint(x: 0.5, y: 0.62), startRadius: 0, endRadius: 380))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 185, style: .continuous)
                        .strokeBorder(.white.opacity(0.10), lineWidth: 3)
                )
                .frame(width: 824, height: 824)
                .shadow(color: .black.opacity(0.35), radius: 18, y: 10)

            // gauge: 270° track and a 75 % hot arc
            Circle().trim(from: 0, to: 0.75)
                .stroke(.white.opacity(0.10), style: StrokeStyle(lineWidth: 56, lineCap: .round))
                .rotationEffect(.degrees(135))
                .frame(width: 560, height: 560)
            Circle().trim(from: 0, to: 0.75 * 0.78)
                .stroke(AngularGradient(colors: [Color(red: 1, green: 0.78, blue: 0.30), Color(red: 1, green: 0.45, blue: 0.18),
                                                 Color(red: 0.93, green: 0.20, blue: 0.30)],
                                        center: .center, startAngle: .degrees(0), endAngle: .degrees(270 * 0.78)),
                        style: StrokeStyle(lineWidth: 56, lineCap: .round))
                .rotationEffect(.degrees(135))
                .frame(width: 560, height: 560)
                .shadow(color: Color(red: 1, green: 0.4, blue: 0.2).opacity(0.6), radius: 24)

            // flame
            Flame()
                .fill(LinearGradient(colors: [Color(red: 1, green: 0.86, blue: 0.35), Color(red: 1, green: 0.46, blue: 0.16),
                                              Color(red: 0.90, green: 0.18, blue: 0.28)],
                                     startPoint: .bottom, endPoint: .top))
                .frame(width: 290, height: 385)
                .shadow(color: Color(red: 1, green: 0.35, blue: 0.1).opacity(0.7), radius: 30)
                .offset(y: 14)
            Flame()
                .fill(LinearGradient(colors: [.white, Color(red: 1, green: 0.88, blue: 0.45)], startPoint: .bottom, endPoint: .top))
                .frame(width: 130, height: 172)
                .offset(x: 5, y: 112)
        }
        .frame(width: 1024, height: 1024)
    }
}

MainActor.assumeIsolated {
    let renderer = ImageRenderer(content: Icon())
    renderer.scale = 1
    guard let cg = renderer.cgImage else { fatalError("render failed") }
    let png = NSBitmapImageRep(cgImage: cg).representation(using: .png, properties: [:])!
    try! png.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
    print("wrote \(CommandLine.arguments[1])")
}
