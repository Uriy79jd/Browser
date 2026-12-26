import SwiftUI
import simd

extension Color {
    init(_ hex: UInt32) { self.init(red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255) }
}
func rgb(_ hex: UInt32) -> SIMD4<Float> { SIMD4(Float(hex >> 16 & 255) / 255, Float(hex >> 8 & 255) / 255, Float(hex & 255) / 255, 1) }

/// A place in the sky. Each one has its own light, weather, colours and musical key.
struct World: Identifiable, Equatable {
    var id: String, name: String, line: String
    var dark: Bool
    var ink: UInt32, accent: UInt32, onAccent: UInt32
    var otherAccent: UInt32 { photo ? other : ["dawn": 0xFFB892, "day": 0x8EC5FF, "dusk": 0x9A3F6E, "night": 0x0B7461, "pearl": 0xC0BEFF, "rain": 0x2A6A5C, "ember": 0xB4501F, "grove": 0x2F6B4F, "reef": 0x0E6A80, "dunes": 0xFFB98A, "city": 0xA34F16, "paper": 0xFFB59E, "blush": 0xC0B8FF, "ink": 0x4B4691, "cotton": 0xDDB8FF, "storm": 0x33506E, "peaks": 0x34508F, "orbit": 0x3B4FA8, "meadow": 0x7A4A22, "snowfall": 0x2D5691, "blossom": 0xFFB3C9, "glass": 0x8A3B5E, "mint": 0x9BE8CF, "plum": 0x8E3468, "private": 0x4A4A4C, "lanterns": 0x8A4A1E, "tide": 0x8FE0E4, "lava": 0x9A2F4E, "arcade": 0x9A2A8A, "marble": 0xF0CE8E, "contour": 0x9FDDB8, "maple": 0x9C3E16, "koi": 0x14606A, "facets": 0x5A3FA8, "crest": 0x8A5A14, "foil": 0xE2C2FF, "balloons": 0xFFB7B0, "agate": 0x0F6A78, "lavender": 0x7A3F9A, "bamboo": 0xBFEFA4][id] ?? accent }
    var sky: [UInt32]            // top, mid, low, sun, lit, shade, magic
    var weather: [Float]         // light height, disc radius, stars, aurora, cover, rain, glow, disc height
    var root: Int, scale: [Int]
    var scene: Float = 0         // 0 is a sky; the rest are places drawn by SceneCore.h
    var photo = false            // one of your own pictures
    var other: UInt32 = 0        // its accent when the page is the other way round, light or dark

    /// The shelves in the theme store.
    enum Kind: String, CaseIterable, Hashable { case sky = "Skies", nature = "Nature", night = "After dark", made = "Patterns", plain = "Simple" }
    var kind: Kind { switch Int(scene) { case 0, 24: .sky; case 2, 3, 4, 7, 9, 10, 11, 14, 19, 20, 26, 27: .nature; case 5, 8, 13, 16: .night; case 1, 15: .plain; default: .made } }
    var fresh: Bool { scene >= 13 }
    /// Its colours by name, so "blue" finds the blue ones.
    var hues: [String] {
        var out: Set<String> = []
        for (i, c) in sky.enumerated() where i != 3 && i != 5 {
            var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0; UIColor(Color(c)).getHue(&h, saturation: &s, brightness: &b, alpha: nil)
            if b < 0.16 { out.insert("black"); continue }; if s < 0.10 { out.insert(b > 0.85 ? "white" : "grey gray"); continue }
            out.insert(h < 0.035 || h > 0.95 ? "red" : h < 0.10 ? "orange" : h < 0.17 ? "yellow gold" : h < 0.45 ? "green" : h < 0.53 ? "teal" : h < 0.68 ? "blue" : h < 0.80 ? "purple" : "pink")
        }
        return Array(out)
    }

    static func == (a: World, b: World) -> Bool { a.id == b.id && a.dark == b.dark }

    var colors: WorldColors {
        WorldColors(top: rgb(sky[0]), mid: rgb(sky[1]), low: rgb(sky[2]), sun: rgb(sky[3]), lit: rgb(sky[4]), shade: rgb(sky[5]), magic: rgb(sky[6]),
                    sunHeight: weather[0], sunSize: weather[1], stars: weather[2], aurora: weather[3],
                    cover: weather[4], rain: weather[5], glow: weather[6], discHeight: weather[7], scene: scene, sceneA: 0, sceneB: 0, sceneC: 0)
    }

