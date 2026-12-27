import SwiftUI

/// Which theme is open, and the picture it grew out of.
@Observable @MainActor
final class ThemeWindow {
    static let shared = ThemeWindow()
    struct Open: Equatable { var id: String, among: [String], from: CGRect, corner: CGFloat }
    var open: Open?
}

/// Remembers where a picture is without redrawing anything as it scrolls past.
final class Whereabouts { var rect = CGRect.zero }

/// Opens a theme from its picture.
struct ThemeDoor<Content: View>: View {
    var id: String
    var among: [String]
    var corner: CGFloat
    @ViewBuilder var content: (Whereabouts) -> Content
    @State private var spot = Whereabouts()
    var body: some View {
        Button { Haptics.shared.soft(); ThemeWindow.shared.open = .init(id: id, among: among, from: spot.rect, corner: corner) } label: { content(spot) }.buttonStyle(Press())
    }
}
extension View {
    func whereabouts(_ s: Whereabouts) -> some View { onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { s.rect = $0 } }
    /// Lets themes open over this sheet.
    func themeStage() -> some View { modifier(StageFront()) }
}
private struct StageFront: ViewModifier {
    @State private var window = ThemeWindow.shared
    func body(content: Content) -> some View {
        content.accessibilityHidden(window.open != nil).allowsHitTesting(window.open == nil)
            .overlay { if let o = window.open { ThemeStage(open: o).id(o.id).transition(.identity) } }
            .interactiveDismissDisabled(window.open != nil).onDisappear { window.open = nil }
    }
}

/// One picture, all the way: it grows out of the shelf, becomes the page, and shrinks back to where it was. The shelf stays put behind it.
private struct ThemeStage: View {
    var open: ThemeWindow.Open
    @State private var grown = false
    @State private var landed = false          // the picture has arrived, so the page takes over from it
    @State private var at = ""
    @State private var pull = CGSize.zero
    private let motion = Animation.spring(duration: 0.42, bounce: 0.12)

    var body: some View { GeometryReader { o in stage(o.safeAreaInsets) } }
    private func stage(_ safe: EdgeInsets) -> some View {
        GeometryReader { g in
            let whole = g.frame(in: .global), k = 1 - min(0.22, hypot(pull.width, pull.height) / 1400), id = at.isEmpty ? open.id : at
            let home = CGRect(x: open.from.minX - whole.minX, y: open.from.minY - whole.minY, width: max(open.from.width, 1), height: max(open.from.height, 1))
            let full = CGRect(x: whole.width * (1 - k) / 2 + pull.width, y: whole.height * (1 - k) / 2 + pull.height, width: whole.width * k, height: whole.height * k), r = grown ? full : home
            ZStack(alignment: .topLeading) {
                Color.black.opacity(grown ? 0.28 * (1 - min(1, pull.height / 500)) : 0).contentShape(.rect)
                if !landed {
                    ZStack {
                        WorldPicture(world: .named(id), tall: true, wide: whole.width > whole.height * 1.15).frame(width: r.width, height: r.height).clipped()
                        WorldPicture(world: .named(id)).frame(width: r.width, height: r.height).clipped().opacity(grown ? 0 : 1)
                    }
                    .frame(width: r.width, height: r.height)
                    .clipShape(.rect(cornerRadius: grown ? 38 : open.corner, style: .continuous))
                    .opacity(!grown && id != open.id ? 0 : 1)        // a theme you swiped to has no picture here to go back to
                    .offset(x: r.minX, y: r.minY)
                } else {
                    ThemePage(start: open.id, among: open.among, at: Binding(get: { at }, set: { at = $0 }), safe: safe, close: close)
                        .clipShape(.rect(cornerRadius: pull == .zero ? 0 : 38, style: .continuous))
                        .scaleEffect(k).offset(pull)
                        .background(PullAway(moved: moved))
                }
            }
        }
        .ignoresSafeArea()
        .accessibilityAddTraits(.isModal).accessibilityAction(.escape) { close() }
        .onAppear {
            at = open.id
            withAnimation(motion) { grown = true } completion: { landed = true }
        }
    }

    /// Down closes it, and so does a swipe in from the left edge. Sideways still turns to the next theme.
    private func moved(_ g: Pull) {
        let t = g.translation(in: nil), now = g.location(in: nil), way = CGPoint(x: now.x - g.from.x, y: now.y - g.from.y), v = g.velocity(in: nil)
        Demo.say("PULL \(g.state.rawValue) t \(t) v \(v)")
        switch g.state {
        case .began, .changed: pull = CGSize(width: t.x * 0.7, height: max(0, t.y))
        case .ended where max(way.y, 0) + max(v.y, 0) * 0.12 > 95 || g.from.x < 40 && max(way.x, 0) + max(v.x, 0) * 0.12 > 120: close()        // counted from where the finger came down
        default: withAnimation(.spring(duration: 0.4, bounce: 0.2)) { pull = .zero }
        }
    }
    private func close() {
        guard landed else { return }
        landed = false; Haptics.shared.soft()
        Task {
            try? await Task.sleep(for: .milliseconds(16))        // the picture is back in the page's place before it moves
            withAnimation(.spring(duration: 0.38, bounce: 0.06)) { grown = false; pull = .zero } completion: { ThemeWindow.shared.open = nil }
        }
    }
}

/// A finger pulling down, or in from the left edge. Anything else is left to whoever wants it.
/// It listens on the window, above the page and its buttons, so it hears every pull no matter what the finger lands on.
private final class Pull: UIPanGestureRecognizer { var from = CGPoint.zero }
private struct PullAway: UIViewRepresentable {
    var moved: (Pull) -> Void
    final class Ear: UIView, UIGestureRecognizerDelegate {
        var moved: (Pull) -> Void = { _ in }
        private lazy var pan: Pull = { let g = Pull(target: self, action: #selector(heard)); g.maximumNumberOfTouches = 1; g.delegate = self; return g }()
        override func willMove(toWindow new: UIWindow?) { super.willMove(toWindow: new); pan.view?.removeGestureRecognizer(pan); new?.addGestureRecognizer(pan) }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool { pan.from = touch.location(in: nil); Demo.say("PULL touch \(touch.location(in: nil)) on \(touch.view.map { String(describing: type(of: $0)) } ?? "nothing") state \(g.state.rawValue)"); return true }
        @objc private func heard(_ g: UIPanGestureRecognizer) { moved(pan) }
        override func gestureRecognizerShouldBegin(_ g: UIGestureRecognizer) -> Bool {
            guard g === pan else { return true }
            let v = pan.velocity(in: nil), t = pan.translation(in: nil), d = hypot(t.x, t.y) > 1 ? t : v, yes = d.y > abs(d.x) * 1.2 || pan.location(in: nil).x < 40 && d.x > abs(d.y)
            Demo.say("PULL begin \(yes) v \(v) t \(t)"); return yes
        }
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { other is UIPanGestureRecognizer }        // so the sheet itself stays where it is
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { !(other.view is UIScrollView) }        // and if it won't wait, it can't stop this either
    }
    func makeUIView(context: Context) -> Ear { let e = Ear(); e.isUserInteractionEnabled = false; return e }
    func updateUIView(_ e: Ear, context: Context) { e.moved = moved }
    static func dismantleUIView(_ e: Ear, coordinator: ()) { e.moved = { _ in } }
}
