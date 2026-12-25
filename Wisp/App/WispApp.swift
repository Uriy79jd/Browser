import SwiftUI

@main
struct WispApp: App {
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(Style.shared.dark ? .dark : .light)
                .tint(Style.shared.accent)
                .task { SceneWatch.start(); await Shield.shared.start() }
                .task(id: Style.shared.world.id) {
                    Sounds.shared.isOn = Style.shared.sounds
                    Sounds.shared.volume = Float(Style.shared.volume)
                    await Sounds.shared.prepare(Style.shared.world)
                }
                .task {     // the Automatic sky moves with the day
                    while !Task.isCancelled { try? await Task.sleep(for: .seconds(60)); Style.shared.refresh() }
                }
                .onOpenURL { u in
                    if ["http", "https"].contains(u.scheme ?? "") { arrive(u) }
                    else if u.scheme == "wisp", let s = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "url" })?.value, let link = Address.parse(s) { arrive(link) }
                }
        }
        .onChange(of: phase) { _, p in
            switch p {
            case .active: SceneWatch.start(); Style.shared.refresh(); if Style.shared.mode == .day { Place.shared.ask() }
            case .background: Browser.shared.saveEverything(); Library.shared.flush(); Sounds.shared.sleep(); Browser.shared.unlocked = false
            default: break
            }
        }
    }
    private func arrive(_ u: URL) { if !Browser.shared.isHome { Browser.shared.insert(WebTab(), after: nil, show: true) }; Browser.shared.go(u) }
}

/// Watches the phone's own light and dark setting, which the app's look would otherwise hide.
@MainActor
enum SceneWatch {
    private static var watching = false
    static func start() {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        Style.shared.phoneIsDark = scene.traitCollection.userInterfaceStyle == .dark
        guard !watching else { return }
        watching = true
        scene.registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (s: UIWindowScene, _: UITraitCollection) in Style.shared.phoneIsDark = s.traitCollection.userInterfaceStyle == .dark }
    }
}
