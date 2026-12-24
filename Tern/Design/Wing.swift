import SwiftUI

/// Draws a bird's open wing as four overlapping rows of feathers.
/// It is still unless `spread` changes, so a resting screen costs nothing to keep up.
struct Wing: View, Animatable {
    let bird: Bird
    /// 1 is open and at rest. 0 is folded away above the top edge.
    var spread: Double = 1
    var dimmed = false

    var animatableData: Double {
        get { spread }
        set { spread = newValue }
    }

    var body: some View {
        Canvas { context, size in
            Self.draw(bird, in: &context, size: size, spread: spread)
            if dimmed { context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.black.opacity(0.16))) }
        }
        .accessibilityHidden(true)
    }

    private static let count = 13

    static func draw(_ bird: Bird, in context: inout GraphicsContext, size: CGSize, spread: Double) {
        guard size.width > 1, size.height > 1, spread > 0.001 else { return }
        let width = Double(size.width), unit = min(width, Double(size.height) * 0.62)
        let across = max(width, unit)
        // On a wide screen the feathers broaden too, so the rows stay closed.
        let broad = unit + (across - unit) * 0.85
        let side: Double = bird.mirrored ? -1 : 1
        let shade = Color(hex: bird.shade)

        for (depth, row) in bird.rows.enumerated() {
            for i in 0..<count {
                let t = Double(i) / Double(count - 1)
                // Feathers open one after another, from the shoulder out.
                let open: Double = min(1, max(0, spread * 1.45 - t * 0.35 - Double(3 - depth) * 0.03))
                let away: Double = (1 - open) * (0.35 + row.length * 0.62)
                let x: Double = 0.66 - 1.18 * t
                let y: Double = -0.30 + 0.14 * t + 0.05 * sin(Double.pi * t) - away
                let base = CGPoint(x: width / 2 + side * x * across, y: unit * y)
                var angle: Double = 90 + (52 * t - 20) * (0.35 + 0.65 * open)
                if bird.mirrored { angle = 180 - angle }
                let length: Double = unit * row.length * (row.near + (1 - row.near) * pow(t, 1.2))
                let feather = Feather(base: base, angle: angle * .pi / 180, length: length, width: broad * row.width, bend: side * 0.13)

                for (drop, alpha) in [(0.030, 0.08), (0.010, 0.14)] {
                    context.fill(feather.outline.offsetBy(dx: 0, dy: unit * drop), with: .color(shade.opacity(min(0.6, alpha * bird.depth))))
                }
                let stops = row.inks[i % row.inks.count].map { Gradient.Stop(color: Color(hex: $0.hex), location: $0.at) }
                context.fill(feather.outline, with: .linearGradient(Gradient(stops: stops), startPoint: base, endPoint: feather.tip))
                context.stroke(feather.shaft, with: .color(shade.opacity(0.13)), lineWidth: unit * 0.0035)
                context.stroke(feather.outline, with: .color(.white.opacity(bird.rim)), lineWidth: unit * 0.0022)
            }
        }
    }

    private struct Feather {
        var outline = Path(), shaft = Path(), tip = CGPoint.zero

        init(base: CGPoint, angle: Double, length: Double, width: Double, bend: Double) {
            let steps = 22
            let dx = cos(angle), dy = sin(angle)
            var near: [CGPoint] = [], far: [CGPoint] = [], middle: [CGPoint] = []
            for i in 0...steps {
                let s = 1 - pow(1 - Double(i) / Double(steps), 1.7)
                let along: Double = length * s, aside: Double = bend * length * s * s
                let x: Double = Double(base.x) + dx * along - dy * aside
                let y: Double = Double(base.y) + dy * along + dx * aside
                let round: Double = s > 0.7 ? sqrt(max(0, 1 - pow((s - 0.7) / 0.3, 2.3))) : 1
                let half: Double = width * (0.62 + 0.38 * min(1, s / 0.7)) * round
                let turn: Double = 2 * bend * s
                let tx: Double = dx - dy * turn, ty: Double = dy + dx * turn
                let m = sqrt(tx * tx + ty * ty), nx = -ty / m, ny = tx / m
                near.append(CGPoint(x: x + nx * half * 1.15, y: y + ny * half * 1.15))
                far.append(CGPoint(x: x - nx * half * 0.7, y: y - ny * half * 0.7))
                middle.append(CGPoint(x: x, y: y))
            }
            outline.addLines(near + far.reversed())
            outline.closeSubpath()
            shaft.addLines(Array(middle.dropLast(4)))
            tip = middle[steps]
        }
    }
}

/// The open sky behind a wing: one quiet gradient.
struct Sky: View {
    @Environment(\.look) private var look
    var body: some View {
        LinearGradient(colors: [look.sky.0, look.sky.1], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
    }
}

/// Sky and wing together, for places that show the theme standing still.
struct Plumage: View {
    let bird: Bird
    var night: Bool
    var spread: Double = 1
    var body: some View {
        let look = Look(bird: bird, night: night)
        ZStack {
            LinearGradient(colors: [look.sky.0, look.sky.1], startPoint: .top, endPoint: .bottom)
            Wing(bird: bird, spread: spread, dimmed: night)
        }
    }
}
