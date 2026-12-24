import SwiftUI

/// A theme: one kind of glass, the light that suits it, a typeface to cast it in and a tune to play on it.
struct Pane: Identifiable, Equatable {
    enum Face: Equatable {
        case wide(UIFont.Weight), round(UIFont.Weight), serif(UIFont.Weight), narrow(UIFont.Weight), named(String)
        func font(_ size: CGFloat) -> UIFont {
            switch self {
            case .wide(let w): return .systemFont(ofSize: size, weight: w, width: .expanded)
            case .narrow(let w): return .systemFont(ofSize: size, weight: w, width: .condensed)
            case .round(let w): return Self.design(.rounded, size, w)
            case .serif(let w): return Self.design(.serif, size, w)
            case .named(let n): return UIFont(name: n, size: size) ?? .systemFont(ofSize: size, weight: .heavy)
            }
        }
        private static func design(_ d: UIFontDescriptor.SystemDesign, _ size: CGFloat, _ w: UIFont.Weight) -> UIFont {
            let f = UIFont.systemFont(ofSize: size, weight: w)
            return f.fontDescriptor.withDesign(d).map { UIFont(descriptor: $0, size: size) } ?? f
        }
    }
    struct Tune: Equatable { var root: Int, scale: [Int], notes: [Int] }

    let id: String
    let name: String
    let note: String
    let kind: Int32         // which glass the shaders draw
    var dark = false
    let wall: UInt32        // what the light falls on
    let tint: UInt32        // the glass
    let deep: UInt32        // the glass where it's thick
    let pools: [UInt32]     // warm, cool and one more
    let glow: UInt32
    let power: Float, spread: Float, shade: Float, vivid: Float
    let ink: UInt32         // for words
    let accent: UInt32
    let face: Face
    let tune: Tune

    static func == (a: Pane, b: Pane) -> Bool { a.id == b.id }

    var ground: Color { Color(hex: wall) }
    var words: Color { Color(hex: ink) }
    var quiet: Color { Color(hex: ink).opacity(dark ? 0.68 : 0.64) }
    var line: Color { Color(hex: ink).opacity(0.12) }
    var fill: Color { Color(hex: ink).opacity(dark ? 0.09 : 0.055) }
    var spot: Color { Color(hex: accent) }
    var onSpot: Color { accent.brightness > 0.62 ? Color(hex: 0x10121A) : .white }

    static func find(_ id: String) -> Pane { all.first { $0.id == id } ?? all[0] }

    private static let major = [0, 2, 4, 7, 9], minor = [0, 3, 5, 7, 10], dorian = [0, 2, 3, 7, 9], insen = [0, 1, 5, 7, 10], lydian = [0, 2, 4, 6, 9]

