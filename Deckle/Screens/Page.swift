import SwiftUI
import WebKit

/// A web page, or why it isn't here.
struct PageView: View {
    var tab: Tab
    var paper: Paper
    var safe: UIEdgeInsets
    var full: CGSize
    var body: some View {
        ZStack(alignment: .top) {
            WebHost(tab: tab, insets: UIEdgeInsets(top: safe.top, left: 0, bottom: max(safe.bottom - 8, 14) + 56, right: 0))
            // The page fades out beneath the clock.
            LinearGradient(colors: [edge, edge.opacity(0)], startPoint: UnitPoint(x: 0.5, y: matches ? 0.7 : 0.94), endPoint: .bottom).frame(height: safe.top + (matches ? 6 : 2)).allowsHitTesting(false)
            PullDrop(pull: tab.pull, paper: paper).padding(.top, safe.top - 6)
            if let f = tab.failure { FailureView(tab: tab, failure: f, paper: paper).transition(.opacity) }
        }
        .frame(width: full.width, height: full.height)
        .animation(.easeInOut(duration: 0.3), value: tab.failure)
    }
    /// Whether the clock, light or dark with the paper, can be read on the page's own colour.
    private var matches: Bool { tab.lightPage != paper.dark }
    private var edge: Color { matches ? Color(hex: tab.tint ?? tab.ground) : paper.sheet }
}

struct WebHost: UIViewRepresentable {
    var tab: Tab
    var insets: UIEdgeInsets
    func makeUIView(context: Context) -> UIView { let box = UIView(); box.backgroundColor = .systemBackground; place(box); return box }
    func updateUIView(_ box: UIView, context: Context) { place(box) }
    private func place(_ box: UIView) {
        let w = tab.wake()
        if w.superview !== box { w.frame = box.bounds; w.autoresizingMask = [.flexibleWidth, .flexibleHeight]; box.addSubview(w) }
        tab.setInsets(insets)
    }
}

/// Pull a page down and a drop of ink swells from the top edge; let go once it falls to reload.
struct PullDrop: View, Animatable {
    var pull: Double
    var paper: Paper
    var body: some View {
        Canvas { g, s in
            let p = min(pull, 1.5), x = s.width / 2
            guard p > 0.04 else { return }
            let r = 5 + min(p, 1) * 10, y = 4 + p * 58, neck = max(0, 1 - p) * 11 + 0.6
            var d = Path()
            if p < 1 {
                // Still hanging: a wide shoulder at the top, a neck, and the drop.
                let w = 16 + p * 20
                d.move(to: CGPoint(x: x - w, y: -2))
                d.addCurve(to: CGPoint(x: x - neck, y: y * 0.42), control1: CGPoint(x: x - w * 0.45, y: -1), control2: CGPoint(x: x - neck, y: y * 0.16))
                d.addCurve(to: CGPoint(x: x - r, y: y), control1: CGPoint(x: x - neck, y: y * 0.66), control2: CGPoint(x: x - r, y: y - r * 0.9))
                d.addArc(center: CGPoint(x: x, y: y), radius: r, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: true)
                d.addCurve(to: CGPoint(x: x + neck, y: y * 0.42), control1: CGPoint(x: x + r, y: y - r * 0.9), control2: CGPoint(x: x + neck, y: y * 0.66))
                d.addCurve(to: CGPoint(x: x + w, y: -2), control1: CGPoint(x: x + neck, y: y * 0.16), control2: CGPoint(x: x + w * 0.45, y: -1))
                d.closeSubpath()
            } else { d.addEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }
            g.fill(d, with: .color(paper.dark ? paper.spot : Color(hex: paper.inks[1])))
            g.fill(Path(ellipseIn: CGRect(x: x - r * 0.5, y: y - r * 0.55, width: r * 0.42, height: r * 0.30)), with: .color(.white.opacity(0.55 * min(1, p))))
        }
        .frame(height: 130).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// When a page can't come: its address, crossed out by hand.
struct FailureView: View {
    var tab: Tab
    var failure: Tab.Failure
    var paper: Paper
    @State private var struck = false
    var body: some View {
        ZStack {
            Sheet(color: paper.sheet, dark: paper.dark)
            VStack(spacing: 18) {
                Text(tab.host.isEmpty ? "somewhere" : tab.host).font(.slant(24)).lineLimit(1).minimumScaleFactor(0.5)
                    .overlay { Scribble(seed: tab.host.count + 3).trim(from: 0, to: struck ? 1 : 0).stroke(paper.spot, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round)).padding(.horizontal, -12) }
                    .padding(.bottom, 10)
                Text(failure.title).font(.title(32)).multilineTextAlignment(.center)
                Text(failure.detail).font(.body(17)).foregroundStyle(paper.quiet).multilineTextAlignment(.center)
                Button("Try again") { Sounds.shared.tap(); tab.reload() }.buttonStyle(InkButton(paper: paper)).padding(.top, 12)
                if !failure.unsafe, let u = tab.url {
                    Button("Search for \(Address.siteName(u)) instead") { Browser.shared.go(Look.shared.engine.url(Address.siteName(u), custom: Look.shared.customEngine)) }.font(.plain(16, .medium)).foregroundStyle(paper.quiet).frame(height: 44)
                }
            }
            .padding(.horizontal, 34).padding(.bottom, 50)
        }
        .foregroundStyle(paper.words)
        .onAppear { withAnimation(.easeInOut(duration: 0.55).delay(0.35)) { struck = true }; Task { try? await Task.sleep(for: .seconds(0.4)); for _ in 0..<4 { Sounds.shared.key(); try? await Task.sleep(for: .seconds(0.12)) } } }
    }
}

/// Three quick strokes of a pen.
struct Scribble: Shape {
    var seed = 1
    func path(in r: CGRect) -> Path {
        var c = Chance(seed), p = Path()
        p.move(to: CGPoint(x: r.minX, y: r.midY + c.next(-2, 3)))
        for i in 1...4 {
            let x = i % 2 == 1 ? r.maxX - c.next(0, 8) : r.minX + c.next(0, 14)
            p.addQuadCurve(to: CGPoint(x: x, y: r.midY + c.next(-6, 6)), control: CGPoint(x: r.midX + c.next(-30, 30), y: r.midY + c.next(-11, 11)))
        }
        return p
    }
}
