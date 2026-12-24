import SwiftUI

/// Waits on the main thread's own clock. Every open web page keeps one of the system's few background threads waiting on Screen Time
/// for a moment, and with many tabs an ordinary sleep could be left waiting behind them.
@MainActor func pause(_ seconds: Double) async {
    await withCheckedContinuation { c in DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { c.resume() } }
}

/// A repeatable stream of small random numbers.
struct Chance {
    var s: UInt64
    init(_ seed: some BinaryInteger) { s = UInt64(truncatingIfNeeded: seed) &* 0x9E3779B97F4A7C15 | 1 }
    mutating func next() -> Double { s ^= s << 13; s ^= s >> 7; s ^= s << 17; return Double(s >> 11) / Double(1 << 53) }
    mutating func next(_ a: Double, _ b: Double) -> Double { a + (b - a) * next() }
}

/// The soft torn edge of handmade paper.
struct DeckleEdge: Shape {
    var seed = 1
    var rough: CGFloat = 2.2
    var edges: Edge.Set = .all
    func path(in r: CGRect) -> Path {
        var c = Chance(seed), p = Path(), points: [CGPoint] = []
        func run(_ from: CGPoint, _ to: CGPoint, _ out: CGVector, _ on: Bool) {
            let length = hypot(to.x - from.x, to.y - from.y), n = max(2, Int(length / 7))
            var slow = 0.0
            for i in 0..<n {
                let t = CGFloat(i) / CGFloat(n)
                slow = slow * 0.82 + c.next(-1, 1) * 0.5
                let d = on ? -rough * (0.7 + CGFloat(slow) * 0.55 + CGFloat(c.next(-0.35, 0.35))) : 0
                points.append(CGPoint(x: from.x + (to.x - from.x) * t + out.dx * d, y: from.y + (to.y - from.y) * t + out.dy * d))
            }
        }
        run(CGPoint(x: r.minX, y: r.minY), CGPoint(x: r.maxX, y: r.minY), CGVector(dx: 0, dy: -1), edges.contains(.top))
        run(CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY), CGVector(dx: 1, dy: 0), edges.contains(.trailing))
        run(CGPoint(x: r.maxX, y: r.maxY), CGPoint(x: r.minX, y: r.maxY), CGVector(dx: 0, dy: 1), edges.contains(.bottom))
        run(CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.minX, y: r.minY), CGVector(dx: -1, dy: 0), edges.contains(.leading))
        guard points.count > 2 else { return Path(r) }
        func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        p.move(to: mid(points[points.count - 1], points[0]))
        for i in points.indices { p.addQuadCurve(to: mid(points[i], points[(i + 1) % points.count]), control: points[i]) }
        p.closeSubpath()
        return p
    }
}

/// A postage stamp, perforations and all.
struct StampEdge: Shape {
    var hole: CGFloat = 5.4
    func path(in r: CGRect) -> Path {
        var p = Path()
        let nx = max(3, Int((r.width / (hole * 1.75)).rounded())), ny = max(3, Int((r.height / (hole * 1.75)).rounded()))
        let gx = r.width / CGFloat(nx), gy = r.height / CGFloat(ny), k = hole / 2
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        for i in 0..<nx { p.addArc(center: CGPoint(x: r.minX + gx * (CGFloat(i) + 0.5), y: r.minY), radius: k, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true) }
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
        for i in 0..<ny { p.addArc(center: CGPoint(x: r.maxX, y: r.minY + gy * (CGFloat(i) + 0.5)), radius: k, startAngle: .degrees(270), endAngle: .degrees(90), clockwise: true) }
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        for i in 0..<nx { p.addArc(center: CGPoint(x: r.maxX - gx * (CGFloat(i) + 0.5), y: r.maxY), radius: k, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: true) }
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        for i in 0..<ny { p.addArc(center: CGPoint(x: r.minX, y: r.maxY - gy * (CGFloat(i) + 0.5)), radius: k, startAngle: .degrees(90), endAngle: .degrees(270), clockwise: true) }
        p.closeSubpath()
        return p
    }
}

/// Bare paper with its tooth.
struct Sheet: View {
    var color: Color
    var dark = false
    private static let tooth: UIImage? = {
        // The same grain the shaders use, as grey that can be laid over any colour.
        guard let url = Bundle.main.url(forResource: "paper", withExtension: "png"), let i = CIImage(contentsOf: url) else { return nil }
        let red = CIVector(x: 0.62, y: 0, z: 0, w: 0)
        let g = i.applyingFilter("CIColorMatrix", parameters: ["inputRVector": red, "inputGVector": red, "inputBVector": red, "inputBiasVector": CIVector(x: 0.19, y: 0.19, z: 0.19, w: 0)])
        guard let c = CIContext(options: [.workingColorSpace: NSNull(), .outputColorSpace: NSNull()]).createCGImage(g, from: i.extent) else { return nil }
        return UIImage(cgImage: c, scale: 2, orientation: .up)
    }()
    var body: some View {
        color.overlay { if let t = Self.tooth { Image(uiImage: t).resizable(resizingMode: .tile).blendMode(dark ? .softLight : .softLight).opacity(dark ? 0.55 : 0.75) } }
            .compositingGroup()
            .accessibilityHidden(true)
    }
}