    static let all: [Pane] = [
        Pane(id: "prism", name: "Prism", note: "Clear crystal, every color", kind: 0,
             wall: 0xF3F4F7, tint: 0xBFD2F5, deep: 0x5E79B8, pools: [0xFFB08A, 0x8FB8FF, 0xC8A6FF], glow: 0xFFFFFF, power: 0.13, spread: 0.34, shade: 0.86, vivid: 0.80,
             ink: 0x171B28, accent: 0x3457D5, face: .wide(.black),
             tune: Tune(root: 67, scale: major, notes: [0, 4, 7, 5, 4, 9, 7, 5, 2, 4, 5, 7, 10, 9, 7, 4, 5, 2, 0, 2, 4, 7, 5, 4, 2, 0])),
        Pane(id: "seaglass", name: "Sea glass", note: "Worn smooth, like shallow water", kind: 1,
             wall: 0xE9F7F4, tint: 0xA6EBDD, deep: 0x2F9583, pools: [0xFFE3B0, 0x7CC7E8, 0xB7F0D8], glow: 0xFFFFFF, power: 0.105, spread: 0.26, shade: 0.91, vivid: 0.66,
             ink: 0x0D2B2A, accent: 0x0A776B, face: .round(.black),
             tune: Tune(root: 64, scale: lydian, notes: [0, 2, 5, 4, 2, 5, 7, 6, 5, 2, 4, 5, 9, 7, 5, 4, 5, 2, 0, 1, 2, 5, 4, 2, 0])),
        Pane(id: "cathedral", name: "Cathedral", note: "Colored panes held in lead", kind: 2,
             wall: 0xF6F1EA, tint: 0xD6335E, deep: 0x8E2F5A, pools: [0xF6AE3E, 0x2F74D0, 0x2FA88E], glow: 0xFFFFFF, power: 0.07, spread: 0.24, shade: 0.86, vivid: 0.72,
             ink: 0x2A1420, accent: 0xB51F4B, face: .serif(.black),
             tune: Tune(root: 57, scale: dorian, notes: [0, 5, 4, 3, 5, 7, 8, 7, 5, 3, 4, 5, 2, 0, 3, 5, 7, 10, 8, 7, 5, 3, 2, 0])),
        Pane(id: "honey", name: "Honey", note: "Old bottles, bubbles and all", kind: 3,
             wall: 0xFFF3E0, tint: 0xFFC46B, deep: 0xC97A1E, pools: [0xFFC861, 0xE8743B, 0xFFE3A8], glow: 0xFFFFFF, power: 0.055, spread: 0.26, shade: 0.90, vivid: 0.62,
             ink: 0x33200C, accent: 0xA84F08, face: .named("Superclarendon-Black"),
             tune: Tune(root: 60, scale: major, notes: [0, 2, 4, 5, 4, 2, 4, 7, 5, 4, 2, 0, 2, 5, 7, 9, 7, 5, 4, 5, 4, 2, 1, 0])),
        Pane(id: "opal", name: "Opal", note: "A skin of color, atoms thick", kind: 5,
             wall: 0xF7F2F8, tint: 0xF0C4E4, deep: 0x9A6BB5, pools: [0xFFC4A3, 0x9AD4F5, 0xC5B4FF], glow: 0xFFFFFF, power: 0.10, spread: 0.30, shade: 0.88, vivid: 0.62,
             ink: 0x2A1F38, accent: 0x8A3FC4, face: .round(.black),
             tune: Tune(root: 69, scale: insen, notes: [5, 4, 2, 4, 7, 5, 4, 2, 1, 2, 4, 5, 7, 9, 7, 5, 4, 2, 0, 1, 2, 4, 2, 0])),
        Pane(id: "cobalt", name: "Cobalt", note: "Deep blue, drawn in long folds", kind: 4, dark: true,
             wall: 0x0A1450, tint: 0x5B8CFF, deep: 0x5B8CFF, pools: [0x8F7BFF, 0x4FD8FF, 0xB4C8FF], glow: 0x5E9CFF, power: 0.11, spread: 0.24, shade: 0, vivid: 0.55,
             ink: 0xECF2FF, accent: 0xA7C8FF, face: .wide(.black),
             tune: Tune(root: 57, scale: minor, notes: [0, 2, 4, 7, 5, 4, 2, 5, 7, 9, 7, 5, 4, 2, 3, 5, 4, 2, 0, 2, 4, 2, 0])),
        Pane(id: "uranium", name: "Uranium", note: "Pressed in the 1930s, still glowing", kind: 6, dark: true,
             wall: 0x06180F, tint: 0x9BFF6A, deep: 0x9BFF6A, pools: [0xE8FF6B, 0x35E0A0, 0xC9FF9A], glow: 0x8CFF62, power: 0.13, spread: 0.24, shade: 0, vivid: 0.34,
             ink: 0xEEFFE8, accent: 0xA9FF7E, face: .named("Futura-CondensedExtraBold"),
             tune: Tune(root: 62, scale: dorian, notes: [0, 3, 4, 7, 6, 4, 3, 1, 0, 3, 5, 7, 8, 7, 5, 4, 3, 5, 3, 1, 0])),
        Pane(id: "obsidian", name: "Obsidian", note: "Volcanic black, one bright edge", kind: 7, dark: true,
             wall: 0x0C0C10, tint: 0xAEB6CE, deep: 0xAEB6CE, pools: [0xFFB27A, 0x86B8FF, 0xD8A8FF], glow: 0xE6EAF8, power: 0.10, spread: 0.34, shade: 0, vivid: 0.60,
             ink: 0xF2F3F8, accent: 0xD5DCF2, face: .narrow(.heavy),
             tune: Tune(root: 55, scale: minor, notes: [0, 4, 3, 2, 0, 5, 4, 7, 5, 4, 2, 4, 5, 9, 7, 5, 2, 3, 2, 0])),
    ]
}

