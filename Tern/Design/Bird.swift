import SwiftUI

/// A theme. Colours come from the plumage of the real bird; the drawing lives in Wing.swift.
struct Bird: Identifiable, Equatable, Sendable {
    struct Ink: Sendable { let at: Double, hex: UInt32 }
    struct Row: Sendable { let length: Double, near: Double, width: Double, inks: [[Ink]] }

    let id: String, name: String, note: String
    let day: (UInt32, UInt32), night: (UInt32, UInt32)
    let dayAccent: UInt32, nightAccent: UInt32
    let shade: UInt32, rim: Double, depth: Double
    let mirrored: Bool
    /// True when the top of the wing is dark enough to need a white clock.
    let darkTop: Bool
    /// Longest feathers first, so shorter rows lie on top.
    let rows: [Row]

    static func == (a: Bird, b: Bird) -> Bool { a.id == b.id }
    static func named(_ id: String) -> Bird { all.first { $0.id == id } ?? all[0] }

    static let all: [Bird] = [
        Bird(id: "tern", name: "Tern", note: "Soft grey, a black cap",
             day: (0xEEF1F4, 0xD3D9E0), night: (0x1A1D23, 0x0E1013), dayAccent: 0xC4261C, nightAccent: 0xFF7A6B,
             shade: 0x1E2634, rim: 0.3, depth: 1, mirrored: true, darkTop: false, rows: [
                Row(length: 2.55, near: 0.42, width: 0.128, inks: [[Ink(at: 0, hex: 0xC9D0D9), Ink(at: 0.7, hex: 0xA9B3C0), Ink(at: 0.83, hex: 0x23272F), Ink(at: 1, hex: 0x121419)]]),
                Row(length: 1.72, near: 0.5, width: 0.118, inks: [[Ink(at: 0, hex: 0xD5DBE2), Ink(at: 1, hex: 0xF9FAFB)]]),
                Row(length: 1.12, near: 0.58, width: 0.104, inks: [[Ink(at: 0, hex: 0xB9C2CD), Ink(at: 1, hex: 0xD5DBE2)]]),
                Row(length: 0.66, near: 0.7, width: 0.092, inks: [[Ink(at: 0, hex: 0xEEF1F4), Ink(at: 1, hex: 0xFFFFFF)]]),
             ]),
        Bird(id: "kingfisher", name: "Kingfisher", note: "River blue and a flash of orange",
             day: (0xD6ECF6, 0xAED6EA), night: (0x0B2C6E, 0x061A45), dayAccent: 0x0A5CB2, nightAccent: 0x56CBF2,
             shade: 0x020A28, rim: 0.3, depth: 1, mirrored: false, darkTop: false, rows: [
                Row(length: 2.55, near: 0.42, width: 0.128, inks: [[Ink(at: 0, hex: 0x0A3E94), Ink(at: 0.7, hex: 0x0B61C4), Ink(at: 1, hex: 0x1688DC)]]),
                Row(length: 1.72, near: 0.5, width: 0.118, inks: [[Ink(at: 0, hex: 0x0C87C9), Ink(at: 1, hex: 0x25CFE2)]]),
                Row(length: 1.12, near: 0.58, width: 0.104, inks: [[Ink(at: 0, hex: 0xD94E08), Ink(at: 1, hex: 0xFF8526)]]),
                Row(length: 0.66, near: 0.7, width: 0.092, inks: [[Ink(at: 0, hex: 0xFFE9CC), Ink(at: 1, hex: 0xFFFFFF)]]),
             ]),
        Bird(id: "flamingo", name: "Flamingo", note: "Coral pinks, black at the tips",
             day: (0xFFDDE0, 0xFFC3CB), night: (0x3A1222, 0x1E0911), dayAccent: 0xB81648, nightAccent: 0xFF92A5,
             shade: 0x820A32, rim: 0.3, depth: 1, mirrored: false, darkTop: false, rows: [
                Row(length: 2.55, near: 0.42, width: 0.128, inks: [[Ink(at: 0, hex: 0xF6446A), Ink(at: 0.74, hex: 0xFF6E86), Ink(at: 0.87, hex: 0x33121F), Ink(at: 1, hex: 0x1C0A14)]]),
                Row(length: 1.72, near: 0.5, width: 0.118, inks: [[Ink(at: 0, hex: 0xF03E63), Ink(at: 1, hex: 0xFF6F85)]]),
                Row(length: 1.12, near: 0.58, width: 0.104, inks: [[Ink(at: 0, hex: 0xFF7F6B), Ink(at: 1, hex: 0xFFA590)]]),
                Row(length: 0.66, near: 0.7, width: 0.092, inks: [[Ink(at: 0, hex: 0xFFC2C6), Ink(at: 1, hex: 0xFFE3E3)]]),
             ]),
        Bird(id: "mallard", name: "Mallard", note: "Bottle green and a blue stripe",
             day: (0xE2E8D8, 0xC3D0B8), night: (0x10352A, 0x081A14), dayAccent: 0x0B6346, nightAccent: 0x4BD3A5,
             shade: 0x000E0A, rim: 0.3, depth: 1, mirrored: true, darkTop: false, rows: [
                Row(length: 2.55, near: 0.42, width: 0.128, inks: [[Ink(at: 0, hex: 0x6B5B4B), Ink(at: 1, hex: 0xA8957E)]]),
                Row(length: 1.72, near: 0.5, width: 0.118, inks: [[Ink(at: 0, hex: 0x1D2FA0), Ink(at: 0.78, hex: 0x3B4DE2), Ink(at: 0.8, hex: 0x11131C), Ink(at: 0.87, hex: 0x11131C), Ink(at: 0.89, hex: 0xFFFFFF), Ink(at: 1, hex: 0xFFFFFF)]]),
                Row(length: 1.12, near: 0.58, width: 0.104, inks: [[Ink(at: 0, hex: 0x0A4B37), Ink(at: 1, hex: 0x129268)]]),
                Row(length: 0.66, near: 0.7, width: 0.092, inks: [[Ink(at: 0, hex: 0xD99E00), Ink(at: 1, hex: 0xFFD136)]]),
             ]),
        Bird(id: "puffin", name: "Puffin", note: "Black and white, bright bill",
             day: (0xE9EDED, 0xC9D2D5), night: (0x161B22, 0x0A0D11), dayAccent: 0xB43705, nightAccent: 0xFF9E55,
             shade: 0x0E141E, rim: 0.3, depth: 1, mirrored: false, darkTop: false, rows: [
                Row(length: 2.55, near: 0.42, width: 0.128, inks: [[Ink(at: 0, hex: 0x151920), Ink(at: 1, hex: 0x303947)]]),
                Row(length: 1.72, near: 0.5, width: 0.118, inks: [[Ink(at: 0, hex: 0xE8ECEC), Ink(at: 1, hex: 0xFFFFFF)]]),
                Row(length: 1.12, near: 0.58, width: 0.104, inks: [[Ink(at: 0, hex: 0xE8450C), Ink(at: 1, hex: 0xFF7A1F)]]),
                Row(length: 0.66, near: 0.7, width: 0.092, inks: [[Ink(at: 0, hex: 0xFFBB1C), Ink(at: 1, hex: 0xFFD868)]]),
             ]),
        Bird(id: "goldfinch", name: "Goldfinch", note: "Yellow bars on black",
             day: (0xF3E6C0, 0xE0CB92), night: (0x2A1F0D, 0x140E05), dayAccent: 0x7E5200, nightAccent: 0xFFD233,
             shade: 0x321C04, rim: 0.3, depth: 1, mirrored: true, darkTop: true, rows: [
                Row(length: 2.55, near: 0.42, width: 0.128, inks: [[Ink(at: 0, hex: 0x17130F), Ink(at: 0.86, hex: 0x241D16), Ink(at: 0.88, hex: 0xFFFDF6), Ink(at: 1, hex: 0xFFFDF6)]]),
                Row(length: 1.72, near: 0.5, width: 0.118, inks: [[Ink(at: 0, hex: 0xEDAE00), Ink(at: 1, hex: 0xFFD21C)]]),
                Row(length: 1.12, near: 0.58, width: 0.104, inks: [[Ink(at: 0, hex: 0x17130F), Ink(at: 1, hex: 0x2C241B)]]),
                Row(length: 0.66, near: 0.7, width: 0.092, inks: [[Ink(at: 0, hex: 0xA9101B), Ink(at: 1, hex: 0xE5262F)]]),
             ]),
        Bird(id: "roller", name: "Roller", note: "Lilac, sky and leaf",
             day: (0xC9EADF, 0x97D2C5), night: (0x10264A, 0x081327), dayAccent: 0x2346C9, nightAccent: 0xC39BF2,
             shade: 0x1E1450, rim: 0.3, depth: 1, mirrored: false, darkTop: false, rows: [
                Row(length: 2.55, near: 0.42, width: 0.128, inks: [[Ink(at: 0, hex: 0x1E3FBF), Ink(at: 0.65, hex: 0x2D5BE8), Ink(at: 1, hex: 0x152C86)]]),
                Row(length: 1.72, near: 0.5, width: 0.118, inks: [[Ink(at: 0, hex: 0x27B5DB), Ink(at: 1, hex: 0x86E6F0)]]),
                Row(length: 1.12, near: 0.58, width: 0.104, inks: [[Ink(at: 0, hex: 0x9A55C4), Ink(at: 1, hex: 0xCF97EA)]]),
                Row(length: 0.66, near: 0.7, width: 0.092, inks: [[Ink(at: 0, hex: 0x5E9A3C), Ink(at: 1, hex: 0x9BCF63)]]),
             ]),
        Bird(id: "raven", name: "Raven", note: "Black until the light hits it",
             day: (0xDADCE6, 0xB9BDCF), night: (0x08090D, 0x000000), dayAccent: 0x3E3A8F, nightAccent: 0x9FACFF,
             shade: 0x000000, rim: 0.16, depth: 3, mirrored: true, darkTop: true, rows: [
                Row(length: 2.55, near: 0.42, width: 0.128, inks: [[Ink(at: 0, hex: 0x0B0C12), Ink(at: 0.55, hex: 0x1A2146), Ink(at: 1, hex: 0x3E4FB0)]]),
                Row(length: 1.72, near: 0.5, width: 0.118, inks: [[Ink(at: 0, hex: 0x0B0C12), Ink(at: 0.55, hex: 0x142C38), Ink(at: 1, hex: 0x2A7488)]]),
                Row(length: 1.12, near: 0.58, width: 0.104, inks: [[Ink(at: 0, hex: 0x0D0E15), Ink(at: 1, hex: 0x3B2A66)]]),
                Row(length: 0.66, near: 0.7, width: 0.092, inks: [[Ink(at: 0, hex: 0x0B0B10), Ink(at: 1, hex: 0x22232F)]]),
             ]),
    ]
}
