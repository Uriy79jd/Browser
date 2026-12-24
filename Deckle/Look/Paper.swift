import SwiftUI

/// A theme: a sheet of paper, the inks that go with it, a typeface and a tune for the music box.
struct Paper: Identifiable, Equatable {
    struct Face: Equatable { var title: String, italic: String; var tight: CGFloat = 0 }
    struct Tune: Equatable { var root: Int, scale: [Int], notes: [Int] }

    let id: String
    let name: String
    let note: String
    let pattern: Int
    let seed: UInt32
    var dark = false
    var gold = false
    let inks: [UInt32]      // the bare paper, then five inks
    let ink: UInt32         // for words
    let accent: UInt32
    let face: Face
    let tune: Tune

    static func == (a: Paper, b: Paper) -> Bool { a.id == b.id }

    var sheet: Color { Color(hex: inks[0]) }
    var words: Color { Color(hex: ink) }
    var quiet: Color { Color(hex: ink).opacity(dark ? 0.66 : 0.62) }
    var line: Color { Color(hex: ink).opacity(0.14) }
    var spot: Color { Color(hex: accent) }
    var onSpot: Color { accent.brightness > 0.62 ? Color(hex: 0x16181D) : .white }

    static func find(_ id: String) -> Paper { all.first { $0.id == id } ?? all[0] }

    private static let major = [0, 2, 4, 7, 9], minor = [0, 3, 5, 7, 10], dorian = [0, 2, 3, 7, 9], insen = [0, 1, 5, 7, 10], lydian = [0, 2, 4, 6, 9]