extension Color {
    init(hex: UInt32) { self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
}
extension UInt32 {
    var brightness: Double { (0.30 * Double(self >> 16 & 255) + 0.59 * Double(self >> 8 & 255) + 0.11 * Double(self & 255)) / 255 }
    var saturation: Double { let c = [Double(self >> 16 & 255), Double(self >> 8 & 255), Double(self & 255)]; let m = c.max()!; return m == 0 ? 0 : (m - c.min()!) / m }
    func mixed(with o: UInt32, _ t: Double) -> UInt32 {
        func c(_ s: UInt32) -> UInt32 { UInt32(Double(self >> s & 255) * (1 - t) + Double(o >> s & 255) * t) << s }
        return c(16) | c(8) | c(0)
    }
    var simd: SIMD3<Float> { SIMD3(Float(self >> 16 & 255), Float(self >> 8 & 255), Float(self & 255)) / 255 }
}
extension UIColor {
    var hex: UInt32 {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        func c(_ v: CGFloat) -> UInt32 { UInt32(max(0, min(1, v)) * 255) }
        return c(r) << 16 | c(g) << 8 | c(b)
    }
}

enum Opening: String, CaseIterable, Identifiable {
    case fan, breath, reeded, cut, molten, none
    var id: String { rawValue }
    var mode: Int32 { switch self { case .fan, .none: 0; case .breath: 1; case .reeded: 2; case .cut: 3; case .molten: 4 } }
    var name: String { switch self { case .fan: "Rainbow"; case .breath: "Breath"; case .reeded: "Reeded"; case .cut: "Cut glass"; case .molten: "Molten"; case .none: "None" } }
}

/// Everything about how the app looks and behaves that a person can change.
@MainActor @Observable
final class Look {
    static let shared = Look()
    enum Mode: String { case one, match }

    var mode: Mode { didSet { save(mode.rawValue, "mode"); refresh() } }
    var light: String { didSet { save(light, "light"); refresh() } }
    var dark: String { didSet { save(dark, "dark"); refresh() } }
    var opening: Opening { didSet { save(opening.rawValue, "opening") } }
    var sounds: Bool { didSet { save(sounds, "sounds"); Sounds.shared.on = sounds } }
    var volume: Double { didSet { save(volume, "volume"); Sounds.shared.volume = Float(volume) } }
    var typing: Bool { didSet { save(typing, "typing") } }
    var haptics: Bool { didSet { save(haptics, "haptics") } }
    var visits: Bool { didSet { save(visits, "visits") } }                  // sites tint the light on the home page

    var engine: Engine { didSet { save(engine.rawValue, "engine") } }
    var customEngine: String { didSet { save(customEngine, "customEngine") } }
    var suggestions: Bool { didSet { save(suggestions, "suggestions") } }
    var keyboardFirst: Bool { didSet { save(keyboardFirst, "keyboardFirst") } }
    var summaries: Bool { didSet { save(summaries, "summaries") } }

