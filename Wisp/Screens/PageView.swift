import SwiftUI
import WebKit

/// A web page, or why it isn't here.
struct PageView: View {
    var tab: WebTab
    var safe: UIEdgeInsets
    var collapsed: Bool
    var body: some View {
        ZStack(alignment: .top) {
            WebHost(tab: tab, insets: UIEdgeInsets(top: safe.top, left: 0, bottom: max(safe.bottom - 8, 10) + 66, right: 0))
            // The strip under the clock, in the page's own colour.
            edge.frame(height: safe.top).allowsHitTesting(false)
            PullLight(pull: tab.pull, busy: tab.refreshing).padding(.top, safe.top + 14)
            if let f = tab.failure { FailureView(tab: tab, failure: f, safe: safe).transition(.opacity) }
        }
        .animation(.easeInOut(duration: 0.3), value: tab.failure)
    }
    private var edge: Color { tab.edge.map { Color($0) } ?? (tab.light ? .white : Color(0x121212)) }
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

/// Dots of light that gather into an arc as you pull the page down.
struct PullLight: View {
    var pull: Double
    var busy = false            // the page is loading again: the lights go round
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 60, paused: !busy)) { tl in ring(busy ? max(pull, 1) : pull, busy ? tl.date.timeIntervalSinceReferenceDate * 5 : 0) }
            .opacity(busy ? 1 : pull > 0.05 ? min(1, pull * 1.6) : 0)
            .offset(y: busy ? 6 : min(pull, 1.6) * 26 - 20)
            .animation(.spring(duration: 0.4, bounce: 0.25), value: busy)
            .allowsHitTesting(false).accessibilityHidden(true)
    }
    private func ring(_ pull: Double, _ turn: Double) -> some View {
        let on = min(pull, 1)
        return Canvas { g, s in
            let c = CGPoint(x: s.width / 2, y: s.height / 2)
            for i in 0..<12 {
                let k = Double(i) / 12, lit = max(0, min(1, on * 12 - Double(i)))
                guard lit > 0 else { continue }
                let a: Double = k * 2 * Double.pi - Double.pi / 2 + min(pull, 2) * 0.8, r: Double = 15 + (1 - lit) * 12
                var d: Double = pull >= 1 ? 3.4 : 2.4 * lit
                if turn > 0 { let near = 0.5 + 0.5 * cos(a - turn); d = 1.4 + 2.6 * near * near }
                let p = CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r)
                g.fill(Path(ellipseIn: CGRect(x: p.x - d * 2.4, y: p.y - d * 2.4, width: d * 4.8, height: d * 4.8)), with: .color(Style.shared.accent.opacity(0.22 * lit)))
                g.fill(Path(ellipseIn: CGRect(x: p.x - d, y: p.y - d, width: d * 2, height: d * 2)), with: .color(Style.shared.accent.opacity(lit)))
            }
        }
        .frame(width: 64, height: 64)
        .background(.regularMaterial, in: .circle)
        .scaleEffect(pull >= 1 ? 1.12 : 0.7 + 0.3 * on)
        .animation(.spring(duration: 0.3, bounce: 0.5), value: pull >= 1)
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
            .padding(.horizontal, 34).padding(.bottom, 60).shadow(color: s.world.dark ? .black.opacity(0.45) : .clear, radius: 8)
        }
        .foregroundStyle(s.ink)
    }
}