    static let all: [World] = [
        World(id: "dawn", name: "Dawn", line: "Golden clouds, first light", dark: false, ink: 0x3A2440, accent: 0xB4502F, onAccent: 0xFFFFFF,
              sky: [0x7E9BD0, 0xF4BE9E, 0xFFE0A6, 0xFFF0C4, 0xFFE7C6, 0xBC8297, 0xFFD98A], weather: [0.045, 0, 0, 0, 1.0, 0, 1.0, 0.47], root: 50, scale: [0, 2, 4, 7, 9]),
        World(id: "day", name: "Noon", line: "High, clear and blue", dark: false, ink: 0x0E2C4C, accent: 0x1661B8, onAccent: 0xFFFFFF,
              sky: [0x3C8BDA, 0x86C5F2, 0xE4F5FB, 0xFFFFFF, 0xFFFFFF, 0x88AEDB, 0xBDEBFF], weather: [0.33, 0, 0, 0, 1.1, 0, 0.7, 0.47], root: 55, scale: [0, 2, 4, 7, 9]),
        World(id: "dusk", name: "Dusk", line: "The sun going down pink", dark: true, ink: 0xFFF0EA, accent: 0xFFBE8C, onAccent: 0x3A1D4A,
              sky: [0x2C2A63, 0xA4568F, 0xFFA27C, 0xFFD3A0, 0xFFBFA6, 0x553A7C, 0xFF9EC4], weather: [0.08, 0, 0.35, 0, 1.0, 0, 1.0, 0.47], root: 48, scale: [0, 2, 4, 7, 9]),
        World(id: "night", name: "Aurora", line: "Stars, and green light moving", dark: true, ink: 0xEAF3FF, accent: 0x7FF2CF, onAccent: 0x07203A,
              sky: [0x060A20, 0x142452, 0x3A5C99, 0xDCE9FF, 0x86A8E0, 0x111A3C, 0x4FF0C0], weather: [0.36, 0, 1.0, 0.85, 0.95, 0, 0.5, 0.47], root: 52, scale: [0, 3, 5, 7, 10]),
        World(id: "pearl", name: "Pearl", line: "White, quiet, almost nothing", dark: false, ink: 0x2B3048, accent: 0x5A57B8, onAccent: 0xFFFFFF,
              sky: [0xD6E0F1, 0xF1EDF5, 0xFFF7EE, 0xFFFFFF, 0xFFFFFF, 0xC2CAE2, 0xE4D4F4], weather: [0.24, 0, 0, 0, 0.9, 0, 0.8, 0.47], root: 53, scale: [0, 2, 4, 7, 9]),
        World(id: "rain", name: "Rain", line: "Soft green, steady rain", dark: true, ink: 0xF1FBF5, accent: 0xDDF7E6, onAccent: 0x17363E,
              sky: [0x2B4650, 0x5D8486, 0xBCD3C8, 0xEFFAF0, 0xCFE2D8, 0x375760, 0xE6FFF6], weather: [0.3, 0, 0, 0, 1.15, 1, 0.6, 0.47], root: 45, scale: [0, 3, 5, 7, 10]),
        World(id: "ember", name: "Ember", line: "Dark sky, clouds on fire", dark: true, ink: 0xFFEFE2, accent: 0xFFB070, onAccent: 0x2A1522,
              sky: [0x140C17, 0x46202B, 0xDC6231, 0xFFC07A, 0xF59A62, 0x2A1522, 0xFF8A4A], weather: [0.05, 0, 0.25, 0, 1.15, 0, 1.0, 0.47], root: 47, scale: [0, 3, 5, 7, 10]),
        World(id: "grove", name: "Grove", line: "A misty wood, light coming through", dark: true, ink: 0xF5FBEC, accent: 0xEAF3A8, onAccent: 0x16302A,
              sky: [0x1E3B34, 0x5F8D74, 0xCFE0B4, 0xFFF3C2, 0xA8C79A, 0x10241F, 0xF3F6A8], weather: [0.3, 0, 0, 0, 1, 0, 0.8, 0.47], root: 48, scale: [0, 3, 5, 7, 10], scene: 2),
        World(id: "reef", name: "Reef", line: "Under the sea, looking up", dark: true, ink: 0xEFFDFF, accent: 0x9BF0E1, onAccent: 0x062B3D,
              sky: [0x2F93AE, 0x17768F, 0x082C4A, 0xD6FBF4, 0x5CC4C9, 0x051A2E, 0x7BE3B4], weather: [0.5, 0, 0, 0, 1, 0, 0.7, 0.47], root: 50, scale: [0, 2, 4, 7, 9], scene: 3),
        World(id: "dunes", name: "Dunes", line: "Warm sand, long shadows", dark: false, ink: 0x3A1D28, accent: 0x9A3B2E, onAccent: 0xFFFFFF,
              sky: [0xB5A2BE, 0xEFB398, 0xFAD9AB, 0xFFF1D2, 0xF4BA82, 0xB9695E, 0xFFC98A], weather: [0.1, 0, 0, 0, 1, 0, 0.9, 0.47], root: 47, scale: [0, 2, 4, 7, 9], scene: 4),
        World(id: "city", name: "City", line: "Night lights through a wet window", dark: true, ink: 0xF7F3FF, accent: 0xFFC58A, onAccent: 0x231A33,
              sky: [0x0B1024, 0x3E3F6E, 0x1C1A38, 0xFFC27A, 0x7FB4FF, 0x070A18, 0xFF6F8E], weather: [0.1, 0, 0, 0, 1, 0, 0.6, 0.47], root: 45, scale: [0, 3, 5, 7, 10], scene: 5),
        World(id: "paper", name: "Paper", line: "Cut and layered by hand", dark: false, ink: 0x33283A, accent: 0xB0452F, onAccent: 0xFFFFFF,
              sky: [0xF4E3D0, 0xF2AE98, 0xFFE9C9, 0xFFF9EC, 0xFBD3A6, 0xA6CCC0, 0x9CC9BC], weather: [0.3, 0, 0, 0, 1, 0, 0.6, 0.47], root: 53, scale: [0, 2, 4, 7, 9], scene: 6),
        World(id: "blush", name: "Blush", line: "Soft color, a little grain", dark: false, ink: 0x2A2740, accent: 0x5B4FB8, onAccent: 0xFFFFFF,
              sky: [0xBFD6F2, 0xE9DCF0, 0xF7D9DF, 0xFFFFFF, 0xA9C6F0, 0xC9B4D8, 0xF9C9CF], weather: [0.3, 0, 0, 0, 1, 0, 0.6, 0.47], root: 55, scale: [0, 2, 4, 7, 9], scene: 1),
        World(id: "ink", name: "Ink", line: "Nearly black, easy on the eyes", dark: true, ink: 0xF1F0F6, accent: 0xC4BFFF, onAccent: 0x17181F,
              sky: [0x17181F, 0x232034, 0x0D0E13, 0x565C80, 0x1F2B3E, 0x0A0B10, 0x2E2138], weather: [0.3, 0, 0, 0, 1, 0, 0.4, 0.47], root: 45, scale: [0, 3, 5, 7, 10], scene: 1),
        World(id: "cotton", name: "Cotton", line: "Candy clouds, soft as sugar", dark: false, ink: 0x35275A, accent: 0x7A3F9E, onAccent: 0xFFFFFF,
              sky: [0x8FA9E6, 0xE9B6E0, 0xFFE3E6, 0xFFF6EE, 0xFFE6F2, 0xA58FD2, 0xBFF0E6], weather: [0.10, 0, 0, 0, 1.05, 0, 0.9, 0.47], root: 52, scale: [0, 2, 4, 7, 9]),
        World(id: "storm", name: "Storm", line: "Heavy cloud, light rain", dark: true, ink: 0xF1F5F8, accent: 0xC9DDF5, onAccent: 0x1B2230,
              sky: [0x1B2230, 0x3E4C5E, 0x8C98A0, 0xE9EEF2, 0xA9B4BE, 0x1C2430, 0xBFD6F5], weather: [0.28, 0, 0, 0, 1.3, 0.55, 0.5, 0.47], root: 43, scale: [0, 3, 5, 7, 10]),
        World(id: "peaks", name: "Peaks", line: "Snowy mountains on still water", dark: true, ink: 0xF4F7FF, accent: 0xFFD9C4, onAccent: 0x1C2B55,
              sky: [0x1C2B55, 0x5C79B4, 0xF2C2B6, 0xFFF3DF, 0xF3F6FF, 0x16233F, 0xFFD0B8], weather: [0.2, 0, 0.8, 0, 1, 0, 0.8, 0.47], root: 50, scale: [0, 2, 4, 7, 9], scene: 7),
        World(id: "orbit", name: "Orbit", line: "High above a blue planet", dark: true, ink: 0xF1F3FF, accent: 0x9CD4FF, onAccent: 0x070A20,
              sky: [0x05060F, 0x2A2F7A, 0x6FC2FF, 0xFFF1D8, 0xDCE9FF, 0x060A1E, 0x9A5BD0], weather: [0.3, 0, 1, 0, 1, 0, 0.5, 0.47], root: 45, scale: [0, 3, 5, 7, 10], scene: 8),
        World(id: "meadow", name: "Meadow", line: "Long grass and fireflies", dark: true, ink: 0xFFF4E6, accent: 0xFFD79A, onAccent: 0x2A2440,
              sky: [0x232A5C, 0x8A5C8E, 0xF6B07E, 0xFFE9BE, 0xF2A08C, 0x122A2C, 0xF4F59A], weather: [0.2, 0, 0, 0, 1, 0, 0.8, 0.47], root: 48, scale: [0, 2, 4, 7, 9], scene: 9),
        World(id: "snowfall", name: "Snowfall", line: "Quiet pines, slow snow", dark: true, ink: 0xF3F7FF, accent: 0xBFD8FF, onAccent: 0x14253C,
              sky: [0x16264A, 0x4A6A9C, 0xB9CBE4, 0xFFF2DC, 0xF0F5FF, 0x14253C, 0xDDE8FF], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 53, scale: [0, 3, 5, 7, 10], scene: 10),
        World(id: "blossom", name: "Blossom", line: "Petals coming off the branch", dark: false, ink: 0x4A2433, accent: 0xB23A63, onAccent: 0xFFFFFF,
              sky: [0xBFD9EE, 0xF5B9C8, 0xFBEAEA, 0xFFE9A8, 0xFFF3F6, 0x5A3A44, 0xF08AA8], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 55, scale: [0, 2, 4, 7, 9], scene: 11),
        World(id: "glass", name: "Stained Glass", line: "Sun through colored glass", dark: true, ink: 0xFFFBF2, accent: 0xFFD98A, onAccent: 0x2A1A10,
              sky: [0x2B4FA8, 0x1F8F8C, 0xC23B5A, 0xFFD36B, 0xFFF0C9, 0x14121C, 0x7A3FA0], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 47, scale: [0, 2, 4, 7, 9], scene: 12),
        World(id: "mint", name: "Mint", line: "Cool, pale and fresh", dark: false, ink: 0x16382F, accent: 0x1F7A62, onAccent: 0xFFFFFF,
              sky: [0xB9E8D8, 0xDDF3E4, 0xF6F8E4, 0xFFFFFF, 0xA6DCD2, 0xBFE3C8, 0xE8F2C4], weather: [0.3, 0, 0, 0, 1, 0, 0.6, 0.47], root: 55, scale: [0, 2, 4, 7, 9], scene: 1),
        World(id: "plum", name: "Plum", line: "Deep, warm and dark", dark: true, ink: 0xFBEFF6, accent: 0xF7B1CC, onAccent: 0x34162B,
              sky: [0x2A1836, 0x5B2A52, 0x1C1024, 0xF0A0B8, 0x7A2F5C, 0x140A1A, 0x3B2A6E], weather: [0.3, 0, 0, 0, 1, 0, 0.5, 0.47], root: 45, scale: [0, 3, 5, 7, 10], scene: 1),
        World(id: "lanterns", name: "Lanterns", line: "Paper lights over a lake", dark: true, ink: 0xFFF1DF, accent: 0xFFC987, onAccent: 0x2A1838,
              sky: [0x0B1030, 0x2B2456, 0x7A3E66, 0xFFC46A, 0xFFF0C8, 0x090B20, 0xFF7A3C], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 48, scale: [0, 3, 5, 7, 10], scene: 13),
        World(id: "tide", name: "Tide", line: "The sea coming up the sand", dark: false, ink: 0x0A3440, accent: 0x0B6273, onAccent: 0xFFFFFF,
              sky: [0x4FAFC0, 0x8FD8D6, 0xF1DDBB, 0xFFF3DC, 0xFFFFFF, 0xB08E68, 0xBFF0EA], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 55, scale: [0, 2, 4, 7, 9], scene: 14),
        World(id: "lava", name: "Lava", line: "Slow, warm and a bit retro", dark: true, ink: 0xFFEFF3, accent: 0xFFC36E, onAccent: 0x3A0F2E,
              sky: [0x2A0F3C, 0xFF7A4A, 0x4A1240, 0xFFD37A, 0xFFC0A0, 0x1A0826, 0xF0386B], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 45, scale: [0, 3, 5, 7, 10], scene: 15),
        World(id: "arcade", name: "Arcade", line: "Neon lines to the horizon", dark: true, ink: 0xF6ECFF, accent: 0xFF8AD8, onAccent: 0x2A0A3E,
              sky: [0x0C0626, 0x3A1168, 0xC2358E, 0xFFB86E, 0xD8F6FF, 0x0B0420, 0xFF3FA8], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 50, scale: [0, 3, 5, 7, 10], scene: 16),
        World(id: "marble", name: "Marble", line: "Cool stone, a little gold", dark: false, ink: 0x2C2B33, accent: 0x7E5A1E, onAccent: 0xFFFFFF,
              sky: [0xC9CDD8, 0xDDDEE5, 0xEDEBEA, 0xF3D38C, 0xFAF9F8, 0x8A8E9C, 0xB98A3A], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 53, scale: [0, 2, 4, 7, 9], scene: 17),
        World(id: "contour", name: "Contour", line: "A map of nowhere in particular", dark: false, ink: 0x243026, accent: 0x2F6A4C, onAccent: 0xFFFFFF,
              sky: [0xF3EBD6, 0xCBDDB8, 0x9CC7B4, 0x8A6A44, 0x6F8F78, 0x5E7C68, 0xDCE8C4], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 52, scale: [0, 2, 4, 7, 9], scene: 18),
        World(id: "maple", name: "Fall", line: "Leaves coming down in the sun", dark: true, ink: 0xFFF5E6, accent: 0xFFD58A, onAccent: 0x3E1A10,
              sky: [0x5E2A1E, 0xA65026, 0x6B2D1C, 0xFFC25A, 0xF08A34, 0x3A160E, 0xD8482A], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 47, scale: [0, 3, 5, 7, 10], scene: 19),
        World(id: "koi", name: "Koi", line: "Fish in a still pond", dark: true, ink: 0xEFFBF6, accent: 0xFFB694, onAccent: 0x0E2F33,
              sky: [0x0F3F48, 0x1D5E62, 0x2E7A5C, 0xFFB04A, 0xFFF7EC, 0x0A2328, 0xF2562E], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 50, scale: [0, 3, 5, 7, 10], scene: 20),
        World(id: "facets", name: "Facets", line: "Folded color, catching light", dark: true, ink: 0xF7F3FF, accent: 0xFFD0DE, onAccent: 0x2A1E5C,
              sky: [0x2E2A78, 0x5B49B8, 0xF08A8E, 0xFFE2B8, 0xE9DFFF, 0x1C1850, 0xB057B4], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 57, scale: [0, 3, 5, 7, 10], scene: 21),
        World(id: "crest", name: "Crest", line: "Wave after wave, the old way", dark: true, ink: 0xF2F7FF, accent: 0xF7D79A, onAccent: 0x12264A,
              sky: [0x16305E, 0x2F5E9A, 0x0E2246, 0xF2C46E, 0xE6F0FA, 0x0A1834, 0x7FB2DC], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 45, scale: [0, 3, 5, 7, 10], scene: 22),
        World(id: "foil", name: "Foil", line: "Shifts color as it moves", dark: false, ink: 0x33284E, accent: 0x6A3FA0, onAccent: 0xFFFFFF,
              sky: [0xBFE3F7, 0xD9C8F7, 0xF9CDE4, 0xFFFFFF, 0xFDEBC8, 0x9A8FC8, 0xC4F2DE], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 60, scale: [0, 2, 4, 7, 9], scene: 23),
        World(id: "balloons", name: "Balloons", line: "Up early, over the hills", dark: false, ink: 0x34264A, accent: 0x9C3D4E, onAccent: 0xFFFFFF,
              sky: [0x8FB4E0, 0xF6CDBB, 0xFFE3B8, 0xFFD07A, 0xFFF6EA, 0xA79AC8, 0xE85A50], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 53, scale: [0, 2, 4, 7, 9], scene: 24),
        World(id: "agate", name: "Agate", line: "A slice of stone, band by band", dark: true, ink: 0xF0FBFF, accent: 0x9FE6EA, onAccent: 0x0B2C3C,
              sky: [0x0E3E54, 0x1F6F84, 0x14304C, 0xF0C987, 0xE6F7F6, 0x081C2C, 0x4BA6A8], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 43, scale: [0, 3, 5, 7, 10], scene: 25),
        World(id: "lavender", name: "Lavender", line: "Rows and rows, last light", dark: true, ink: 0xFFF3FA, accent: 0xFFD3A8, onAccent: 0x33204E,
              sky: [0x5A5AA6, 0xB88AC0, 0xFFC9A8, 0xFFE0A0, 0xF6DDF2, 0x2E1F4C, 0x8A5CC8], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 50, scale: [0, 3, 5, 7, 10], scene: 26),
        World(id: "bamboo", name: "Bamboo", line: "Green light and quiet", dark: false, ink: 0x17301F, accent: 0x2C6A35, onAccent: 0xFFFFFF,
              sky: [0x9CC98E, 0xBFDDA6, 0xEDF5D2, 0xFFF6CE, 0xB9DC8E, 0x3E6B3A, 0x6FA858], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 52, scale: [0, 2, 4, 7, 9], scene: 27),
    ]
    /// What everything turns to in a private tab, whichever theme you use. Plain grey, so it can't be taken for any of them.
    static let hush = World(id: "private", name: "Private", line: "Nothing is remembered", dark: true, ink: 0xF5F5F6, accent: 0xE6E6E8, onAccent: 0x1D1D1E,
                            sky: [0x3E3E3F, 0x505051, 0x2C2C2D, 0x9E9E9F, 0x606061, 0x252526, 0x707071], weather: [0.3, 0, 0, 0, 1, 0, 0.4, 0.47], root: 45, scale: [0, 3, 5, 7, 10], scene: 1)

