import SwiftUI
import UIKit

/// The colours in force right now: one bird, by day or by night.
struct Look: Equatable {
    let bird: Bird
    let night: Bool

    var sky: (Color, Color) { let s = night ? bird.night : bird.day; return (Color(hex: s.0), Color(hex: s.1)) }
    var accent: Color { Color(hex: night ? bird.nightAccent : bird.dayAccent) }
    var onAccent: Color { night ? Color(hex: 0x101114) : .white }
    /// Behind lists and reading, a much calmer cut of the sky.
    var paper: Color { night ? Color(hex: bird.night.1).mix(with: .black, by: 0.25) : Color(hex: bird.day.0).mix(with: .white, by: 0.62) }
    var card: Color { night ? Color(hex: bird.night.0).mix(with: .white, by: 0.07) : Color.white.opacity(0.86) }
    var ink: Color { night ? Color(white: 0.95) : Color(hex: bird.shade).mix(with: .black, by: 0.35) }
    var faint: Color { ink.opacity(night ? 0.66 : 0.68) }

    static func == (a: Look, b: Look) -> Bool { a.bird == b.bird && a.night == b.night }
}

extension EnvironmentValues { @Entry var look = Look(bird: .all[0], night: false) }

/// Reads the current theme and hands it down the tree.
struct Dressed: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    let bird: Bird
    func body(content: Content) -> some View {
        let look = Look(bird: bird, night: scheme == .dark)
        content.environment(\.look, look).tint(look.accent)
    }
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255)
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
    /// How light the colour looks, 0 to 1.
    var lightness: CGFloat {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return 0.299 * r + 0.587 * g + 0.114 * b
    }
}

extension Font {
    /// Titles use the wide cut of the system face. Everything else stays standard and follows the reader's text size.
    static func wide(_ style: Font.TextStyle, _ weight: Font.Weight = .bold) -> Font { .system(style, weight: weight).width(.expanded) }
}

/// How the glass looks. People's eyes differ, so it's theirs to set.
enum GlassKind: String, CaseIterable, Identifiable {
    case soft, clear, tinted
    var id: String { rawValue }
    var name: String { switch self { case .soft: "Soft"; case .clear: "Clear"; case .tinted: "Tinted" } }
}

struct TernGlass<S: Shape>: ViewModifier {
    @Environment(\.look) private var look
    @Environment(Prefs.self) private var prefs
    let shape: S
    var press = false

    func body(content: Content) -> some View { content.glassEffect(kind, in: shape) }

    private var kind: Glass {
        let base: Glass = switch prefs.glass {
        case .soft: .regular
        case .clear: .clear
        case .tinted: .regular.tint(look.accent.opacity(look.night ? 0.28 : 0.20))
        }
        return press ? base.interactive() : base
    }
}

extension View {
    func ternGlass<S: Shape>(_ shape: S, press: Bool = false) -> some View { modifier(TernGlass(shape: shape, press: press)) }
}

/// Small taps under the finger. Tern makes no sounds at all.
@MainActor enum Touch {
    static var on = true
    private static let light = UIImpactFeedbackGenerator(style: .light), pick = UISelectionFeedbackGenerator()
    static func tap() { if on { light.impactOccurred(intensity: 0.7) } }
    static func tick() { if on { pick.selectionChanged() } }
}

extension Animation {
    /// The one spring everything in Tern moves on.
    static let glide = Animation.spring(response: 0.36, dampingFraction: 0.86)
    static let unfold = Animation.spring(response: 0.62, dampingFraction: 0.90)
}
