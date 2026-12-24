import SwiftUI
import UIKit

@main final class AppDelegate: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession, options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let c = UISceneConfiguration(name: nil, sessionRole: session.role)
        c.delegateClass = SceneDelegate.self
        return c
    }
    func applicationDidReceiveMemoryWarning(_ application: UIApplication) { Browser.shared.lowMemory() }
}

final class SceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?
    private var left: Date?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options: UIScene.ConnectionOptions) {
        guard let scene = scene as? UIWindowScene else { return }
        #if DEBUG
        Demo.prepare()
        #endif
        let browser = Browser.shared, window = UIWindow(windowScene: scene)
        window.rootViewController = Host(browser: browser)
        window.makeKeyAndVisible()
        self.window = window
        browser.wakeUp()
        if let url = options.urlContexts.first?.url { browser.handle(url) }
        if let item = options.shortcutItem { run(item) }
    }

    func scene(_ scene: UIScene, openURLContexts contexts: Set<UIOpenURLContext>) { if let url = contexts.first?.url { Browser.shared.handle(url) } }
    func windowScene(_ scene: UIWindowScene, performActionFor item: UIApplicationShortcutItem, completionHandler: @escaping (Bool) -> Void) { run(item); completionHandler(true) }
    func sceneDidEnterBackground(_ scene: UIScene) { left = .now; Browser.shared.wentAway() }
    func sceneWillEnterForeground(_ scene: UIScene) { if let left { Browser.shared.cameBack(after: Date.now.timeIntervalSince(left)) }; left = nil }

    private func run(_ item: UIApplicationShortcutItem) {
        let browser = Browser.shared, wantsPrivate = item.type.hasSuffix("private")
        if browser.isPrivate != wantsPrivate { browser.togglePrivate() }
        browser.startSearch()
    }
}

/// Hosts the SwiftUI tree and keeps the clock readable over whatever is behind it.
final class Host: UIHostingController<AnyView> {
    private let browser: Browser

    init(browser: Browser) {
        self.browser = browser
        super.init(rootView: AnyView(Root().environment(browser).environment(browser.prefs)))
        track()
    }
    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func viewDidAppear(_ animated: Bool) { super.viewDidAppear(animated); apply() }

    private var clock = UIStatusBarStyle.default
    override var preferredStatusBarStyle: UIStatusBarStyle { clock }

    private func track() {
        withObservationTracking { apply() } onChange: { [weak self] in Task { @MainActor in self?.track() } }
    }

    private func apply() {
        let style: UIUserInterfaceStyle = browser.isPrivate ? .dark : browser.prefs.mode.style
        if let w = view.window, w.overrideUserInterfaceStyle != style { w.overrideUserInterfaceStyle = style }
        let next: UIStatusBarStyle
        if browser.showsWing || browser.face == .tabs || browser.squeeze < 1 {
            next = browser.prefs.bird.darkTop || browser.needsUnlock ? .lightContent : .darkContent
        } else if let tab = browser.current, tab.brief == nil, tab.failure == nil, let c = tab.topColor {
            next = c.lightness < 0.55 ? .lightContent : .darkContent
        } else { next = .default }
        if next != clock {
            clock = next
            UIView.animate(withDuration: 0.25) { self.setNeedsStatusBarAppearanceUpdate() }
        }
    }
}