    static func named(_ id: String) -> World { all.first { $0.id == id } ?? Photos.shared.world(id) ?? all[0] }
}

extension WorldColors {
    /// Blends every value, so one sky can turn into another.
    static func mix(_ a: WorldColors, _ b: WorldColors, _ t: Float) -> WorldColors {
        var out = a
        withUnsafeMutableBytes(of: &out) { o in
            withUnsafeBytes(of: b) { b in
                let o = o.bindMemory(to: Float.self), b = b.bindMemory(to: Float.self)
                for i in 0..<o.count { o[i] += (b[i] - o[i]) * t }
            }
        }
        return out
    }
}

/// How the sky is chosen.
enum SkyMode: String, CaseIterable, Identifiable {
    case one, appearance, day
    var id: String { rawValue }
    var name: String { switch self { case .one: "One theme"; case .appearance: "Light & dark"; case .day: "Automatic" } }
    var line: String {
        switch self {
        case .one: "The theme you pick, all the time."
        case .appearance: "One theme for light mode and another for dark mode."
        case .day: "A sky that follows the real sunrise and sunset where you are."
        }
    }
}

enum Lettering: String, CaseIterable, Identifiable {
    case serif, clean, round
    var id: String { rawValue }
    var name: String { switch self { case .serif: "Storybook"; case .clean: "Clean"; case .round: "Round" } }
    var design: Font.Design { switch self { case .serif: .serif; case .clean: .default; case .round: .rounded } }
}

