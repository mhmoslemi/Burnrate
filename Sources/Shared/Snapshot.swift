// Compiled into both the app and the widget: the app writes this file, the widget only reads it.
import Foundation

struct Limit: Codable, Hashable {
    var label: String        // "5h", "Week", ...
    var usedPercent: Double  // 0...100
    var resetsAt: Date?
    var window: TimeInterval? = nil  // full length of the window (5 h, 7 d, ...); nil when unknown and in older files
}

struct ProviderUsage: Codable, Hashable {
    var name: String         // "Claude", "Codex"
    var limits: [Limit]      // display order; may be empty when error is set
    var error: String?       // short user-facing message when data couldn't be read
    var updatedAt: Date

    /// The binding constraint: the most-used limit.
    var maxPercent: Double? { limits.map(\.usedPercent).max() }
}

struct Snapshot: Codable {
    var providers: [ProviderUsage]

    /// Real home even inside the widget's sandbox, where homeDirectoryForCurrentUser points into the container.
    static var url: URL {
        let home = String(cString: getpwuid(getuid())!.pointee.pw_dir)
        return URL(fileURLWithPath: home)
            .appendingPathComponent("Library/Application Support/Burnrate/usage.json")
    }

    static func load() -> Snapshot? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601
        return try? d.decode(Snapshot.self, from: data)
    }

    func save() throws {
        try FileManager.default.createDirectory(at: Self.url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601
        try e.encode(self).write(to: Self.url, options: .atomic)
    }
}
