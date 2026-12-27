import SwiftUI

@main
struct WispApp: App {
    @Environment(\.scenePhase) private var phase

    init() { Vault.arrive() }        // a backup you opened goes in before anything is read

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(Style.shared.dark ? .dark : .light)
                .tint(Style.shared.accent)
                .task { SceneWatch.start(); await Shield.shared.start() }
                .task(id: Style.shared.world.id) {
                    Sounds.shared.isOn = Style.shared.sounds; Shots.shared.tidy()
                    Sounds.shared.volume = Float(Style.shared.volume)
                    await Sounds.shared.prepare(Style.shared.world)
                }
                .task {     // the Automatic sky moves with the day
                    while !Task.isCancelled { try? await Task.sleep(for: .seconds(60)); SceneWatch.start(); Style.shared.refresh() }
                }
                .onOpenURL { u in
                    if ["http", "https"].contains(u.scheme ?? "") { Browser.shared.arrive(u) }
                    else if u.scheme == "wisp", let s = URLComponents(url: u, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "url" })?.value, let link = Address.parse(s) { Browser.shared.arrive(link) }
                }
        }
        .onChange(of: phase) { _, p in
            switch p {
            case .active: SceneWatch.start(); Style.shared.refresh(); if Style.shared.mode == .day { Place.shared.ask() }
            case .background: Browser.shared.saveEverything(); Library.shared.flush(); Sounds.shared.sleep(); Browser.shared.unlocked = false; Backup.shared.leaving()
            default: break
            }
        }
    }
}

/// Watches the phone's own light and dark setting, which the app's look would otherwise hide.
/// It asks the screen, never the app's own window: a theme changes the window, and a theme must not decide what the phone is set to.
@MainActor
enum SceneWatch {
    private static var watching = false
    static func start() {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        read(scene)
        guard !watching else { return }
        watching = true
        scene.registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (s: UIWindowScene, _: UITraitCollection) in SceneWatch.read(s) }
    }
    private static func read(_ s: UIWindowScene) {
        Demo.say("LOOK screen \(s.screen.traitCollection.userInterfaceStyle.rawValue) scene \(s.traitCollection.userInterfaceStyle.rawValue) window \(s.keyWindow?.traitCollection.userInterfaceStyle.rawValue ?? 9) override \(s.keyWindow?.overrideUserInterfaceStyle.rawValue ?? 9) world \(Style.shared.own.id) dark \(Style.shared.dark)")
        let from: UITraitEnvironment = Demo.old ? s : s.screen
        Style.shared.phoneIsDark = from.traitCollection.userInterfaceStyle == .dark
    }
}
