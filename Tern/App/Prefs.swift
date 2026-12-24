import SwiftUI
import Observation

/// Every choice the person can make, saved as it changes.
@MainActor @Observable final class Prefs {
    enum Mode: String, CaseIterable, Identifiable {
        case auto, day, night
        var id: String { rawValue }
        var name: String { switch self { case .auto: "Automatic"; case .day: "Day"; case .night: "Night" } }
        var style: UIUserInterfaceStyle { switch self { case .auto: .unspecified; case .day: .light; case .night: .dark } }
    }
    enum Tidy: Int, CaseIterable, Identifiable {
        case halfDay = 12, day = 24, week = 168, month = 720, never = 0
        var id: Int { rawValue }
        var name: String { switch self { case .halfDay: "After 12 hours"; case .day: "After a day"; case .week: "After a week"; case .month: "After a month"; case .never: "Never" } }
    }

    var bird: Bird { didSet { store.set(bird.id, forKey: "bird") } }
    var mode: Mode { didSet { store.set(mode.rawValue, forKey: "mode") } }
    var glass: GlassKind { didSet { store.set(glass.rawValue, forKey: "glass") } }
    var engine: SearchEngine { didSet { store.set(engine.rawValue, forKey: "engine") } }
    var tidy: Tidy { didSet { store.set(tidy.rawValue, forKey: "tidy") } }
    var startWithSearch: Bool { didSet { store.set(startWithSearch, forKey: "startWithSearch") } }
    var suggestions: Bool { didSet { store.set(suggestions, forKey: "suggestions") } }
    var preload: Bool { didSet { store.set(preload, forKey: "preload") } }
    var blockAds: Bool { didSet { store.set(blockAds, forKey: "blockAds") } }
    var blockCookies: Bool { didSet { store.set(blockCookies, forKey: "blockCookies") } }
    var lockPrivate: Bool { didSet { store.set(lockPrivate, forKey: "lockPrivate") } }
    var touch: Bool { didSet { store.set(touch, forKey: "touch"); Touch.on = touch } }
    var welcomed: Bool { didSet { store.set(welcomed, forKey: "welcomed") } }
    /// Sites where the person switched blocking off.
    var openSites: Set<String> { didSet { store.set(Array(openSites), forKey: "openSites") } }
    /// Text size and desktop view, remembered per site.
    var zoom: [String: Double] { didSet { store.set(zoom, forKey: "zoom") } }
    var desktop: Set<String> { didSet { store.set(Array(desktop), forKey: "desktop") } }

    @ObservationIgnored private let store: UserDefaults

    init(store: UserDefaults = .standard) {
        self.store = store
        func on(_ key: String, _ fallback: Bool) -> Bool { store.object(forKey: key) as? Bool ?? fallback }
        bird = .named(store.string(forKey: "bird") ?? "tern")
        mode = Mode(rawValue: store.string(forKey: "mode") ?? "") ?? .auto
        glass = GlassKind(rawValue: store.string(forKey: "glass") ?? "") ?? .soft
        engine = SearchEngine(rawValue: store.string(forKey: "engine") ?? "") ?? .google
        tidy = (store.object(forKey: "tidy") as? Int).flatMap(Tidy.init) ?? .week
        startWithSearch = on("startWithSearch", true)
        suggestions = on("suggestions", true)
        preload = on("preload", true)
        blockAds = on("blockAds", true)
        blockCookies = on("blockCookies", true)
        lockPrivate = on("lockPrivate", false)
        touch = on("touch", true)
        welcomed = on("welcomed", false)
        openSites = Set(store.stringArray(forKey: "openSites") ?? [])
        zoom = store.dictionary(forKey: "zoom") as? [String: Double] ?? [:]
        desktop = Set(store.stringArray(forKey: "desktop") ?? [])
        Touch.on = touch
    }
}