    var blockAds: Bool { didSet { save(blockAds, "blockAds"); Browser.shared.applyRules() } }
    var blockTrackers: Bool { didSet { save(blockTrackers, "blockTrackers"); Browser.shared.applyRules() } }
    var hideCookies: Bool { didSet { save(hideCookies, "hideCookies"); Browser.shared.applyRules() } }
    var cleanLinks: Bool { didSet { save(cleanLinks, "cleanLinks") } }
    var secureFirst: Bool { didSet { save(secureFirst, "secureFirst") } }
    var signal: Bool { didSet { save(signal, "signal") } }                  // Global Privacy Control
    var keepHistory: Bool { didSet { save(keepHistory, "keepHistory") } }
    var lockPrivate: Bool { didSet { save(lockPrivate, "lockPrivate") } }
    var shredOnLeave: Bool { didSet { save(shredOnLeave, "shredOnLeave") } }
    var archiveDays: Int { didSet { save(archiveDays, "archiveDays") } }
    var darkPages: Bool { didSet { save(darkPages, "darkPages"); Browser.shared.rebuildScripts() } }

    var readerSize: Double { didSet { save(readerSize, "readerSize") } }
    var readerSerif: Bool { didSet { save(readerSerif, "readerSerif") } }
    var welcomed: Bool { didSet { save(welcomed, "welcomed") } }

    /// The phone's own light or dark setting, which the app's own look would otherwise hide.
    var phoneIsDark = false { didSet { if phoneIsDark != oldValue { refresh() } } }
    private(set) var pane: Pane

    @ObservationIgnored private let d = UserDefaults.standard
    private func save(_ v: Any, _ k: String) { d.set(v, forKey: k) }

    private init() {
        let d = UserDefaults.standard
        func flag(_ k: String, _ v: Bool) -> Bool { d.object(forKey: k) as? Bool ?? v }
        mode = Mode(rawValue: d.string(forKey: "mode") ?? "") ?? .one
        light = d.string(forKey: "light") ?? "prism"
        dark = d.string(forKey: "dark") ?? "obsidian"
        opening = Opening(rawValue: d.string(forKey: "opening") ?? "") ?? .fan
        sounds = flag("sounds", true); volume = d.object(forKey: "volume") as? Double ?? 0.8
        typing = flag("typing", true); haptics = flag("haptics", true); visits = flag("visits", true)
        engine = Engine(rawValue: d.string(forKey: "engine") ?? "") ?? .duckduckgo
        customEngine = d.string(forKey: "customEngine") ?? ""
        suggestions = flag("suggestions", true); keyboardFirst = flag("keyboardFirst", false); summaries = flag("summaries", true)
        blockAds = flag("blockAds", true); blockTrackers = flag("blockTrackers", true); hideCookies = flag("hideCookies", true)
        cleanLinks = flag("cleanLinks", true); secureFirst = flag("secureFirst", true); signal = flag("signal", true)
        keepHistory = flag("keepHistory", true); lockPrivate = flag("lockPrivate", true); shredOnLeave = flag("shredOnLeave", false)
        archiveDays = d.object(forKey: "archiveDays") as? Int ?? 0
        darkPages = flag("darkPages", false)
        readerSize = d.object(forKey: "readerSize") as? Double ?? 19; readerSerif = flag("readerSerif", true)
        welcomed = flag("welcomed", false)
        pane = Pane.find(d.string(forKey: "light") ?? "prism")
    }

    func refresh() {
        let next = Pane.find(mode == .match && phoneIsDark ? dark : light)
        guard next != pane else { return }
        withAnimation(.easeInOut(duration: 0.6)) { pane = next }
        Sounds.shared.tune(to: next)
        Browser.shared.recolor()
    }
}

extension Font {
    /// Headings, in the typeface of the glass.
    @MainActor static func title(_ size: CGFloat) -> Font { Font(UIFontMetrics(forTextStyle: size > 24 ? .largeTitle : .title3).scaledFont(for: Look.shared.pane.face.font(size)) as CTFont) }
    static func plain(_ size: CGFloat, _ w: Font.Weight = .regular) -> Font { .system(size: size, weight: w) }
}
