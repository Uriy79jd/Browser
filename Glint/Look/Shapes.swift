import SwiftUI

/// A repeatable stream of small random numbers.
struct Chance {
    var s: UInt64
    init(_ seed: some BinaryInteger) { s = UInt64(truncatingIfNeeded: seed) &* 0x9E3779B97F4A7C15 | 1 }
    mutating func next() -> Double { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return Double(s >> 11) / Double(1 << 53) }
    mutating func next(_ a: Double, _ b: Double) -> Double { a + (b - a) * next() }
}

/// White light, taken apart.
enum Spectrum {
    static let colors: [Color] = [0xFF6A6A, 0xFFA552, 0xFFDF62, 0x6FDC8C, 0x54BDF5, 0x7490FF, 0xB48CFF].map { Color(hex: $0) }
    static let across = LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing)
    static let down = LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
    /// Where a colour sits in the rainbow, from red at 0 to violet at 1.
    static func place(_ c: UInt32) -> Double {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(red: CGFloat(c >> 16 & 255) / 255, green: CGFloat(c >> 8 & 255) / 255, blue: CGFloat(c & 255) / 255, alpha: 1).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        return h > 0.92 ? 0 : min(1, h / 0.80)
    }
}

/// The plain wall behind panels, with a little of the rainbow let in at the top.
struct Wall: View {
    var pane: Pane
    var body: some View {
        pane.ground.overlay(alignment: .topTrailing) {
            Spectrum.down.frame(width: 560, height: 84).blur(radius: 24).rotationEffect(.degrees(-31)).offset(x: 220, y: -26)
                .opacity(pane.dark ? 0.50 : 0.42).mask { LinearGradient(colors: [.black.opacity(0), .black], startPoint: UnitPoint(x: 0.25, y: 1), endPoint: .topTrailing).frame(width: 1000, height: 700) }
        }
        .clipped().accessibilityHidden(true)
    }
}

/// Cracks running out from where a pane was hit.
struct Crack: Shape {
    var seed = 1
    var hit = UnitPoint(x: 0.70, y: 0.34)
    func path(in r: CGRect) -> Path {
        var c = Chance(seed), p = Path()
        let o = CGPoint(x: r.minX + r.width * hit.x, y: r.minY + r.height * hit.y), arms = 7
        for i in 0..<arms {
            var a = (Double(i) + c.next(-0.28, 0.28)) / Double(arms) * 2 * .pi, q = o
            p.move(to: o)
            for k in 0..<12 {
                let l = c.next(9, 22); a += c.next(-0.38, 0.38)
                let n = CGPoint(x: q.x + cos(a) * l, y: q.y + sin(a) * l)
                p.addLine(to: n)
                if k == 2 || k == 5, c.next() > 0.4 { let b = a + (c.next() > 0.5 ? 0.8 : -0.8); p.addLine(to: CGPoint(x: n.x + cos(b) * l * 1.3, y: n.y + sin(b) * l * 1.3)); p.move(to: n) }
                q = n
                if !r.contains(q) { break }
            }
        }
        return p
    }
}

extension View {
    /// Glass over a web page: tinted enough to stay readable on anything.
    func pageGlass<S: Shape>(_ shape: S, solid: Double = 0.30) -> some View { glassEffect(.regular.tint(Color(uiColor: .systemBackground).opacity(solid)).interactive(), in: shape) }
    /// A pane to read from, laid over the light.
    func slab(_ pane: Pane, corner: CGFloat = 30) -> some View { glassEffect(.regular.tint(pane.ground.opacity(pane.dark ? 0.34 : 0.42)), in: .rect(cornerRadius: corner, style: .continuous)) }
    /// Comes into focus from below, one after another.
    func arrive(_ order: Int, _ on: Bool) -> some View {
        opacity(on ? 1 : 0).offset(y: on ? 0 : 18).scaleEffect(on ? 1 : 0.94).blur(radius: on ? 0 : 7)
            .animation(.spring(duration: 0.7, bounce: 0.24).delay(Double(min(order, 12)) * 0.05), value: on)
    }
}

struct Squeeze: ButtonStyle {
    var amount = 0.93
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? amount : 1).animation(.spring(duration: 0.28, bounce: 0.45), value: configuration.isPressed)
    }
}

/// The part of a pane that shows from behind another: its top edge, a corner and its side.
private struct BehindEdge: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.minX + r.width * 0.26, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - 5.6, y: r.minY))
        p.addArc(tangent1End: CGPoint(x: r.maxX, y: r.minY), tangent2End: CGPoint(x: r.maxX, y: r.minY + 5.6), radius: 5.6)
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY - r.height * 0.24))
        return p
    }
}

