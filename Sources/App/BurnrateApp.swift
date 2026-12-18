import SwiftUI
import ServiceManagement
import WidgetKit

@MainActor final class Store: ObservableObject {
    @Published var claude: ProviderUsage
    @Published var codex: ProviderUsage
    @Published var antigravity: ProviderUsage
    @Published var updatedAt: Date?
    @Published private(set) var stats = StatsSnapshot.load()  // token history; from disk first, so the popover has it at once
    @Published private(set) var archivesSkipped = 0  // compressed Codex logs unread because zstd is missing
    private var statsCheckedAt = Date.distantPast
    private var statsBusy = false
    private var lastClaudeFetch = Date.distantPast
    private var lastVisible = ""
    private var menuBarCache: (key: String, image: NSImage)?

    init() {
        let saved = Snapshot.load()?.providers ?? []
        func initial(_ name: String) -> ProviderUsage {
            saved.first { $0.name == name } ?? ProviderUsage(name: name, limits: [], error: nil, updatedAt: .distantPast)
        }
        claude = initial("Claude")
        codex = initial("Codex")
        antigravity = initial("Antigravity")
        installVendorLogos()
        Task {
            while true {
                await refresh(claudeEvery: 300)
                try? await Task.sleep(for: .seconds(60))
            }
        }
        Task {
            while true {
                refreshStats()
                try? await Task.sleep(for: .seconds(600))
            }
        }
    }

    /// Every provider, in display order.
    var all: [ProviderUsage] { [claude, codex, antigravity] }

    /// Official glyphs + percentages of the providers not hidden, drawn as one template image so it tints like a native
    /// menu bar icon. With everything hidden it's just a flame, so the item stays clickable.
    func menuBarImage(hidden: Set<String>) -> NSImage {
        func pct(_ p: ProviderUsage) -> String { p.maxPercent.map { "\(Int($0.rounded()))%" } ?? "–" }
        let shown = all.filter { !hidden.contains($0.name) }
        // Redrawing costs far more than the minute-by-minute refresh itself, so only redraw when the text changes.
        let key = shown.map { "\($0.name)=\(pct($0))" }.joined(separator: " ")
        if let cache = menuBarCache, cache.key == key { return cache.image }
        let content = HStack(spacing: 8) {
            if shown.isEmpty { Image(systemName: "flame.fill") }
            ForEach(shown, id: \.name) { p in
                HStack(spacing: 3) {
                    if let glyph = logoImage("\(p.name)Glyph") {
                        Image(nsImage: glyph).resizable().frame(width: 15, height: 15)
                    } else {
                        Text(p.name.prefix(1))
                    }
                    Text(pct(p))
                }
            }
        }
        .font(.system(size: 13, weight: .medium)).monospacedDigit().foregroundStyle(.black)
        let renderer = ImageRenderer(content: content)
        renderer.scale = NSScreen.main?.backingScaleFactor ?? 2
        let image = renderer.nsImage ?? NSImage()
        image.isTemplate = true
        menuBarCache = (key, image)
        return image
    }

    /// Codex and Antigravity (both local) always; Claude only when its last fetch is at least `claudeEvery` seconds old.
    func refresh(claudeEvery interval: TimeInterval) async {
        // Local tools first and published on their own, so a slow/stuck Claude fetch (e.g. keychain prompt) can't hold
        // them back.
        async let newAntigravity = fetchAntigravity(previous: antigravity.limits)
        codex = await fetchCodex()
        antigravity = await newAntigravity
        updatedAt = Date()
        publish()
        if Date().timeIntervalSince(lastClaudeFetch) >= interval {
            lastClaudeFetch = Date()
            claude = await fetchClaude(previous: claude.limits)
            publish()
        }
    }

    /// Re-reads the token logs off the main thread, unless a read is already running or the last one is newer than
    /// `maxAge` seconds. Saves stats.json, publishes and reloads the history widget only when the numbers changed.
    func refreshStats(ifOlderThan maxAge: TimeInterval = 0) {
        guard !statsBusy, Date().timeIntervalSince(statsCheckedAt) >= maxAge else { return }
        statsBusy = true
        let old = stats?.providers
        Task {
            let (fresh, skipped) = await Task.detached(priority: .utility) { () -> (StatsSnapshot?, Int) in
                let providers = [ProviderHistory(name: "Claude", hourly: readClaudeHistory()),
                                 ProviderHistory(name: "Codex", hourly: readCodexHistory())]
                let skipped = codexArchivesSkipped  // only valid right after readCodexHistory(), on this task
                guard providers != old else { return (nil, skipped) }
                let snapshot = StatsSnapshot(providers: providers, updatedAt: Date())
                do { try snapshot.save() } catch { print("Burnrate: could not save stats: \(error)") }
                return (snapshot, skipped)
            }.value
            statsBusy = false
            statsCheckedAt = Date()
            if archivesSkipped != skipped { archivesSkipped = skipped }
            if let fresh {
                stats = fresh
                WidgetCenter.shared.reloadTimelines(ofKind: historyWidgetKind)
            }
        }
    }

