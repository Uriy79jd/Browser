#if DEBUG
import UIKit

/// Lets the simulator tests open the app in a known state. Not part of the app you install.
@MainActor enum Demo {
    private static let begun = Date.now
    /// Notes when things happen, so slow moments can be traced.
    static func note(_ what: String) {
        guard ProcessInfo.processInfo.environment["TERN_TEST"] != nil else { return }
        let line = String(format: "%.2f ", Date.now.timeIntervalSince(begun)) + what + "\n"
        let path = "/tmp/tern-shots/app.txt"
        if let f = FileHandle(forWritingAtPath: path) { f.seekToEndOfFile(); f.write(Data(line.utf8)); try? f.close() } else { try? Data(line.utf8).write(to: URL(fileURLWithPath: path)) }
    }

    static func prepare() {
        let env = ProcessInfo.processInfo.environment
        guard env["TERN_TEST"] != nil else { return }
        let store = UserDefaults.standard
        if env["TERN_FRESH"] != nil {
            store.removePersistentDomain(forName: Bundle.main.bundleIdentifier!)
            try? FileManager.default.removeItem(at: URL.applicationSupportDirectory.appending(path: "Tern"))
        }
        note("--- launch")
        store.set(env["TERN_WELCOME"] == nil, forKey: "welcomed")
        if let bird = env["TERN_BIRD"] { store.set(bird, forKey: "bird") }
        if let mode = env["TERN_MODE"] { store.set(mode, forKey: "mode") }
        if let page = env["TERN_OPEN"].flatMap(URL.init(string:)) { Task { try? await Task.sleep(for: .seconds(1)); Browser.shared.go(to: page) } }
        if let engine = env["TERN_ENGINE"] { store.set(engine, forKey: "engine") }
    }
}
#endif