enum VeilStyle: Int, CaseIterable, Identifiable {
    case clouds, ripples, stars, silk, bloom, comb, ink, aurora, sunrise, petals, bubbles
    var id: Int { rawValue }
    var name: String { ["Clouds", "Ripples", "Stars", "Silk", "Bloom", "Honeycomb", "Ink", "Aurora", "Sunrise", "Petals", "Bubbles"][rawValue] }
}

/// A little something on top of the lines.
enum Extra: Int, CaseIterable, Identifiable {
    case none, glasses, cheeks, freckles, brows
    var id: Int { rawValue }
    var name: String { ["Just lines", "Glasses", "Rosy cheeks", "Freckles", "Eyebrows"][rawValue] }
}

/// Everything you can change about Wisp.
@MainActor @Observable
final class Style {
    static let shared = Style()
    @ObservationIgnored private let d = UserDefaults.standard

    var mode: SkyMode { didSet { d.set(mode.rawValue, forKey: "mode"); refresh() } }
    var worldID: String { didSet { d.set(worldID, forKey: "world"); refresh() } }     // the one sky
    var lightID: String { didSet { d.set(lightID, forKey: "light"); refresh() } }     // when the phone is light
    var darkID: String { didSet { d.set(darkID, forKey: "dark"); refresh() } }        // when it is dark
    private(set) var world: World
    private(set) var own: World          // the theme you chose, even while a private tab has turned everything grey
    /// A private tab is showing.
    var hushed = false { didSet { if hushed != oldValue { refresh() } } }
    var glow: Int { didSet { d.set(glow, forKey: "glow") } }                          // 0 is the world's own
    var lettering: Lettering { didSet { d.set(lettering.rawValue, forKey: "lettering") } }
    var veil: VeilStyle { didSet { d.set(veil.rawValue, forKey: "veil") } }
    var veilMix: Bool { didSet { d.set(veilMix, forKey: "veilMix") } }                // a different one each time
    var veilOn: Bool { didSet { d.set(veilOn, forKey: "veilOn") } }
    var veilLinks: Bool { didSet { d.set(veilLinks, forKey: "veilLinks") } }
    var sounds: Bool { didSet { d.set(sounds, forKey: "sounds"); Sounds.shared.isOn = sounds } }
    var volume: Double { didSet { d.set(volume, forKey: "volume"); Sounds.shared.volume = Float(volume) } }
    var glassy: Bool { didSet { d.set(glassy, forKey: "glassy") } }
    var typing: Bool { didSet { d.set(typing, forKey: "typing") } }
    var haptics: Bool { didSet { d.set(haptics, forKey: "haptics") } }
    var motion: Double { didSet { d.set(motion, forKey: "motion") } }