/// A round button to sit on glass.
struct Knob: View {
    var icon: String
    var label: String
    var size: CGFloat = 50
    var count: Int? = nil
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Group {
                if let count {
                    // Two panes, one behind the other, with how many.
                    ZStack {
                        BehindEdge().stroke(style: StrokeStyle(lineWidth: 1.7, lineCap: .round)).frame(width: 19.3, height: 22.3).offset(x: 2.2, y: -2.2)
                        RoundedRectangle(cornerRadius: 6.5, style: .continuous).strokeBorder(lineWidth: 1.7).frame(width: 21, height: 24).offset(x: -2.2, y: 2.2)
                        Text(count > 99 ? "∞" : "\(count)").font(.system(size: count > 9 ? 10.5 : 12.5, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText(value: Double(count))).offset(x: -2.2, y: 2.2)
                    }
                    .animation(.spring(duration: 0.4, bounce: 0.4), value: count)
                } else { Image(systemName: icon).font(.system(size: size * 0.36, weight: .medium)).contentTransition(.symbolEffect(.replace)) }
            }
            .foregroundStyle(.primary)
            .frame(width: size, height: size).contentShape(.circle)
        }
        .buttonStyle(Squeeze()).accessibilityLabel(label)
    }
}

/// The main button: coloured glass.
struct TintedGlass: ButtonStyle {
    var pane: Pane
    var wide = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.plain(17.5, .semibold)).foregroundStyle(pane.onSpot).lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 30).frame(height: 54).frame(maxWidth: wide ? .infinity : nil).contentShape(.capsule)
            .glassEffect(.regular.tint(pane.spot.opacity(0.88)).interactive(), in: .capsule)
            .opacity(enabled ? 1 : 0.45)
            .scaleEffect(configuration.isPressed ? 0.97 : 1).animation(.spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
    }
}

/// A site's icon, or its first letter until the icon arrives.
struct SiteIcon: View {
    var url: URL?
    var size: CGFloat = 28
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.26, style: .continuous)
        Group {
            if let i = Icons.shared.icon(url) {
                Image(uiImage: i).resizable().interpolation(.high).scaledToFill().frame(width: size, height: size).background(.white).clipShape(shape)
            } else {
                let pane = Look.shared.pane, name = Address.siteName(url), n = name.unicodeScalars.reduce(3) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
                let tone = [pane.accent, pane.deep, pane.pools[1], pane.pools[2]][n % 4]
                Text(name.prefix(1).uppercased()).font(.system(size: size * 0.52, weight: .bold, design: .rounded)).foregroundStyle(tone.brightness > 0.6 ? Color(hex: 0x10121A) : .white)
                    .frame(width: size, height: size).background(shape.fill(Color(hex: tone).gradient))
            }
        }
        .accessibilityHidden(true)
    }
}

struct Toast: Equatable, Identifiable {
    let id = UUID()
    var text: String
    var icon: String
    var undo: (() -> Void)? = nil
    static func == (a: Toast, b: Toast) -> Bool { a.id == b.id }
}

/// A beam that lengthens as the next page loads: white hot at its tip, a rainbow behind.
struct SpectrumLine: View, Animatable {
    var progress: Double
    var animatableData: Double { get { progress } set { progress = newValue } }
    var body: some View {
        Canvas { g, s in
            let end = s.width * max(0.03, min(1, progress)), y = s.height / 2, h: CGFloat = 2.6
            let line = Path(roundedRect: CGRect(x: 0, y: y - h / 2, width: end, height: h), cornerRadius: h / 2)
            g.fill(line, with: .linearGradient(Gradient(colors: Spectrum.colors.reversed()), startPoint: .zero, endPoint: CGPoint(x: end, y: 0)))
            g.fill(Path(ellipseIn: CGRect(x: end - 5, y: y - 5, width: 10, height: 10)), with: .radialGradient(Gradient(colors: [.white, .white.opacity(0)]), center: CGPoint(x: end, y: y), startRadius: 0, endRadius: 5))
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Lines of nothing in particular with light passing through them, for when words are on their way.
struct Shimmer: View {
    var pane: Pane
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 40, paused: reduce)) { tl in
            let t = reduce ? 0.5 : tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.9) / 1.9
            Canvas { g, s in
                var bars = Path()
                for row in 0..<3 { bars.addRoundedRect(in: CGRect(x: 0, y: s.height * (Double(row) + 0.18) / 3, width: s.width * [0.94, 0.80, 0.52][row], height: min(13, s.height / 5)), cornerSize: CGSize(width: 7, height: 7)) }
                g.fill(bars, with: .color(pane.words.opacity(0.09)))
                g.clip(to: bars)
                let w = s.width * 0.62, x = -w + (s.width + w) * t
                g.fill(Path(CGRect(x: x, y: 0, width: w, height: s.height)), with: .linearGradient(Gradient(colors: [Spectrum.colors[0].opacity(0)] + Spectrum.colors.map { $0.opacity(0.75) } + [Spectrum.colors[6].opacity(0)]), startPoint: CGPoint(x: x, y: 0), endPoint: CGPoint(x: x + w, y: s.height * 0.3)))
            }
        }
        .accessibilityLabel("Working")
    }
}