    static let all: [Paper] = [
        Paper(id: "endpaper", name: "Endpaper", note: "Combed by a bookbinder, with gold", pattern: MARBLE_COMB, seed: 22, gold: true,
              inks: [0xF2EFE6, 0x16365C, 0xA3283A, 0xE0A53A, 0x2F7F78, 0xC79A4B], ink: 0x18233A, accent: 0xA3283A,
              face: Face(title: "Baskerville-SemiBold", italic: "Baskerville-SemiBoldItalic", tight: -0.4),
              tune: Tune(root: 62, scale: major, notes: [0, 4, 5, 7, 5, 4, 2, 4, 5, 9, 7, 5, 4, 2, 0, 2, 4, 5, 7, 9, 10, 9, 7, 5, 4, 5, 2, 0])),
        Paper(id: "washi", name: "Washi", note: "Ink rings on still water", pattern: MARBLE_RINGS, seed: 4,
              inks: [0xF6F5F1, 0x20242E, 0x5B6B86, 0xA9B4C4, 0xD9DEE5, 0xD84A3A], ink: 0x20242E, accent: 0xC93F30,
              face: Face(title: "Cochin-Bold", italic: "Cochin-BoldItalic"),
              tune: Tune(root: 64, scale: insen, notes: [5, 4, 2, 1, 2, 4, 5, 7, 6, 5, 4, 2, 1, 0, 1, 2, 5, 4, 2, 1, 0, 2, 4, 5])),
        Paper(id: "riso", name: "Riso", note: "Bright inks, one drum at a time", pattern: MARBLE_STONE, seed: 9,
              inks: [0xFBF8EF, 0xFF4F7B, 0x00838F, 0xFFC928, 0x3D5AFE, 0xFF8A5C], ink: 0x1B1E3C, accent: 0xE8315F,
              face: Face(title: "Futura-CondensedExtraBold", italic: "Futura-MediumItalic", tight: -0.2),
              tune: Tune(root: 67, scale: major, notes: [0, 2, 4, 2, 5, 4, 2, 0, 2, 4, 6, 5, 4, 7, 6, 4, 5, 4, 2, 4, 2, 0, 1, 0])),
        Paper(id: "kraft", name: "Kraft", note: "Brown wrapping, white gouache", pattern: MARBLE_FEATHER, seed: 3,
              inks: [0xC9A67A, 0x2B2320, 0xF5EFE2, 0xA63A28, 0x8C6A45, 0xE9D7B5], ink: 0x261D18, accent: 0x9A3020,
              face: Face(title: "AmericanTypewriter-Semibold", italic: "AmericanTypewriter", tight: -0.6),
              tune: Tune(root: 60, scale: dorian, notes: [0, 2, 3, 5, 3, 2, 0, 3, 5, 7, 6, 5, 3, 5, 3, 2, 0, 2, 3, 2, 1, 0])),
        Paper(id: "herbarium", name: "Herbarium", note: "Leaves and petals, pressed flat", pattern: MARBLE_CURL, seed: 12,
              inks: [0xEEF1E4, 0x2F5941, 0x8FB08A, 0xE59AA6, 0xC8D8B4, 0xB8506A], ink: 0x1F3A2B, accent: 0xA83F5B,
              face: Face(title: "Palatino-Bold", italic: "Palatino-BoldItalic", tight: -0.3),
              tune: Tune(root: 65, scale: lydian, notes: [0, 4, 3, 2, 4, 5, 7, 5, 4, 3, 4, 2, 0, 2, 5, 7, 8, 7, 5, 4, 3, 2, 0])),
        Paper(id: "sugar", name: "Sugar", note: "Pastels combed into curls", pattern: MARBLE_PEACOCK, seed: 5,
              inks: [0xFFF6F4, 0xFFB3C7, 0xA7D8F0, 0xFFE08A, 0xC9B6F2, 0x8FDCC0], ink: 0x4A2E4F, accent: 0xC6497A,
              face: Face(title: "Superclarendon-Bold", italic: "Superclarendon-BoldItalic", tight: -0.8),
              tune: Tune(root: 69, scale: major, notes: [4, 5, 7, 5, 4, 2, 4, 0, 2, 4, 5, 4, 2, 0, 2, 4, 7, 9, 7, 5, 4, 2, 0])),
        Paper(id: "cyanotype", name: "Cyanotype", note: "Prussian blue, printed by sunlight", pattern: MARBLE_FEATHER, seed: 21, dark: true,
              inks: [0x0E2F63, 0xEAF3FB, 0x1B4F96, 0x7FB0DE, 0x0A2148, 0xB9D7F1], ink: 0xEAF3FB, accent: 0xA9D0F5,
              face: Face(title: "DINAlternate-Bold", italic: "DINAlternate-Bold", tight: 0),
              tune: Tune(root: 57, scale: minor, notes: [0, 2, 4, 5, 7, 5, 4, 2, 3, 5, 7, 8, 7, 5, 3, 2, 0, 2, 4, 2, 0])),
        Paper(id: "carbon", name: "Carbon", note: "Black paper and gold leaf", pattern: MARBLE_COMB, seed: 31, dark: true, gold: true,
              inks: [0x121316, 0x2A2D34, 0x08090B, 0x5B606B, 0x1C1E23, 0xD9B26A], ink: 0xF1EDE3, accent: 0xE2BD78,
              face: Face(title: "Didot-Bold", italic: "Didot-Italic", tight: -0.2),
              tune: Tune(root: 55, scale: minor, notes: [0, 4, 5, 7, 9, 7, 5, 4, 2, 4, 5, 2, 0, 2, 3, 5, 7, 5, 3, 2, 0])),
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
    case marble, bleed, brush, fold, press, none
    var id: String { rawValue }
    var mode: Int32 { switch self { case .marble, .none: 0; case .bleed: 1; case .brush: 2; case .fold: 3; case .press: 4 } }
    var name: String { switch self { case .marble: "Marbling"; case .bleed: "Ink bleed"; case .brush: "Brush"; case .fold: "Folded"; case .press: "Printed"; case .none: "None" } }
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
    var visits: Bool { didSet { save(visits, "visits") } }                  // sites colour the home page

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
    private(set) var paper: Paper

    @ObservationIgnored private let d = UserDefaults.standard
    private func save(_ v: Any, _ k: String) { d.set(v, forKey: k) }

    private init() {
        let d = UserDefaults.standard
        func flag(_ k: String, _ v: Bool) -> Bool { d.object(forKey: k) as? Bool ?? v }
        mode = Mode(rawValue: d.string(forKey: "mode") ?? "") ?? .one
        light = d.string(forKey: "light") ?? "endpaper"
        dark = d.string(forKey: "dark") ?? "carbon"
        opening = Opening(rawValue: d.string(forKey: "opening") ?? "") ?? .marble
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
        paper = Paper.find(d.string(forKey: "light") ?? "endpaper")
    }

    func refresh() {
        let next = Paper.find(mode == .match && phoneIsDark ? dark : light)
        guard next != paper else { return }
        withAnimation(.easeInOut(duration: 0.6)) { paper = next }
        Sounds.shared.tune(to: next)
        Browser.shared.recolor()
    }
}

extension Font {
    @MainActor static func title(_ size: CGFloat) -> Font { .custom(Look.shared.paper.face.title, size: size, relativeTo: size > 24 ? .largeTitle : .title3) }
    @MainActor static func slant(_ size: CGFloat) -> Font { .custom(Look.shared.paper.face.italic, size: size, relativeTo: .title3) }
    static func body(_ size: CGFloat, _ w: Font.Weight = .regular) -> Font { .system(size: size, weight: w, design: .serif) }
    static func plain(_ size: CGFloat, _ w: Font.Weight = .regular) -> Font { .system(size: size, weight: w) }
}