    private func publish() {
        let snapshot = Snapshot(providers: all)
        do { try snapshot.save() } catch { print("Burnrate: could not save snapshot: \(error)") }
        // Widget reloads are budgeted: only ask when something the widget shows has changed.
        let visible = snapshot.providers.map { p in
            "\(p.name) \(p.error ?? "") " + p.limits.map { "\($0.label)=\(Int($0.usedPercent.rounded()))" }.joined(separator: ",")
        }.joined(separator: "|")
        if visible != lastVisible {
            lastVisible = visible
            WidgetCenter.shared.reloadTimelines(ofKind: "UsageWidget")  // the history widget has its own reloads
        }
    }
}

/// Comma-separated names of providers hidden from the menu bar (they still show in the popover and widgets).
let hiddenInMenuBarKey = "hiddenInMenuBar"

func hiddenSet(_ stored: String) -> Set<String> { Set(stored.split(separator: ",").map(String.init)) }

@main
struct BurnrateApp: App {
    @StateObject private var store = Store()
    @AppStorage(hiddenInMenuBarKey) private var hiddenInMenuBar = ""

    var body: some Scene {
        MenuBarExtra {
            MenuView().environmentObject(store)
        } label: {
            Image(nsImage: store.menuBarImage(hidden: hiddenSet(hiddenInMenuBar)))
        }
        .menuBarExtraStyle(.window)
    }
}

struct MenuView: View {
    @EnvironmentObject var store: Store
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @State private var refreshing = false
    @State private var spin = 0.0  // degrees; each click adds one full, eased turn
    @State private var showHistory = false
    @AppStorage(hiddenInMenuBarKey) private var hiddenInMenuBar = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("View", selection: $showHistory) {
                Text("Limits").tag(false)
                Text("History").tag(true)
            }
            .pickerStyle(.segmented).labelsHidden()
            if showHistory {
                StatsView(stats: store.stats, codexArchivesSkipped: store.archivesSkipped)  // only built while visible, so charts cost nothing otherwise
            } else {
                ForEach(store.all, id: \.name) { ProviderCard(usage: $0) }
            }
            HStack(spacing: 14) {
                if let updated = store.updatedAt {
                    Text("Updated \(updated.formatted(date: .omitted, time: .shortened))").font(.caption)
                }
                Spacer()
                Button {
                    // One smooth turn per click; a looping animation would snap back when the refresh ends.
                    withAnimation(.easeInOut(duration: 0.7)) { spin += 360 }
                    refreshing = true
                    store.refreshStats()
                    Task { await store.refresh(claudeEvery: 60); refreshing = false }
                } label: {
                    Image(systemName: "arrow.clockwise").rotationEffect(.degrees(spin))
                }
                .disabled(refreshing)
                .help("Refresh now")
                Menu {
                    Section("Show in Menu Bar") {
                        ForEach(store.all, id: \.name) { p in Toggle(p.name, isOn: shownInMenuBar(p.name)) }
                    }
                    Divider()
                    Toggle("Launch at Login", isOn: Binding(get: { launchAtLogin }, set: setLaunchAtLogin))
                    Divider()
                    Button("Quit Burnrate") { NSApplication.shared.terminate(nil) }.keyboardShortcut("q")
                } label: {
                    Image(systemName: "gearshape")
                }
                .menuStyle(.borderlessButton)
                .menuIndicator(.hidden)
                .fixedSize()
                .help("Settings")
            }
            .buttonStyle(.borderless)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
            if let loginError { Text(loginError).font(.caption).foregroundStyle(.red) }
        }
        .padding(12)
        .frame(width: 300)
        // The popover's window becomes key each time it opens.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            store.refreshStats(ifOlderThan: 120)
        }
    }

    private func shownInMenuBar(_ name: String) -> Binding<Bool> {
        Binding(get: { !hiddenSet(hiddenInMenuBar).contains(name) }, set: { show in
            var hidden = hiddenSet(hiddenInMenuBar)
            if show { hidden.remove(name) } else { hidden.insert(name) }
            hiddenInMenuBar = hidden.sorted().joined(separator: ",")
        })
    }

    private func setLaunchAtLogin(_ on: Bool) {
        do {
            try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister()
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        let status = SMAppService.mainApp.status
        launchAtLogin = status == .enabled
        if status == .requiresApproval { loginError = "Allow Burnrate in System Settings › General › Login Items" }
    }
}

struct ProviderCard: View {
    let usage: ProviderUsage

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                ProviderIcon(name: usage.name, size: 26)
                Text(usage.name).font(.headline)
                Spacer()
                if let p = usage.maxPercent {
                    Text("\(Int(p.rounded()))%").font(.title3.weight(.semibold)).monospacedDigit()
                        .foregroundStyle(usageColor(p))
                }
            }
            ForEach(usage.limits, id: \.label) { limit in
                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text(limit.label)
                        Spacer()
                        Text(["\(Int(limit.usedPercent.rounded()))% used", resetText(limit.resetsAt, now: Date())]
                            .compactMap { $0 }.joined(separator: " · "))
                            .foregroundStyle(.secondary)
                    }
                    .font(.caption)
                    UsageMeter(percent: limit.usedPercent)
                    if let p = pace(of: limit, now: Date()) { PaceLabel(pace: p) }
                }
            }
            if let error = usage.error {
                Text(error).font(.caption).foregroundStyle(.secondary)
            }
            if usage.error == antigravityNotSignedIn {
                Button("Sign in to Antigravity…", action: openAntigravityLogin).controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(.quaternary.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
    }
}