    var marvin: String { didSet { d.set(marvin, forKey: "marvin") } }                 // his name
    var mark: Int { didSet { d.set(mark, forKey: "mark") } }                          // his colour. 0 follows the theme
    var line: Double { didSet { d.set(line, forKey: "line") } }                       // how thick he is drawn
    var extra: Extra { didSet { d.set(extra.rawValue, forKey: "extra") } }
    var marvinOnPages: Bool { didSet { d.set(marvinOnPages, forKey: "onPages") } }
    var marvinSounds: Bool { didSet { d.set(marvinSounds, forKey: "marvinSounds") } }
    var marvinOffers: Bool { didSet { d.set(marvinOffers, forKey: "offers") } }         // may speak up about a page
    var person: String { didSet { d.set(person, forKey: "person") } }               // your name, kept on this phone
    var showFavorites: Bool { didSet { d.set(showFavorites, forKey: "favs") } }
    var readyToType: Bool { didSet { d.set(readyToType, forKey: "ready") } }

    var engine: Engine { didSet { d.set(engine.rawValue, forKey: "engine") } }
    var suggestions: Bool { didSet { d.set(suggestions, forKey: "suggest") } }
    var shields: Bool { didSet { d.set(shields, forKey: "shields") } }
    var cookies: Bool { didSet { d.set(cookies, forKey: "cookies") } }
    var privacySignal: Bool { didSet { d.set(privacySignal, forKey: "gpc") } }
    var darkPages: Bool { didSet { d.set(darkPages, forKey: "darkPages") } }
    var archiveDays: Int { didSet { d.set(archiveDays, forKey: "archive") } }
    var lockPrivate: Bool { didSet { d.set(lockPrivate, forKey: "lock") } }
    var welcomed: Bool { didSet { d.set(welcomed, forKey: "welcomed") } }

