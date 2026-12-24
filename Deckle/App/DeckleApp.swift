import AppIntents
import SwiftUI

@main
struct DeckleApp: App {
    @Environment(\.scenePhase) private var phase
    @State private var look = Look.shared
    @State private var browser = Browser.shared

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(browser.paper.dark ? .dark : .light)
                .tint(browser.paper.spot)
                .task {
                    Watch.start()
                    Demo.stage()
                    Sounds.shared.on = look.sounds; Sounds.shared.volume = Float(look.volume)
                    Sounds.shared.tune(to: look.paper)
                    await Blocker.shared.start()
                }
                .onOpenURL { u in
                    if ["http", "https"].contains(u.scheme ?? "") { arrive(u) }
                    else if u.scheme == "deckle" {
                        let q = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems
                        if let s = q?.first(where: { $0.name == "url" })?.value, let link = Address.parse(s) { arrive(link) } else { browser.newTab(private: u.host() == "private", search: true) }
                    }
                }
                .onReceive(NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)) { _ in browser.settle(hard: true) }
        }
        .onChange(of: phase) { _, p in
            switch p {
            case .active: Watch.start(); browser.covered = false
            case .inactive: browser.covered = true
            case .background:
                browser.saveEverything(); Library.shared.flush(); Sounds.shared.remember()
                if Reciter.shared.at == nil { Sounds.shared.rest() }
                browser.locked = browser.tabs.contains(where: \.isPrivate)
                if look.shredOnLeave { leaveNothing() }
            default: break
            }
        }
    }
    private func arrive(_ u: URL) { if !browser.isHome || browser.isPrivate { browser.insert(Tab(), after: nil, show: true) }; browser.go(u) }
    /// Clears cookies and history as the app closes, but keeps the tabs that are open.
    private func leaveNothing() {
        let id = UIApplication.shared.beginBackgroundTask()
        Task { await browser.wipe(); Library.shared.flush(); UIApplication.shared.endBackgroundTask(id) }
    }
}

/// Notices the phone's own light and dark setting, which the app's look would otherwise hide.
@MainActor
enum Watch {
    private static var on = false
    static func start() {
        guard let s = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        Look.shared.phoneIsDark = s.traitCollection.userInterfaceStyle == .dark
        guard !on else { return }
        on = true
        s.registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (s: UIWindowScene, _: UITraitCollection) in Look.shared.phoneIsDark = s.traitCollection.userInterfaceStyle == .dark }
    }
}

extension Browser {
    /// Private tabs are always on black paper, so there's no mistaking them.
    var paper: Paper { (desk ? privateDesk : isPrivate) ? Paper.find("carbon") : Look.shared.paper }
}

// MARK: - Siri and Shortcuts

struct SearchIntent: AppIntent {
    static let title: LocalizedStringResource = "Search the web"
    static let openAppWhenRun = true
    @Parameter(title: "Search for") var words: String?
    @MainActor func perform() async throws -> some IntentResult {
        Browser.shared.newTab()
        if let words, !words.isEmpty { Browser.shared.go(words) } else { Browser.shared.openSearch("") }
        return .result()
    }
}
struct PrivateIntent: AppIntent {
    static let title: LocalizedStringResource = "Open a private tab"
    static let openAppWhenRun = true
    @MainActor func perform() async throws -> some IntentResult { Browser.shared.newTab(private: true, search: true); return .result() }
}
struct DeckleShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SearchIntent(), phrases: ["Search with \(.applicationName)", "New tab in \(.applicationName)"], shortTitle: "Search", systemImageName: "magnifyingglass")
        AppShortcut(intent: PrivateIntent(), phrases: ["Private tab in \(.applicationName)"], shortTitle: "Private tab", systemImageName: "eye.slash")
    }
}
