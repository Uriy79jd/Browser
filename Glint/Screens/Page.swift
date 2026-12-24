import SwiftUI
import WebKit

/// A web page, or why it isn't here.
struct PageView: View {
    var tab: Tab
    var pane: Pane
    var safe: UIEdgeInsets
    var full: CGSize
    var body: some View {
        ZStack(alignment: .top) {
            WebHost(tab: tab, insets: UIEdgeInsets(top: safe.top, left: 0, bottom: max(safe.bottom - 8, 14) + 56, right: 0))
            // The page fades out beneath the clock.
            LinearGradient(colors: [edge, edge.opacity(0)], startPoint: UnitPoint(x: 0.5, y: matches ? 0.7 : 0.94), endPoint: .bottom).frame(height: safe.top + (matches ? 6 : 2)).allowsHitTesting(false)
            PullBead(pull: tab.pull, pane: pane).padding(.top, safe.top - 6)
            if let f = tab.failure { FailureView(tab: tab, failure: f, pane: pane).transition(.opacity) }
        }
        .frame(width: full.width, height: full.height)
        .animation(.easeInOut(duration: 0.3), value: tab.failure)
    }
    /// Whether the clock, light or dark with the glass, can be read on the page's own colour.
    private var matches: Bool { tab.lightPage != pane.dark }
    private var edge: Color { matches ? Color(hex: tab.tint ?? tab.ground) : pane.ground }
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

/// Pull a page down and a bead of glass comes with it; let go once the light closes round it to reload.
struct PullBead: View {
    var pull: Double
    var pane: Pane
    var body: some View {
        let p = min(pull, 1.4), full = p >= 1
        Image(systemName: "arrow.clockwise").font(.system(size: 17, weight: .semibold)).foregroundStyle(.primary).rotationEffect(.degrees(p * 300 - 60))
            .frame(width: 46, height: 46)
            .overlay { Circle().inset(by: 2).trim(from: 0, to: min(1, p)).stroke(AngularGradient(colors: Spectrum.colors + [Spectrum.colors[0]], center: .center), style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90)) }
            .pageGlass(.circle, solid: 0.5)
            .scaleEffect(p < 0.05 ? 0.01 : 0.4 + min(1, p) * 0.6 + (full ? 0.08 : 0)).opacity(min(1, p * 2.4))
            .offset(y: -34 + p * 74)
            .animation(.spring(duration: 0.3, bounce: 0.5), value: full)
            .frame(height: 130, alignment: .top).allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// When a page can't come: its address on a pane that has cracked.
struct FailureView: View {
    var tab: Tab
    var failure: Tab.Failure
    var pane: Pane
    @State private var cracked = false
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        ZStack {
            Wall(pane: pane)
            VStack(spacing: 14) {
                Text(tab.host.isEmpty ? "somewhere" : tab.host).font(.plain(18, .semibold)).lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, 26)
                    .frame(maxWidth: 280).frame(height: 104)
                    .glassEffect(.regular.tint(pane.ground.opacity(0.3)), in: shape)
                    .overlay {
                        ZStack {
                            Crack(seed: tab.host.count + 3).trim(from: 0, to: cracked ? 1 : 0).stroke(Spectrum.across, lineWidth: 2.4).blur(radius: 1.6).opacity(0.8)
                            Crack(seed: tab.host.count + 3).trim(from: 0, to: cracked ? 1 : 0).stroke(pane.dark ? Color.white.opacity(0.9) : pane.words.opacity(0.55), style: StrokeStyle(lineWidth: 0.9, lineJoin: .round))
                        }.clipShape(shape)
                    }
                    .padding(.bottom, 16)
                Text(failure.title).font(.title(28)).multilineTextAlignment(.center)
                Text(failure.detail).font(.plain(17)).foregroundStyle(pane.quiet).multilineTextAlignment(.center)
                Button("Try again") { Sounds.shared.tap(); tab.reload() }.buttonStyle(TintedGlass(pane: pane)).padding(.top, 14)
                if !failure.unsafe, let u = tab.url {
                    Button("Search for \(Address.siteName(u)) instead") { Browser.shared.go(Look.shared.engine.url(Address.siteName(u), custom: Look.shared.customEngine)) }.font(.plain(16, .medium)).foregroundStyle(pane.quiet).frame(height: 44)
                }
            }
            .padding(.horizontal, 34).padding(.bottom, 50)
        }
        .foregroundStyle(pane.words)
        .onAppear { withAnimation(.easeOut(duration: 0.30).delay(0.35)) { cracked = true }; Task { try? await Task.sleep(for: .seconds(0.34)); Sounds.shared.tear(); Touch.shared.thud() } }
    }
}
