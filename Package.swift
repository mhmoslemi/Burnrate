// swift-tools-version:5.9
// SwiftPM runs the unit tests only; build.sh builds the app and widget with swiftc (no Xcode project needed).
import PackageDescription

let package = Package(
    name: "Burnrate",
    platforms: [.macOS(.v14)],
    targets: [
        // The app's UI-free data layer, compiled from the same files build.sh uses.
        .target(
            name: "BurnrateCore",
            path: "Sources",
            exclude: ["App/BurnrateApp.swift", "App/Logos.swift", "Shared/Logo.swift", "Widget"],
            sources: [
                "Shared/Snapshot.swift", "Shared/Stats.swift", "Shared/Pace.swift", "App/Providers.swift", "App/Antigravity.swift",
                "App/LogScanner.swift", "App/ClaudeHistory.swift", "App/CodexHistory.swift",
            ]
        ),
        .testTarget(name: "BurnrateTests", dependencies: ["BurnrateCore"], path: "Tests/BurnrateTests"),
    ]
)