extension View {
    /// Lays the view on a torn sheet of the current paper.
    func onSheet(_ paper: Paper, seed: Int = 1, rough: CGFloat = 2.2, edges: Edge.Set = .all, lift: CGFloat = 10) -> some View {
        background {
            let edge = DeckleEdge(seed: seed, rough: rough, edges: edges)
            Sheet(color: paper.sheet, dark: paper.dark).clipShape(edge)
                .overlay { edge.stroke(Color.white.opacity(paper.dark ? 0.10 : 0.65), lineWidth: 0.8) }          // loose fibres catch the light
                .shadow(color: .black.opacity(0.22), radius: lift * 0.12, y: lift * 0.08)
                .shadow(color: .black.opacity(paper.dark ? 0.45 : 0.20), radius: lift, y: lift * 0.6)
        }
    }
    /// Glass over a web page: tinted enough to stay readable on anything.
    func pageGlass<S: Shape>(_ shape: S, solid: Double = 0.30) -> some View { glassEffect(.regular.tint(Color(uiColor: .systemBackground).opacity(solid)).interactive(), in: shape) }
    /// Slides in from below, one after another.
    func arrive(_ order: Int, _ on: Bool) -> some View {
        opacity(on ? 1 : 0).offset(y: on ? 0 : 22).rotationEffect(.degrees(on ? 0 : 1.5), anchor: .bottomLeading)
            .animation(.spring(duration: 0.65, bounce: 0.28).delay(Double(min(order, 12)) * 0.045), value: on)
    }
}

struct Squeeze: ButtonStyle {
    var amount = 0.93
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? amount : 1).animation(.spring(duration: 0.28, bounce: 0.45), value: configuration.isPressed)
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
                    // Sheets in a pile, with how many.
                    ZStack {
                        RoundedRectangle(cornerRadius: 5.5, style: .continuous).strokeBorder(lineWidth: 1.7).frame(width: 21, height: 25).offset(x: 2.6, y: -2.4)
                            .mask { Rectangle().overlay { RoundedRectangle(cornerRadius: 6.5, style: .continuous).frame(width: 24, height: 28).offset(x: -1.8, y: 1.8).blendMode(.destinationOut) }.compositingGroup() }
                        RoundedRectangle(cornerRadius: 5.5, style: .continuous).strokeBorder(lineWidth: 1.7).frame(width: 21, height: 25).offset(x: -1.8, y: 1.8)
                        Text(count > 99 ? "∞" : "\(count)").font(.system(size: count > 9 ? 10.5 : 12.5, weight: .bold, design: .rounded)).monospacedDigit().contentTransition(.numericText(value: Double(count))).offset(x: -1.8, y: 1.8)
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

/// The main button on a sheet of paper: inked, slightly uneven, like block printing.
struct InkButton: ButtonStyle {
    var paper: Paper
    var wide = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.title(19)).foregroundStyle(paper.onSpot).lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 28).frame(height: 56).frame(maxWidth: wide ? .infinity : nil)
            .background { DeckleEdge(seed: 5, rough: 1.4).fill(paper.spot).shadow(color: .black.opacity(configuration.isPressed ? 0.1 : 0.25), radius: configuration.isPressed ? 2 : 7, y: configuration.isPressed ? 1 : 4) }
            .scaleEffect(configuration.isPressed ? 0.96 : 1).animation(.spring(duration: 0.25, bounce: 0.4), value: configuration.isPressed)
    }
}

/// A site's icon, or its first letter until the icon arrives.
struct SiteIcon: View {
    var url: URL?
    var size: CGFloat = 28
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.24, style: .continuous)
        Group {
            if let i = Icons.shared.icon(url) {
                Image(uiImage: i).resizable().interpolation(.high).scaledToFill().frame(width: size, height: size).background(.white).clipShape(shape)
            } else {
                let name = Address.siteName(url), k = Look.shared.paper.inks, n = name.unicodeScalars.reduce(3) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }
                let ink = [k[1], k[2], k[4], Look.shared.paper.accent][n % 4]
                Text(name.prefix(1).uppercased()).font(.title(size * 0.56)).foregroundStyle(ink.brightness > 0.6 ? Color(hex: 0x16181D) : .white)
                    .frame(width: size, height: size).background(shape.fill(Color(hex: ink)))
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