    // The panel
    var quick: [QuickAction] { didSet { d.set(quick.map(\.rawValue), forKey: "quick") } }
    var hubAsk: Bool { didSet { d.set(hubAsk, forKey: "hubAsk") } }
    var hubShield: Bool { didSet { d.set(hubShield, forKey: "hubShield") } }
    var hubText: Bool { didSet { d.set(hubText, forKey: "hubText") } }
    var lookups: Bool { didSet { d.set(lookups, forKey: "lookups") } }                 // Marvin may look things up on the web
    var notes: [String] { didSet { d.set(notes, forKey: "notes") } }                   // what you asked Marvin to remember
    var saved: [String] { didSet { d.set(saved, forKey: "savedThemes") } }
    /// Marvin is around to ask. Never in a private tab.
    var asks: Bool { hubAsk && !hushed }

    /// Puts a theme on, in whichever place the current mode has for it.
    func wear(_ id: String) {
        switch mode {
        case .one: worldID = id
        case .appearance: if phoneIsDark { darkID = id } else { lightID = id }
        case .day: mode = .one; worldID = id
        }
        worn(.named(id))
    }
    func worn(_ w: World) { Haptics.shared.double(); Marvin.shared.play(.starry); Task { await Sounds.shared.prepare(hushed ? .hush : w); Sounds.shared.world() } }
    func keep(_ id: String) { Haptics.shared.tick(); Sounds.shared.keep(); withAnimation(.spring(duration: 0.35)) { if let i = saved.firstIndex(of: id) { saved.remove(at: i) } else { saved.insert(id, at: 0) } } }

