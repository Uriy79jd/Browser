import SwiftUI

/// Everything needed to draw Marvin at one moment.
struct Look {
    var gx = 0.0, gy = 0.0, yaw = 0.0, pitch = 0.0, roll = 0.0, squash = 0.0
    var openL = 1.0, openR = 1.0, smileL = 0.0, smileR = 0.0, wide = 0.0
    var mouth = 0.8, open = 0.0, blush = 0.0, dizzy = 0.0, think = 0.0, shades = 0.0
    var bob = 0.0, turn = 0.0, sleep = 0.0, time = 0.0
}

/// Marvin himself: two tall eyes and a big smile, in thick rounded lines. Units run from -1 to 1 across the view, with y growing up.
enum Pen {
    private static func ease(_ a: Double, _ b: Double, _ x: Double) -> Double { let t = max(0, min(1, (x - a) / (b - a))); return t * t * (3 - 2 * t) }
    private static func p(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x, y: -y) }

    private static func place(_ g: inout GraphicsContext, _ s: CGSize, _ l: Look) {
        let k = min(s.width, s.height) / 2
        g.translateBy(x: s.width / 2, y: s.height / 2 - l.bob * k)
        g.scaleBy(x: k, y: k)
        g.rotate(by: .radians(l.roll))
        g.scaleBy(x: (1 + l.squash * 0.5) * (l.turn == 0 ? 1 : cos(l.turn)), y: 1 - l.squash)
    }

    /// Rosy cheeks sit under the lines, in their own colour.
    static func cheeks(_ given: GraphicsContext, _ s: CGSize, _ l: Look, always: Bool) {
        let a = max(l.blush, always ? 0.75 : 0); guard a > 0.02 else { return }
        var g = given; place(&g, s, l)
        let dx = (l.gx * 0.055 + l.yaw * 0.22) * 0.8, dy = (l.gy * 0.045 - l.pitch * 0.2) * 0.8
        for side in [-1.0, 1.0] { g.fill(Path(ellipseIn: CGRect(x: side * 0.345 + dx - 0.075, y: 0.035 - dy - 0.05, width: 0.15, height: 0.10)), with: .color(Color(0xFF7E93).opacity(0.55 * min(1, a)))) }
    }

    static func lines(_ given: GraphicsContext, _ s: CGSize, _ l: Look, weight: Double, extra: Extra) {
        var g = given; place(&g, s, l)
        let ink = GraphicsContext.Shading.color(.black), W = 0.088 * weight
        let round = StrokeStyle(lineWidth: W, lineCap: .round, lineJoin: .round)
        let dx = l.gx * 0.055 + l.yaw * 0.22, dy = l.gy * 0.045 - l.pitch * 0.2

        // Eyes. Tall lines that shorten to a dot, then close into a curve.
        let shut = max(1 - max(0, min(1, l.openL / 0.35)), 1 - max(0, min(1, l.openR / 0.35)), l.smileL, l.smileR, l.dizzy)
        let gap = 0.118 + 0.052 * ease(0, 1, shut) + 0.022 * l.wide + (extra == .glasses ? 0.032 : 0)
        var eyes = Path()
        for (side, open, smile) in [(-1.0, l.openL, l.smileL), (1.0, l.openR, l.smileR)] where l.shades < 0.5 {
            let x = side * gap + dx, y = 0.185 + dy + 0.035 * l.wide - 0.03 * ease(0, 1, shut)
            if l.dizzy > 0.5 {
                let r = 0.066
                eyes.move(to: p(x - r, y - r)); eyes.addLine(to: p(x + r, y + r)); eyes.move(to: p(x - r, y + r)); eyes.addLine(to: p(x + r, y - r))
            } else if smile > 0.5 {
                let k = (smile - 0.5) * 2, w = 0.082 * k, u = 0.045 * k
                eyes.move(to: p(x - w, y - u)); eyes.addQuadCurve(to: p(x + w, y - u), control: p(x, y + u * 2.1))
            } else if open > 0.2 {
                let h = 0.150 * (1 - 0.10 * l.wide) * (open - 0.2) / 0.8 * (1 - 2 * smile) * (extra == .glasses ? 0.72 : 1)
                eyes.move(to: p(x, y - h)); eyes.addLine(to: p(x, y + h + 0.0005))
            } else {
                let k = 1 - open / 0.2, w = 0.080 * k + 0.0005, b = 0.030 * k
                eyes.move(to: p(x - w, y + b * 0.4)); eyes.addQuadCurve(to: p(x + w, y + b * 0.4), control: p(x, y - b * 1.9))
            }
        }
        g.stroke(eyes, with: ink, style: round)

        // Mouth. One curve; when it opens, a second one drops away from it.
        let c = l.mouth * (1 - 0.85 * l.think), m = l.open, flat = 1 - ease(0.1, 0.4, abs(c))
        let mx = dx * 0.8 + 0.07 * l.think, my = -0.135 + dy * 0.75 - 0.060 * ease(0.1, 0.8, -c) - 0.050 * l.wide * m - 0.03 * m
        let M = (0.150 + 0.150 * min(1, abs(c))) * (1 - 0.62 * m * flat) * (1 - 0.30 * l.think), D = 0.36 * c
        let ends = my + D / 2, low = ends - D * 1.3 - m * (0.05 + 0.075 * flat), top = ends - D * 1.3 + m * (D * 1.3 * 0.93 + 0.125 * flat)
        var mouth = Path()
        mouth.move(to: p(mx - M, ends)); mouth.addCurve(to: p(mx + M, ends), control1: p(mx - M * 0.88, low), control2: p(mx + M * 0.88, low))
        if m > 0.02 {
            mouth.addCurve(to: p(mx - M, ends), control1: p(mx + M * 0.88, top), control2: p(mx - M * 0.88, top)); mouth.closeSubpath()
            var f = g; f.opacity = ease(0.2, 0.45, c); f.fill(mouth, with: ink)
        }
        g.stroke(mouth, with: ink, style: round)

        // Three dots while he thinks.
        if l.think > 0.05 {
            for i in 0..<3 {
                let k = Double(i), r = 0.040 * l.think * (0.62 + 0.5 * (0.5 + 0.5 * sin(l.time * 5 - k * 1.1))) * min(weight, 1.2), at = p(0.285 + k * 0.100 + dx * 0.5, 0.405 + k * 0.026)
                g.fill(Path(ellipseIn: CGRect(x: at.x - r, y: at.y - r, width: r * 2, height: r * 2)), with: ink)
            }
        }
        if l.sleep > 0 {
            for (i, (x, y, z)) in [(0.38, 0.33, 0.058), (0.52, 0.47, 0.042)].enumerated() {
                let up = 0.018 * sin(l.time * 1.4 - Double(i)), n = p(x, y + up)
                var zed = Path(); zed.move(to: CGPoint(x: n.x - z, y: n.y - z)); zed.addLine(to: CGPoint(x: n.x + z, y: n.y - z)); zed.addLine(to: CGPoint(x: n.x - z, y: n.y + z)); zed.addLine(to: CGPoint(x: n.x + z, y: n.y + z))
                g.stroke(zed, with: ink, style: StrokeStyle(lineWidth: z * 0.62, lineCap: .round, lineJoin: .round))
            }
        }

        if l.shades > 0.01 {        // sunglasses slide down from above
            let y = 0.185 + dy + (1 - l.shades) * 0.6
            var f = g; f.opacity = min(1, l.shades * 1.6)
            for side in [-1.0, 1.0] {
                let x = side * 0.158 + dx, w = 0.150
                var lens = Path(); lens.move(to: p(x - w, y + 0.085)); lens.addLine(to: p(x + w, y + 0.085)); lens.addQuadCurve(to: p(x, y - 0.135), control: p(x + w, y - 0.135)); lens.addQuadCurve(to: p(x - w, y + 0.085), control: p(x - w, y - 0.135)); lens.closeSubpath()
                f.fill(lens, with: ink); f.stroke(lens, with: ink, style: StrokeStyle(lineWidth: 0.05, lineJoin: .round))
            }
        } else if extra == .glasses {
            let thin = StrokeStyle(lineWidth: 0.040 * weight, lineCap: .round)
            for side in [-1.0, 1.0] { g.stroke(Path(ellipseIn: CGRect(x: side * 0.172 + dx - 0.145, y: -(0.185 + dy) - 0.160, width: 0.290, height: 0.320)), with: ink, style: thin) }
            var bridge = Path(); bridge.move(to: p(dx - 0.030, 0.205 + dy)); bridge.addQuadCurve(to: p(dx + 0.030, 0.205 + dy), control: p(dx, 0.232 + dy)); g.stroke(bridge, with: ink, style: thin)
        }
        if extra == .brows {
            var brows = Path(); let lift = 0.040 * l.wide + 0.020 * l.think, slant = 0.030 * max(0, -c)
            for side in [-1.0, 1.0] { let x = side * 0.150 + dx, y = 0.435 + dy + lift; brows.move(to: p(x - 0.060, y + side * slant - 0.006)); brows.addQuadCurve(to: p(x + 0.060, y - side * slant - 0.006), control: p(x, y + 0.030)) }
            g.stroke(brows, with: ink, style: StrokeStyle(lineWidth: W * 0.62, lineCap: .round))
        }
        if extra == .freckles {
            for side in [-1.0, 1.0] { for (a, b) in [(0.300, 0.055), (0.355, 0.020), (0.365, 0.082)] { let n = p(side * a + dx * 0.8, b + dy * 0.8), r = 0.016 * weight; g.fill(Path(ellipseIn: CGRect(x: n.x - r, y: n.y - r, width: r * 2, height: r * 2)), with: ink) } }
        }
    }
}

/// Marvin, moving.
struct MarvinView: View {
    var brain: Marvin
    var color: Color
    var weight = 1.0
    var paused = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        let s = Style.shared
        TimelineView(.animation(minimumInterval: 1 / 60, paused: paused)) { tl in
            let look = brain.look(at: tl.date, still: reduce)
            ZStack {
                Canvas { g, size in Pen.cheeks(g, size, look, always: s.extra == .cheeks) }
                color.mask { Canvas { g, size in Pen.lines(g, size, look, weight: weight * s.line, extra: s.extra) } }
            }
        }
    }
}

/// Marvin, holding still. For cards, buttons and lists.
struct MarvinStill: View {
    var look = Look()
    var weight = 1.0
    var body: some View {
        let s = Style.shared
        Rectangle().fill(.foreground).mask { Canvas { g, size in Pen.lines(g, size, look, weight: weight * s.line, extra: s.extra) } }
            .background { Canvas { g, size in Pen.cheeks(g, size, look, always: s.extra == .cheeks) } }
            .accessibilityHidden(true)
    }
}
