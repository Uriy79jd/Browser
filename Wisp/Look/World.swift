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
    var otherAccent: UInt32 { photo ? other : ["dawn": 0xFFB892, "day": 0x8EC5FF, "dusk": 0xFFB3D6, "night": 0x0B7461, "pearl": 0xC0BEFF, "rain": 0xA9DCC8, "ember": 0xB4501F, "grove": 0xBEE08A, "reef": 0x9BE8F0, "dunes": 0xFFB98A, "city": 0xA34F16, "paper": 0xFFB59E, "blush": 0xC0B8FF, "ink": 0x4B4691, "cotton": 0xDDB8FF, "storm": 0x33506E, "peaks": 0xA9CCF2, "orbit": 0x3B4FA8, "meadow": 0xF2D98A, "snowfall": 0x2D5691, "blossom": 0xFFB3C9, "glass": 0x8A3B5E, "mint": 0x9BE8CF, "plum": 0x8E3468, "private": 0x4A4A4C, "lanterns": 0x8A4A1E, "tide": 0x8FE0E4, "lava": 0x9A2F4E, "arcade": 0x9A2A8A, "marble": 0xF0CE8E, "contour": 0x9FDDB8, "maple": 0x9C3E16, "koi": 0x14606A, "facets": 0x5A3FA8, "crest": 0x8A5A14, "foil": 0xE2C2FF, "balloons": 0xFFB7B0, "agate": 0xA6E6DE, "lavender": 0xC9AEFF, "bamboo": 0xBFEFA4][id] ?? accent }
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

    /// Readable ink for the labels in the lower part of the picture, which can be darker or lighter than the sky.
    var foot: UInt32 { photo ? ink : Self.lightFoot.contains(id) ? (dark ? 0x1B1A24 : ink) : 0xFFFFFF }
    var step: UInt32 { photo ? ink : Self.lightStep.contains(id) ? (dark ? 0x1B1A24 : ink) : 0xFFFFFF }

    // where the picture is light, low down behind the labels and at the very bottom
    static let lightFoot: Set<String> = ["agate", "arcade", "balloons", "blossom", "blush", "contour", "cotton", "dawn", "day", "dunes", "dusk", "ember", "foil", "marble", "mint", "orbit", "paper", "pearl", "tide"]
    static let lightStep: Set<String> = ["agate", "blossom", "blush", "contour", "cotton", "dawn", "day", "dunes", "dusk", "ember", "foil", "koi", "lava", "marble", "mint", "pearl", "reef", "tide"]
    static func == (a: World, b: World) -> Bool { a.id == b.id && a.dark == b.dark }

    var colors: WorldColors {
        WorldColors(top: rgb(sky[0]), mid: rgb(sky[1]), low: rgb(sky[2]), sun: rgb(sky[3]), lit: rgb(sky[4]), shade: rgb(sky[5]), magic: rgb(sky[6]),
                    sunHeight: weather[0], sunSize: weather[1], stars: weather[2], aurora: weather[3],
                    cover: weather[4], rain: weather[5], glow: weather[6], discHeight: weather[7], scene: scene, sceneA: 0, sceneB: 0, sceneC: 0)
    }

    static let all: [World] = [
        World(id: "dawn", name: "Dawn", line: "Golden light over a sea of cloud", dark: false, ink: 0x3A2440, accent: 0xB4502F, onAccent: 0xFFFFFF,
              sky: [0xC3B0B4, 0xEAD6AA, 0xDCCCC3, 0xEFDEA7, 0xFAF4EA, 0xBCA7AB, 0xEDD9A4], weather: [0.045, 0, 0, 0, 1.0, 0, 1.0, 0.47], root: 50, scale: [0, 2, 4, 7, 9]),
        World(id: "day", name: "Noon", line: "High above the clouds at noon", dark: false, ink: 0x0E2C4C, accent: 0x1661B8, onAccent: 0xFFFFFF,
              sky: [0x3577B8, 0x62A0C6, 0xD4DAE1, 0x4C96C3, 0xE9EAEC, 0x286FB6, 0x2771B6], weather: [0.33, 0, 0, 0, 1.1, 0, 0.7, 0.47], root: 55, scale: [0, 2, 4, 7, 9]),
        World(id: "dusk", name: "Dusk", line: "The last pink light", dark: false, ink: 0x3B1B45, accent: 0x9A2F72, onAccent: 0xFFFFFF,
              sky: [0x9E5DA2, 0xDA9CB9, 0xDCB0BD, 0xF0C4B2, 0xFBEFEC, 0x9557A0, 0xDA98AA], weather: [0.08, 0, 0.35, 0, 1.0, 0, 1.0, 0.47], root: 48, scale: [0, 2, 4, 7, 9]),
        World(id: "night", name: "Aurora", line: "Northern lights over a mountain lake", dark: true, ink: 0xEAF3FF, accent: 0x7FF2CF, onAccent: 0x07203A,
              sky: [0x373F67, 0x376E6D, 0x162E37, 0x87C3B6, 0x87C2B6, 0x000203, 0x509F8D], weather: [0.36, 0, 1.0, 0.85, 0.95, 0, 0.5, 0.47], root: 52, scale: [0, 3, 5, 7, 10]),
        World(id: "pearl", name: "Pearl", line: "White cloud, soft and quiet", dark: false, ink: 0x2B3048, accent: 0x5A57B8, onAccent: 0xFFFFFF,
              sky: [0xC5CCD4, 0xD3D6D9, 0xE1E1E2, 0xEEEDED, 0xEDEDED, 0xB8C2CD, 0xB7C2CE], weather: [0.24, 0, 0, 0, 0.9, 0, 0.8, 0.47], root: 53, scale: [0, 2, 4, 7, 9]),
        World(id: "rain", name: "Rain", line: "Rain on a forest lake", dark: false, ink: 0x14302A, accent: 0x24614F, onAccent: 0xFFFFFF,
              sky: [0xB1B9B7, 0xB1B9B6, 0x60716A, 0xB9BFBD, 0xB8BFBC, 0x2F3C38, 0x7E8F88], weather: [0.3, 0, 0, 0, 1.15, 1, 0.6, 0.47], root: 45, scale: [0, 3, 5, 7, 10]),
        World(id: "ember", name: "Ember", line: "Clouds on fire at sunset", dark: true, ink: 0xFFEFE2, accent: 0xFFB070, onAccent: 0x2A1522,
              sky: [0x782006, 0xCE680A, 0xCE803A, 0xF0B618, 0xFBE68E, 0x6F1C06, 0xEAA112], weather: [0.05, 0, 0.25, 0, 1.15, 0, 1.0, 0.47], root: 47, scale: [0, 3, 5, 7, 10]),
        World(id: "grove", name: "Grove", line: "Tall trees, light coming through", dark: false, ink: 0x1C2E17, accent: 0x3F6B1E, onAccent: 0xFFFFFF,
              sky: [0xC4C5AE, 0xADAD96, 0x8C8C74, 0xDFE3C9, 0xEFEEE5, 0x1D2A0D, 0x9AA575], weather: [0.3, 0, 0, 0, 1, 0, 0.8, 0.47], root: 48, scale: [0, 3, 5, 7, 10], scene: 2),
        World(id: "reef", name: "Reef", line: "Under the sea, looking up", dark: false, ink: 0x06303C, accent: 0x0A6478, onAccent: 0xFFFFFF,
              sky: [0xCCE4EA, 0x9DCAD7, 0x5DA5B9, 0x73B6CA, 0xE6F1F4, 0x175969, 0x328FA6], weather: [0.5, 0, 0, 0, 1, 0, 0.7, 0.47], root: 50, scale: [0, 2, 4, 7, 9], scene: 3),
        World(id: "dunes", name: "Dunes", line: "Warm sand, long shadows", dark: false, ink: 0x3A1D28, accent: 0x9A3B2E, onAccent: 0xFFFFFF,
              sky: [0x8196A8, 0xADB5B1, 0xBC916D, 0xD4A47F, 0xB6BBB6, 0x937F6C, 0xCA966B], weather: [0.1, 0, 0, 0, 1, 0, 0.9, 0.47], root: 47, scale: [0, 2, 4, 7, 9], scene: 4),
        World(id: "city", name: "City", line: "Night lights through a wet window", dark: true, ink: 0xF7F3FF, accent: 0xFFC58A, onAccent: 0x231A33,
              sky: [0x222239, 0x332A32, 0x3E363D, 0xD8A192, 0xCFC5C2, 0x000001, 0xAB7477], weather: [0.1, 0, 0, 0, 1, 0, 0.6, 0.47], root: 45, scale: [0, 3, 5, 7, 10], scene: 5),
        World(id: "paper", name: "Paper", line: "Cut and layered by hand", dark: false, ink: 0x33283A, accent: 0xB0452F, onAccent: 0xFFFFFF,
              sky: [0xA39C8E, 0xC9B5A3, 0xC0AA98, 0xE0B19E, 0xDED4C7, 0x6D766D, 0xC0836B], weather: [0.3, 0, 0, 0, 1, 0, 0.6, 0.47], root: 53, scale: [0, 2, 4, 7, 9], scene: 6),
        World(id: "blush", name: "Blush", line: "Satin in the softest light", dark: false, ink: 0x2A2740, accent: 0x5B4FB8, onAccent: 0xFFFFFF,
              sky: [0xBCC0D3, 0xC5B1C0, 0xCAB1BB, 0xD8BBBF, 0xD5CED8, 0xBB9DAD, 0xCCA7B0], weather: [0.3, 0, 0, 0, 1, 0, 0.6, 0.47], root: 55, scale: [0, 2, 4, 7, 9], scene: 1),
        World(id: "ink", name: "Ink", line: "Black silk, easy on the eyes", dark: true, ink: 0xF1F0F6, accent: 0xC4BFFF, onAccent: 0x17181F,
              sky: [0x010207, 0x020205, 0x030407, 0x2A2F4B, 0x262C43, 0x000001, 0x1B1F37], weather: [0.3, 0, 0, 0, 1, 0, 0.4, 0.47], root: 45, scale: [0, 3, 5, 7, 10], scene: 1),
        World(id: "cotton", name: "Cotton", line: "Clouds the color of candy", dark: false, ink: 0x35275A, accent: 0x7A3F9E, onAccent: 0xFFFFFF,
              sky: [0x9993D2, 0xBA9BD2, 0xE3D5E3, 0xF3E9EE, 0xF2EAEF, 0x8585D0, 0x8384D0], weather: [0.10, 0, 0, 0, 1.05, 0, 0.9, 0.47], root: 52, scale: [0, 2, 4, 7, 9]),
        World(id: "storm", name: "Storm", line: "Rough sea, heavy sky", dark: true, ink: 0xF1F5F8, accent: 0xC9DDF5, onAccent: 0x1B2230,
              sky: [0x65798E, 0x8090A3, 0x707E89, 0xA9B3BE, 0xAAB3BD, 0x050A0F, 0x596F87], weather: [0.28, 0, 0, 0, 1.3, 0.55, 0.5, 0.47], root: 43, scale: [0, 3, 5, 7, 10]),
        World(id: "peaks", name: "Peaks", line: "Snowy mountains on still water", dark: false, ink: 0x13243A, accent: 0x1F5A8C, onAccent: 0xFFFFFF,
              sky: [0x879DB0, 0x99AAB7, 0x586573, 0xB0BFC8, 0xB3C0C7, 0x1C2833, 0x7F98AF], weather: [0.2, 0, 0.8, 0, 1, 0, 0.8, 0.47], root: 50, scale: [0, 2, 4, 7, 9], scene: 7),
        World(id: "orbit", name: "Orbit", line: "High above a blue planet", dark: true, ink: 0xF1F3FF, accent: 0x9CD4FF, onAccent: 0x070A20,
              sky: [0x090708, 0x070607, 0x0D0D0F, 0x3589C4, 0xB8C8D9, 0x000000, 0x1E79B4], weather: [0.3, 0, 1, 0, 1, 0, 0.5, 0.47], root: 45, scale: [0, 3, 5, 7, 10], scene: 8),
        World(id: "meadow", name: "Meadow", line: "Wildflowers and fireflies", dark: false, ink: 0x2E2416, accent: 0x7A5A12, onAccent: 0xFFFFFF,
              sky: [0x9D9D9F, 0xDFD3C4, 0xA47E47, 0xEAC39A, 0xFFF4E3, 0x090A00, 0xA26A0C], weather: [0.2, 0, 0, 0, 1, 0, 0.8, 0.47], root: 48, scale: [0, 2, 4, 7, 9], scene: 9),
        World(id: "snowfall", name: "Snowfall", line: "Quiet pines, slow snow", dark: true, ink: 0xF3F7FF, accent: 0xBFD8FF, onAccent: 0x14253C,
              sky: [0x4C70AF, 0x5D7299, 0x222F4C, 0x899DC4, 0x90A2C4, 0x071023, 0x4A6DAE], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 53, scale: [0, 3, 5, 7, 10], scene: 10),
        World(id: "blossom", name: "Blossom", line: "Cherry blossom, petals falling", dark: false, ink: 0x4A2433, accent: 0xB23A63, onAccent: 0xFFFFFF,
              sky: [0xAFB0BD, 0xC0C0C7, 0xC4B5BA, 0xBFAEB4, 0xCFC9CC, 0x955D68, 0xAB6C75], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 55, scale: [0, 2, 4, 7, 9], scene: 11),
        World(id: "glass", name: "Stained Glass", line: "Sun through colored glass", dark: true, ink: 0xFFFBF2, accent: 0xFFD98A, onAccent: 0x2A1A10,
              sky: [0x51686E, 0x69667A, 0x5D5555, 0xF0A074, 0xBDC4BB, 0x040407, 0xDE4A3D], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 47, scale: [0, 2, 4, 7, 9], scene: 12),
        World(id: "mint", name: "Mint", line: "Morning dew on a leaf", dark: false, ink: 0x16382F, accent: 0x1F7A62, onAccent: 0xFFFFFF,
              sky: [0xC3D3C6, 0xB8CEBE, 0xAEC7B5, 0xCFDDD1, 0xD0DDD2, 0x92B79F, 0x92B99F], weather: [0.3, 0, 0, 0, 1, 0, 0.6, 0.47], root: 55, scale: [0, 2, 4, 7, 9], scene: 1),
        World(id: "plum", name: "Plum", line: "Folds of dark velvet", dark: true, ink: 0xFBEFF6, accent: 0xF7B1CC, onAccent: 0x34162B,
              sky: [0x34061D, 0x1D0514, 0x110416, 0x62102B, 0x5D102A, 0x020003, 0x570D26], weather: [0.3, 0, 0, 0, 1, 0, 0.5, 0.47], root: 45, scale: [0, 3, 5, 7, 10], scene: 1),
        World(id: "lanterns", name: "Lanterns", line: "Paper lights over a lake", dark: true, ink: 0xFFF1DF, accent: 0xFFC987, onAccent: 0x2A1838,
              sky: [0x483F45, 0x5F5367, 0xB47A5D, 0xDD7926, 0xF7EBDA, 0x0F152D, 0xD26D17], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 48, scale: [0, 3, 5, 7, 10], scene: 13),
        World(id: "tide", name: "Tide", line: "The sea coming up the sand", dark: false, ink: 0x0A3440, accent: 0x0B6273, onAccent: 0xFFFFFF,
              sky: [0x609FB2, 0x7B9C9D, 0xB3A38F, 0x1B8BAA, 0xCBCDCF, 0x328598, 0x258AA7], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 55, scale: [0, 2, 4, 7, 9], scene: 14),
        World(id: "lava", name: "Lava", line: "Slow, warm and a bit retro", dark: true, ink: 0xFFEFF3, accent: 0xFFC36E, onAccent: 0x3A0F2E,
              sky: [0x6E0120, 0x83121F, 0xAB2715, 0xDF5D21, 0xE2985E, 0x140320, 0xD6420A], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 45, scale: [0, 3, 5, 7, 10], scene: 15),
        World(id: "arcade", name: "Arcade", line: "Neon lines to the horizon", dark: true, ink: 0xF6ECFF, accent: 0xFF8AD8, onAccent: 0x2A0A3E,
              sky: [0x190726, 0x36103D, 0x6E3D5E, 0xF8A2AF, 0xF6A4B3, 0x1A0622, 0xCB3C76], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 50, scale: [0, 3, 5, 7, 10], scene: 16),
        World(id: "marble", name: "Marble", line: "Cool stone, a little gold", dark: false, ink: 0x2C2B33, accent: 0x7E5A1E, onAccent: 0xFFFFFF,
              sky: [0xE0DFDD, 0xCCCAC9, 0xCBC7C3, 0xCFAF89, 0xE9E6E4, 0xA69889, 0xC3A78A], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 53, scale: [0, 2, 4, 7, 9], scene: 17),
        World(id: "contour", name: "Contour", line: "A map cut out of wood", dark: false, ink: 0x243026, accent: 0x2F6A4C, onAccent: 0xFFFFFF,
              sky: [0xA7A37F, 0xA3A07B, 0x91876A, 0xC4AE8B, 0xC3BA9A, 0x324F47, 0xAF8F66], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 52, scale: [0, 2, 4, 7, 9], scene: 18),
        World(id: "maple", name: "Fall", line: "Red leaves in the low sun", dark: true, ink: 0xFFF5E6, accent: 0xFFD58A, onAccent: 0x3E1A10,
              sky: [0xA05D29, 0xB1722E, 0x923B09, 0xD25412, 0xDACFBB, 0x330400, 0xC5450A], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 47, scale: [0, 3, 5, 7, 10], scene: 19),
        World(id: "koi", name: "Koi", line: "Fish in a still pond", dark: true, ink: 0xEFFBF6, accent: 0xFFB694, onAccent: 0x0E2F33,
              sky: [0x4E5A4B, 0x574E46, 0x363B38, 0xD87347, 0xC6C1B9, 0x0A1D23, 0xCB6539], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 50, scale: [0, 3, 5, 7, 10], scene: 20),
        World(id: "facets", name: "Facets", line: "Folded paper, catching light", dark: true, ink: 0xF7F3FF, accent: 0xFFD0DE, onAccent: 0x2A1E5C,
              sky: [0x404488, 0x5E4DA2, 0x844E9A, 0xBD7A82, 0xBB827C, 0x232D73, 0x785597], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 57, scale: [0, 3, 5, 7, 10], scene: 21),
        World(id: "crest", name: "Crest", line: "Glazed tiles, wave after wave", dark: true, ink: 0xF2F7FF, accent: 0xF7D79A, onAccent: 0x12264A,
              sky: [0x374D6B, 0x324968, 0x324660, 0x73859A, 0x768AA0, 0x0D1D39, 0x4F5655], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 45, scale: [0, 3, 5, 7, 10], scene: 22),
        World(id: "foil", name: "Foil", line: "Crinkled foil that shifts color", dark: false, ink: 0x33284E, accent: 0x6A3FA0, onAccent: 0xFFFFFF,
              sky: [0xC0B7C2, 0xA9B1B9, 0xA9B6BE, 0xEBF3F9, 0xF8FAFC, 0x8F91BC, 0x889BC3], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 60, scale: [0, 2, 4, 7, 9], scene: 23),
        World(id: "balloons", name: "Balloons", line: "Up early, over the hills", dark: false, ink: 0x34264A, accent: 0x9C3D4E, onAccent: 0xFFFFFF,
              sky: [0x929FAA, 0xAEB0AE, 0xA87D66, 0xE8CFB4, 0xEBE0D0, 0x5D211A, 0x8C320C], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 53, scale: [0, 2, 4, 7, 9], scene: 24),
        World(id: "agate", name: "Agate", line: "A polished slice of stone", dark: false, ink: 0x07303A, accent: 0x0D6470, onAccent: 0xFFFFFF,
              sky: [0x78A6A8, 0x72A6A7, 0x6C959A, 0x91B7B9, 0xC7CECD, 0x2C646F, 0x348C8F], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 43, scale: [0, 3, 5, 7, 10], scene: 25),
        World(id: "lavender", name: "Lavender", line: "Rows and rows, last light", dark: false, ink: 0x2E1F4A, accent: 0x6A3FB0, onAccent: 0xFFFFFF,
              sky: [0x87919B, 0xB1B4B1, 0x6D5870, 0xD1BD99, 0xD5CBB8, 0x050303, 0xB09A8B], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 50, scale: [0, 3, 5, 7, 10], scene: 26),
        World(id: "bamboo", name: "Bamboo", line: "Green light and quiet", dark: false, ink: 0x17301F, accent: 0x2C6A35, onAccent: 0xFFFFFF,
              sky: [0xB9C1A6, 0xA1AB89, 0x8D9773, 0xEFF0E5, 0xF5F4F0, 0x494E2E, 0x85975D], weather: [0.3, 0, 0, 0, 1, 0, 0.7, 0.47], root: 52, scale: [0, 2, 4, 7, 9], scene: 27),
    ]
    /// What everything turns to in a private tab, whichever theme you use. Plain grey, so it can't be taken for any of them.
    static let hush = World(id: "private", name: "Private", line: "Nothing is remembered", dark: true, ink: 0xF5F5F6, accent: 0xE6E6E8, onAccent: 0x1D1D1E,
                            sky: [0x292A2E, 0x1D1F22, 0x15171A, 0x3E3F44, 0x3D3E43, 0x0A0B0E, 0x3A3B40], weather: [0.3, 0, 0, 0, 1, 0, 0.4, 0.47], root: 45, scale: [0, 3, 5, 7, 10], scene: 1)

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
    /// Marvin, and everything that thinks. Off means off, until you turn him back on.
    var here: Bool { didSet { d.set(here, forKey: "marvinHere") } }
    /// Nobody around: a private tab, or he has been turned off.
    var alone: Bool { hushed || !here }
    var asks: Bool { hubAsk && !alone }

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
                              "marvinHere": true, "hubAsk": true, "hubShield": true, "hubText": true, "lookups": true])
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
        here = d.bool(forKey: "marvinHere"); hubAsk = d.bool(forKey: "hubAsk"); hubShield = d.bool(forKey: "hubShield"); hubText = d.bool(forKey: "hubText"); lookups = d.bool(forKey: "lookups")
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