    private init() {
        d.register(defaults: ["world": "dawn", "light": "day", "dark": "night", "veilOn": true, "sounds": true, "volume": 0.8, "typing": true, "haptics": true, "motion": 1.0, "marvin": "Marvin",
                              "line": 1.0, "onPages": true, "marvinSounds": true, "offers": true, "favs": true, "suggest": true, "shields": true, "cookies": true, "gpc": true, "archive": 30,
                              "hubAsk": true, "hubShield": true, "hubText": true, "lookups": true])
        let id = d.string(forKey: "world") ?? "dawn"
        worldID = id
        world = .named(id); own = .named(id)
        lightID = d.string(forKey: "light") ?? "day"; darkID = d.string(forKey: "dark") ?? "night"
        mode = SkyMode(rawValue: d.string(forKey: "mode") ?? "") ?? .one
        glow = d.integer(forKey: "glow")
        lettering = Lettering(rawValue: d.string(forKey: "lettering") ?? "") ?? .serif
        veil = VeilStyle(rawValue: d.integer(forKey: "veil")) ?? .clouds
        veilOn = d.bool(forKey: "veilOn"); veilMix = d.bool(forKey: "veilMix"); veilLinks = d.bool(forKey: "veilLinks")
        sounds = d.bool(forKey: "sounds"); volume = d.double(forKey: "volume"); glassy = d.bool(forKey: "glassy")
        typing = d.bool(forKey: "typing"); haptics = d.bool(forKey: "haptics"); motion = d.double(forKey: "motion")
        marvin = d.string(forKey: "marvin") ?? "Marvin"
        mark = d.integer(forKey: "mark"); line = d.double(forKey: "line"); extra = Extra(rawValue: d.integer(forKey: "extra")) ?? .none
        marvinOnPages = d.bool(forKey: "onPages"); person = d.string(forKey: "person") ?? ""; marvinSounds = d.bool(forKey: "marvinSounds"); marvinOffers = d.bool(forKey: "offers")
        showFavorites = d.bool(forKey: "favs"); readyToType = d.bool(forKey: "ready")
        engine = Engine(rawValue: d.string(forKey: "engine") ?? "") ?? .google
        suggestions = d.bool(forKey: "suggest"); shields = d.bool(forKey: "shields"); cookies = d.bool(forKey: "cookies")
        privacySignal = d.bool(forKey: "gpc"); darkPages = d.bool(forKey: "darkPages"); archiveDays = d.integer(forKey: "archive")
        lockPrivate = d.bool(forKey: "lock"); welcomed = d.bool(forKey: "welcomed")
        quick = d.stringArray(forKey: "quick")?.compactMap(QuickAction.init) ?? QuickAction.standard
        hubAsk = d.bool(forKey: "hubAsk"); hubShield = d.bool(forKey: "hubShield"); hubText = d.bool(forKey: "hubText"); lookups = d.bool(forKey: "lookups")
        notes = d.stringArray(forKey: "notes") ?? []; saved = d.stringArray(forKey: "savedThemes") ?? []
    }

