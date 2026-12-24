#if DEBUG
import UIKit

/// Lets the simulator tests open the app in a known state. Not part of the app you install.
@MainActor enum Demo {
    static func prepare() {
        let env = ProcessInfo.processInfo.environment
        guard env["TERN_TEST"] != nil else { return }
        let store = UserDefaults.standard
        if env["TERN_FRESH"] != nil {
            store.removePersistentDomain(forName: Bundle.main.bundleIdentifier!)
            try? FileManager.default.removeItem(at: URL.applicationSupportDirectory.appending(path: "Tern"))
        }
        store.set(env["TERN_WELCOME"] == nil, forKey: "welcomed")
        if let bird = env["TERN_BIRD"] { store.set(bird, forKey: "bird") }
        if let mode = env["TERN_MODE"] { store.set(mode, forKey: "mode") }
        if let engine = env["TERN_ENGINE"] { store.set(engine, forKey: "engine") }
    }
}
#endif
