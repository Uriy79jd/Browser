import SwiftUI
import WebKit

/// A web page, or why it isn't here.
struct PageView: View {
    var tab: WebTab
    var safe: UIEdgeInsets
    var collapsed: Bool
    @State private var window = Room.window.size
    private var room: Room { Room(full: window, safe: safe) }
    var body: some View {
        ZStack(alignment: .top) {
            WebHost(tab: tab, insets: UIEdgeInsets(top: safe.top, left: room.left, bottom: max(safe.bottom - 8, 10) + 66, right: room.right))
            // The strip under the clock, in the page's own colour.
            edge.frame(height: safe.top).allowsHitTesting(false)
            if room.sided { edge.frame(width: room.column).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: room.trailing ? .trailing : .leading).allowsHitTesting(false) }
            IslandDrop(pull: tab.pull, busy: tab.refreshing, top: safe.top).offset(x: (room.left - room.right) / 2)
            if let f = tab.failure { FailureView(tab: tab, failure: f, safe: safe).transition(.opacity) }
        }
        .animation(.easeInOut(duration: 0.3), value: tab.failure)
    }
    private var edge: Color { tab.isPrivate ? Style.shared.pane : tab.edge.map { Color($0) } ?? (tab.light ? .white : Color(0x121212)) }
}

struct WebHost: UIViewRepresentable {
    var tab: WebTab
    var insets: UIEdgeInsets
    func makeUIView(context: Context) -> UIView {
        let box = UIView(); box.backgroundColor = .clear
        let w = tab.wake()
        w.frame = box.bounds; w.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        box.addSubview(w)
        return box
    }
    func updateUIView(_ box: UIView, context: Context) {
        if tab.web?.superview !== box { let w = tab.wake(); w.frame = box.bounds; w.autoresizingMask = [.flexibleWidth, .flexibleHeight]; box.addSubview(w) }
        tab.setInsets(insets)
    }
}

/// Pull a page down and a drop of black swells out of the Dynamic Island, breaks free, and spins while the page loads again. Then it slips back in.
struct IslandDrop: View {
    var pull: Double, busy: Bool, top: CGFloat
    var body: some View {
        Drop(k: busy ? 1 : min(max(pull, 0), 1), spin: busy, ready: busy || pull >= 1, top: top, light: Color(Style.shared.light))
            .animation(busy || pull <= 0 ? .spring(duration: 0.6, bounce: 0.34) : .interactiveSpring(duration: 0.16), value: busy ? 1 : min(max(pull, 0), 1))
            .frame(width: 260, height: top + 130).allowsHitTesting(false).accessibilityHidden(true)
    }
    private struct Drop: View, Animatable {
        var k: Double, spin: Bool, ready: Bool, top: CGFloat, light: Color
        var animatableData: Double { get { k } set { k = newValue } }
        var body: some View {
            TimelineView(.animation(minimumInterval: 1 / 60, paused: !spin)) { tl in
                ZStack {
                    Canvas { g, s in
                        guard k > 0.012 else { return }
                        // Blurred together and then sharpened, two shapes near each other join like liquid.
                        g.addFilter(.alphaThreshold(min: 0.5, color: .black)); g.addFilter(.blur(radius: 8))
                        g.drawLayer { l in
                            let y = island, w = 121 + 5 * sin(min(k, 1) * .pi)
                            l.fill(Path(roundedRect: CGRect(x: s.width / 2 - w / 2, y: y - 18, width: w, height: 36), cornerRadius: 18, style: .continuous), with: .color(.black))
                            let r = radius + 1.5, c = CGPoint(x: s.width / 2, y: drop)
                            l.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r * (1 + stretch), width: r * 2, height: r * 2 * (1 + stretch))), with: .color(.black))
                        }
                    }
                    Canvas { g, s in
                        guard k > 0.25 else { return }
                        let t = tl.date.timeIntervalSinceReferenceDate, c = CGPoint(x: s.width / 2, y: drop), show = min(1, (k - 0.25) / 0.35)
                        for i in 0..<8 {
                            let n = Double(i) / 8, a = n * 2 * Double.pi - Double.pi / 2, lit = ready ? 1 : max(0, min(1, (k - 0.25) / 0.75 * 8 - Double(i)))
                            var size = 1.7, glow = 0.25 + 0.75 * lit
                            if spin { let near = 0.5 + 0.5 * cos(a - t * 6.5); size = 1.2 + 1.5 * near * near; glow = 0.30 + 0.70 * near }
                            let q = CGPoint(x: c.x + cos(a) * 10.5 * show, y: c.y + sin(a) * 10.5 * show)
                            g.fill(Path(ellipseIn: CGRect(x: q.x - size, y: q.y - size, width: size * 2, height: size * 2)), with: .color(light.opacity(glow * show)))
                        }
                    }
                }
            }
        }
        /// The middle of the island. Phones without one get the drop from the top edge.
        private var island: CGFloat { top > 50 ? top - 29.5 : -22 }
        private var drop: CGFloat { island + CGFloat(k) * (top > 50 ? 66 : 78) }
        private var radius: CGFloat { 9 + 13 * CGFloat(min(k, 1.08)) }
        private var stretch: CGFloat { 0.16 * sin(CGFloat(min(max(k, 0), 1)) * .pi) }
    }
}

struct FailureView: View {
    var tab: WebTab
    var failure: WebTab.Failure
    var safe: UIEdgeInsets
    var body: some View {
        let s = Style.shared
        ZStack {
            SkyView(world: s.world)
            VStack(spacing: 14) {
                Text(failure.title).display(32, .semibold).multilineTextAlignment(.center)
                Text(failure.detail).label(17).foregroundStyle(s.soft).multilineTextAlignment(.center)
                HStack(spacing: 12) {
                    Button { Sounds.shared.tap(); tab.reload() } label: { Text("Try again").label(17, .semibold).foregroundStyle(s.onAccent).padding(.horizontal, 26).frame(height: 52).background(s.accent, in: .capsule) }.buttonStyle(Press())
                    if let u = tab.url {
                        Button { Browser.shared.go(s.engine.url(Address.display(u))) } label: { Text("Search instead").label(17, .semibold).padding(.horizontal, 22).frame(height: 52).glass(.capsule) }.buttonStyle(Press())
                    }
                }
                .padding(.top, 10)
            }
            .padding(.horizontal, 34).padding(.top, Room.window.height * 0.30).shadow(color: s.world.dark ? .black.opacity(0.45) : .clear, radius: 8)
        }
        .foregroundStyle(s.ink)
    }
}