    /// What the phone itself is set to, whatever sky is showing.
    @ObservationIgnored var phoneIsDark = false { didSet { if phoneIsDark != oldValue { refresh() } } }

    func refresh() {
        let w: World = switch mode {
        case .one: .named(worldID)
        case .appearance: .named(phoneIsDark ? darkID : lightID)
        case .day: .named(Sun.world(at: .now, place: Place.shared.here))
        }
        if w != own { own = w }
        let now = hushed ? World.hush : w
        if now != world { world = now }
    }

    static let glows: [UInt32] = [0, 0xFFC861, 0xFF9A6B, 0xFF8FB1, 0xB79CFF, 0x7CC4FF, 0x7DF0C8]
    /// The colour of loading.
    var light: UInt32 {
        if hushed { return 0xDCDCDE }
        if glow > 0, glow < Self.glows.count { return Self.glows[glow] }
        return ["night": 0x7DF0C8, "day": 0xFFD36B, "rain": 0xD8FFE4, "pearl": 0xC9B8FF, "grove": 0xE8F29A, "reef": 0x86F2DA, "blush": 0xC3B1FF, "ink": 0xB9B2FF,
                "cotton": 0xFFC4E0, "storm": 0xD6E6FF, "peaks": 0xFFD9A8, "orbit": 0x8FD0FF, "meadow": 0xF4F08A, "snowfall": 0xBFE0FF, "blossom": 0xFF9DBB, "mint": 0x9BE8C8, "plum": 0xFFA3C4, "lanterns": 0xFFC27A, "tide": 0xBFF3F0, "lava": 0xFFC36E, "arcade": 0xFF8AD8, "marble": 0xF3D08A, "contour": 0xD6F0B4, "maple": 0xFFC25A, "koi": 0xFFC08A, "facets": 0xFFB9CF, "crest": 0xF2C46E, "foil": 0xE4C8FF, "balloons": 0xFFC58A, "agate": 0x9FE6EA, "lavender": 0xE6B8FF, "bamboo": 0xDDF3A0][world.id] ?? 0xFFC861
    }
    /// Set while a web page fills the screen: true over a bright page, false over a dark one.
    var pageLight: Bool?
    var dark: Bool { hushed || pageLight.map { !$0 } ?? world.dark }        // a private tab keeps its dark grey over any page
    private var native: Bool { dark == world.dark }
    /// What the glass over a page is made of.
    var pane: Color { hushed ? Color(0x3A3A3B) : Color(uiColor: .systemBackground) }
    var ink: Color { native ? Color(world.ink) : dark ? .white : Color(0x1B1A24) }
    var soft: Color { ink.opacity(0.74) }
    var accent: Color { Color(native ? world.accent : world.otherAccent) }
    var onAccent: Color { native ? Color(world.onAccent) : dark ? Color(0x1B1A24) : .white }
    static let marks: [UInt32] = [0, 0xF2604F, 0xF29F0C, 0x2BAE76, 0x3D86F5, 0x8A67F2, 0xF0579B]
    /// The colour you picked for Marvin, or nil to let him match what he is standing on.
    var chosen: Color? { !hushed && mark > 0 && mark < Self.marks.count ? Color(Self.marks[mark]) : nil }
}

extension View {
    /// Display text in the chosen lettering.
    @MainActor func display(_ size: CGFloat, _ weight: Font.Weight = .semibold) -> some View {
        font(.system(size: min(UIFontMetrics.default.scaledValue(for: size), size * 1.35), weight: weight, design: Style.shared.lettering.design))
    }
    /// Text for controls and lists.
    @MainActor func label(_ size: CGFloat, _ weight: Font.Weight = .regular) -> some View {
        font(.system(size: min(UIFontMetrics.default.scaledValue(for: size), size * 1.4), weight: weight, design: Style.shared.lettering == .round ? .rounded : .default))
    }
}
