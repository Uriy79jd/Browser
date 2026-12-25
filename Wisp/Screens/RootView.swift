import SwiftUI
import WebKit

/// Everything on screen, back to front: sky, page, veil, bar, Marvin.
struct RootView: View {
    @State private var browser = Browser.shared
    @State private var marvin = Marvin.shared
    @State private var full = UIScreen.main.bounds.size
    @State private var safe = UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0)
    @State private var panelTop: CGFloat = 0
    @State private var askTop: CGFloat = 0
    @State private var touch: CGPoint?
    @State private var hero: Hero?
    @State private var deck = Deck()
    @State private var carry = CGSize.zero
    @State private var naming = false
    private var style: Style { .shared }

    var body: some View {
        let page = !browser.isHome && !browser.grid, still = !browser.turning && browser.sliding == 0 && browser.side == 0 && browser.squeeze == 0
        let start = browser.isHome || browser.turning, showing = !browser.isHome || (browser.turning && browser.current.ahead != nil)
        let far = full.width + 14, round: CGFloat = still ? 0 : 44
        ZStack {
            Color.clear.onGeometryChange(for: CGSize.self) { $0.size } action: { full = $0; browser.width = $0.width }.ignoresSafeArea().ignoresSafeArea(.keyboard)
            Color.clear.onGeometryChange(for: EdgeInsets.self) { $0.safeAreaInsets } action: { safe = UIEdgeInsets(top: $0.top, left: $0.leading, bottom: $0.bottom, right: $0.trailing) }.ignoresSafeArea(.keyboard).allowsHitTesting(false)

            SkyView(world: style.world, paused: page && still && browser.veil == nil && browser.briefing == nil && !browser.searching && browser.sheet == nil,
                    lift: browser.searching ? 0.5 : browser.grid ? 0.8 : 0, dim: 0, touch: touch)
                .ignoresSafeArea()
            if !page { MoteField(color: Color(style.world.sky[3])).ignoresSafeArea() }

            if style.welcomed {
                if start {
                    HomeView(full: full, safe: safe, touch: $touch).opacity(browser.searching || browser.grid || browser.briefing != nil ? 0 : 1)
                        .animation(.easeInOut(duration: 0.3), value: browser.searching)
                        .scaleEffect(browser.isHome ? browser.shrink : 1).offset(x: browser.isHome ? browser.side * far : 0).transition(.opacity)
                        .simultaneousGesture(MagnifyGesture(minimumScaleDelta: 0.03).onChanged { browser.squeezed($0.magnification) }.onEnded { browser.letGo($0.magnification) })
                }
                if showing {
                    PageView(tab: browser.current, safe: safe, collapsed: browser.collapsed)
                        .clipShape(.rect(cornerRadius: round, style: .continuous))
                        .overlay(alignment: .leading) { if browser.turning { LinearGradient(colors: [.clear, .black.opacity(0.22)], startPoint: .leading, endPoint: .trailing).frame(width: 26).offset(x: -26).allowsHitTesting(false) } }
                        .scaleEffect(browser.shrink).offset(x: ((browser.isHome ? 1 : 0) + browser.edge) * full.width + browser.side * far)
                        .id(browser.currentID).ignoresSafeArea()
                        .opacity(browser.grid ? 0 : 1).transition(.opacity)
                }
                if browser.sliding != 0 {
                    TabPeek(tab: browser.neighbour(browser.sliding), full: full, safe: safe).clipShape(.rect(cornerRadius: round, style: .continuous))
                        .offset(x: (browser.side + CGFloat(browser.sliding)) * far).ignoresSafeArea().allowsHitTesting(false).transition(.identity)
                }
                if let c = browser.cover { TabPeek(tab: c, full: full, safe: safe).ignoresSafeArea().allowsHitTesting(false).transition(.opacity) }
                if let v = browser.veil {
                    VeilView(world: style.world, style: v.style, tint: v.tint, progress: browser.current.progress, opening: v.opening) { browser.veilOpened() }
                        .id(v.id).ignoresSafeArea().allowsHitTesting(!v.opening).transition(.asymmetric(insertion: .opacity, removal: .identity))
                }
                if browser.grid { TabsView(full: full, safe: safe, deck: deck, choose: choose, done: closeGrid).transition(.opacity).zIndex(2) }
                if let hero { HeroView(hero: hero).ignoresSafeArea().zIndex(3) }
                if let b = browser.briefing { BriefView(brief: b, safe: safe).transition(.opacity.combined(with: .offset(y: 30))).zIndex(4) }
                if browser.asking, let t = Optional(browser.current), t.url != nil {
                    AskView(tab: t, top: $askTop).transition(.move(edge: .bottom).combined(with: .opacity)).zIndex(5)
                }
                if !browser.grid, browser.briefing == nil, !browser.asking {
                    Bar(panelTop: $panelTop, openGrid: openGrid).transition(.move(edge: .bottom).combined(with: .opacity)).zIndex(6)
                }
            }
            droid.zIndex(browser.asking || browser.briefing != nil ? 5.5 : 6.5)
            if !style.welcomed { WelcomeView(full: full, safe: safe, naming: $naming).transition(.opacity).zIndex(8) }
            if let t = browser.toast { ToastView(toast: t).zIndex(9) }
        }
        .gesture(EdgeSwipe(side: .left, on: free && !browser.isHome && (!browser.current.canGoBack || browser.current.failure != nil)) { edgeMoved($0, back: true) })
        .gesture(EdgeSwipe(side: .right, on: free && browser.isHome && browser.current.ahead != nil) { edgeMoved($0, back: false) })
        .foregroundStyle(style.ink)
        .onChange(of: brightness, initial: true) { _, b in style.pageLight = b }
        .onChange(of: style.world.id) { _, _ in for t in browser.tabs { t.web?.overrideUserInterfaceStyle = style.world.dark ? .dark : .light } }
        .animation(.spring(duration: 0.55, bounce: 0.18), value: browser.asking)
        .animation(.spring(duration: 0.55, bounce: 0.18), value: browser.briefing == nil)
        .animation(.easeInOut(duration: 0.9), value: style.welcomed)
        .animation(.easeInOut(duration: 1.2), value: style.world.id)
        .sheet(item: $browser.sheet) { s in
            Group {
                switch s {
                case .menu: MenuSheet()
                case .library: LibrarySheet()
                case .customize: CustomizeSheet()
                case .settings: SettingsSheet()
                case .reader(let a): ReaderSheet(article: a)
                }
            }
            .preferredColorScheme(style.world.dark ? .dark : .light).tint(style.accent)
        }
        .onReceive(NotificationCenter.default.publisher(for: .showTabs)) { _ in if !browser.grid { openGrid() } }
        .onAppear { marvin.hiding = browser.isPrivate; if browser.current.url != nil { browser.current.wake() }; stage(); ready() }
    }

    /// Nothing is lying over the page.
    private var free: Bool { style.welcomed && !browser.grid && !browser.searching && !browser.asking && browser.briefing == nil && browser.sheet == nil && browser.sliding == 0 }

    /// From the left edge back to the new tab page, and from the right edge to the page you just left. Between pages, the web view does this itself.
    private func edgeMoved(_ g: UIScreenEdgePanGestureRecognizer, back: Bool) {
        let x = g.translation(in: g.view).x / max(full.width, 1), v = g.velocity(in: g.view).x
        switch g.state {
        case .began: if back { let t = browser.current; Task { await t.capture() } }; browser.turning = true; marvin.forget()
        case .changed: browser.edge = back ? max(0, min(1, x)) : max(-1, min(0, x))
        case .ended where back ? (x > 0.34 || v > 480) && v > -200 : (x < -0.34 || v < -480) && v < 200:
            if !back { browser.toPage() } else if browser.current.failure != nil || browser.current.canGoBack { browser.current.back(); browser.stay() } else { browser.toStart() }
        default: browser.stay()
        }
    }

    /// Opens with the keyboard up, if that is how you like your new tabs.
    private func ready() {
        guard style.readyToType, style.welcomed, browser.isHome, !Demo.on else { return }
        after(0.7) { if browser.isHome, !browser.grid, browser.sheet == nil { withAnimation(.spring(duration: 0.45)) { browser.searching = true } } }
    }

    // MARK: Marvin's places

    /// Where he is. `cut` is the line he stands behind: everything above it shows, and below it only a half circle of `cup` does.
    private struct Spot: Equatable { var x, y, size: CGFloat; var shown = true; var cut: CGFloat?; var cup: CGFloat = 0; var cloud = Cloud.none }
    /// Where his thoughts float, seen from his head.
    private enum Cloud { case none, below, left, right, above }
    private static let canvas: CGFloat = 320

    private var spot: Spot {
        let w = full.width, h = full.height, big = min(w * 0.92, h * 0.46, 400), wide = w > h
        if !style.welcomed, naming { return Spot(x: w / 2, y: h * 0.325, size: big * 0.62) }
        if !style.welcomed { return Spot(x: w / 2, y: h * (wide ? 0.5 : 0.415), size: big * 0.94) }
        if browser.briefing != nil { return Spot(x: w - 62, y: safe.top + 44, size: 118) }
        if browser.grid {
            let shape = DeckShape(full: full, safe: safe), floor = browser.shelf == .zero ? h - max(safe.bottom, 12) - 54 : browser.shelf.minY, room = floor - shape.bottom, size = min(132, room * 1.08)
            return Spot(x: w / 2, y: shape.bottom + room * 0.53, size: max(size, 60), shown: room > 70, cloud: .right)
        }
        if browser.asking { return Spot(x: 66, y: max(askTop, safe.top + 60) - 24, size: 150) }
        if browser.searching { return Spot(x: w - 74, y: max(safe.top + 56, panelTop - 34), size: 138, cloud: .left) }
        if let v = browser.veil, !v.opening { return Spot(x: w / 2, y: h / 2 - 0.04 * w + min(210, h * 0.5) * 0.13, size: min(210, h * 0.5)) }
        if browser.atStart { return Spot(x: wide ? w * 0.5 : w / 2, y: h * (wide ? 0.46 : 0.37), size: wide ? h * 0.62 : big, cloud: .below) }
        if browser.current.failure != nil { return Spot(x: w / 2, y: safe.top + h * 0.17, size: min(w * 0.56, h * 0.3)) }
        let bar = h - max(safe.bottom, 12) - 28
        if !style.marvinOnPages { return Spot(x: w - 40, y: h + 90, size: 80, shown: false) }
        if browser.collapsed {      // peeking over the small bar
            let top = browser.pill == .zero ? h - max(safe.bottom, 12) - 32 : browser.pill.minY
            return Spot(x: browser.pill == .zero ? w / 2 : browser.pill.midX, y: top - 3, size: 82, cut: top + 1.5, cloud: .above)
        }
        let seat = browser.seat == .zero ? CGRect(x: w - 66, y: bar - 26, width: 52, height: 52) : browser.seat
        return Spot(x: seat.midX, y: seat.midY + 2, size: 96, cut: seat.midY, cup: seat.width / 2 - 1.5, cloud: .above)
    }

    /// In his seat, the button underneath takes the taps.
    private var seated: Bool { spot.cup > 0 }
    /// The controls take their colours from the page while one is showing, and from the sky otherwise.
    private var brightness: Bool? { !browser.isHome && !browser.grid && browser.briefing == nil && (browser.veil == nil || browser.veil?.opening == true) && browser.sheet == nil && browser.current.failure == nil && style.welcomed ? browser.current.light : nil }
    /// A page is on its way and nothing is covering the wait.
    private var waiting: Bool { !browser.isHome && !browser.grid && browser.veil == nil && browser.current.loading && browser.current.progress < 0.9 }

    private var droid: some View {
        let s = spot, k = s.size / Self.canvas, face = browser.isHome || browser.searching || browser.grid || !style.welcomed
        return ZStack {
            MarvinView(brain: marvin, density: max(1, min(2.6, 3.3 * k)), paused: !s.shown)
                .frame(width: Self.canvas, height: Self.canvas).scaleEffect(k)
                .frame(width: s.size, height: s.size)
                .mask { SeatMask(cut: s.cut.map { $0 - (s.y - s.size / 2) } ?? s.size * 1.4, cup: s.cup) }
                .overlay { Color.clear.contentShape(.circle).frame(width: s.size * 0.78, height: s.size * 0.86).gesture(touching(s)).accessibilityElement().accessibilityLabel(style.marvin).accessibilityAddTraits(.isButton)
                    .accessibilityHint(face ? "Tap to play" : "Ask about this page").accessibilityIdentifier("marvin").accessibilityAction { tapped(CGPoint(x: 0, y: 0)) }.accessibilityHidden(seated) }
                .allowsHitTesting(!seated)
                .offset(carry)
                .position(x: s.x, y: s.y)
            if let t = marvin.thought, s.shown, s.cloud != .none, browser.sheet == nil { cloud(t, s) }
        }
        .opacity(s.shown ? 1 : 0)
        .springs(.spring(duration: 0.85, bounce: 0.24), on: s)
        .ignoresSafeArea()
        .ignoresSafeArea(.keyboard)
        .onChange(of: s, initial: true) { a, b in marvin.tucked = b.cut != nil; marvin.push = CGSize(width: (b.x - a.x) * 2.6, height: (b.y - a.y) * 2.0) }
        .onChange(of: browser.searching) { _, on in marvin.pondering = on; if !on { marvin.forget() } }
        .onChange(of: waiting) { _, on in marvin.waiting = on }
        .onChange(of: browser.current.failure) { _, f in marvin.sad = f != nil; if f != nil { marvin.waiting = false; marvin.play(.shake) } }
        .onChange(of: browser.currentID) { _, _ in marvin.sad = browser.current.failure != nil }
    }

    /// A small cloud of glass, and two puffs that lead back to him.
    private func cloud(_ t: Marvin.Thought, _ s: Spot) -> some View {
        let r = s.size, w = full.width, edge: CGFloat = 14
        let (at, puffs, side): (CGPoint, [CGPoint], Alignment) = switch s.cloud {
        case .below: (CGPoint(x: s.x, y: s.y + r * 0.49), [CGPoint(x: s.x - 5, y: s.y + r * 0.49 - 32), CGPoint(x: s.x + 3, y: s.y + r * 0.49 - 44)], .center)
        case .left: (CGPoint(x: s.x - r * 0.42, y: s.y - r * 0.32), [CGPoint(x: s.x - r * 0.35, y: s.y - r * 0.30), CGPoint(x: s.x - r * 0.28, y: s.y - r * 0.26)], .trailing)
        case .right: (CGPoint(x: s.x + r * 0.50, y: s.y - r * 0.12), [CGPoint(x: s.x + r * 0.44, y: s.y - r * 0.10), CGPoint(x: s.x + r * 0.37, y: s.y - r * 0.06)], .leading)
        default: (CGPoint(x: min(w - edge, s.x + 26), y: s.y - r * 0.5 - 42), [CGPoint(x: s.x - 4, y: s.y - r * 0.5 - 13), CGPoint(x: s.x + 2, y: s.y - r * 0.5 - 3)], .trailing)
        }
        let peeking = s.cloud == .above && s.cup == 0       // over the middle of the screen, so centre it
        return ZStack {
            ForEach(0..<2, id: \.self) { i in
                Circle().fill(.clear).frame(width: i == 0 ? 11 : 6, height: i == 0 ? 11 : 6).pageGlass(.circle, 0.5).position(puffs[i])
                    .transition(.scale.combined(with: .opacity).animation(.spring(duration: 0.4, bounce: 0.4).delay(i == 0 ? 0.08 : 0)))
            }
            Color.clear.frame(width: 1, height: 1).overlay(alignment: peeking ? .center : side) {
                ThoughtView(thought: t) { marvin.act?() }.fixedSize()
            }
            .position(peeking ? CGPoint(x: s.x, y: at.y) : at)
            .transition(.scale(scale: 0.4, anchor: UnitPoint(x: at.x / max(w, 1), y: (s.y - r * 0.2) / max(full.height, 1))).combined(with: .opacity))
        }
    }

    private func touching(_ s: Spot) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { g in
                let d = g.translation
                guard s.cut == nil, hypot(d.width, d.height) > 10 || carry != .zero else { return }
                let pull = 1 / (1 + hypot(d.width, d.height) / 190)
                let next = CGSize(width: d.width * pull, height: d.height * pull)
                marvin.push = CGSize(width: marvin.push.width + (next.width - carry.width) * 22, height: marvin.push.height + (next.height - carry.height) * 22)
                if carry == .zero { marvin.play(.surprise); Sounds.shared.say(.surprise) }
                carry = next
            }
            .onEnded { g in
                if carry != .zero {
                    marvin.push = CGSize(width: -carry.width * 9, height: -carry.height * 9)
                    withAnimation(.spring(duration: 0.75, bounce: 0.55)) { carry = .zero }
                    Sounds.shared.say(.happy); Haptics.shared.arrive(); marvin.play(.hop)
                    return
                }
                // The gesture's own space is the hit area; the middle is his middle.
                tapped(CGPoint(x: (g.location.x / (s.size * 0.78)) * 2 - 1, y: 1 - (g.location.y / (s.size * 0.86)) * 2))
            }
    }
    private func tapped(_ p: CGPoint) {
        if !style.welcomed { WelcomeView.poked(); return }
        if browser.veil != nil { marvin.play(.wave); Sounds.shared.say(.hello); return }
        if browser.isHome || browser.searching || browser.asking || browser.grid || browser.briefing != nil || browser.current.failure != nil {
            if browser.isHome { let s = spot; Motes.shared.pop(CGPoint(x: s.x + p.x * s.size * 0.39, y: s.y - p.y * s.size * 0.43)) }
            marvin.poke(p)
        } else {
            marvin.forget(); marvin.play(.hop); Sounds.shared.say(.hello); Haptics.shared.soft()
            browser.asking = true
        }
    }

    // MARK: Into and out of the tab overview

    /// Pictures of pages leave out the strip under the clock, so they start just below it.
    private var whole: CGRect { CGRect(x: 0, y: safe.top, width: full.width, height: full.height - safe.top) }

    private func openGrid() {
        let t = browser.current
        Sounds.shared.phrase([10, 7, 5], volume: 0.26); Haptics.shared.soft()
        marvin.forget(); marvin.scanning = false
        Task {
            await t.capture()
            browser.showsPrivate = t.isPrivate
            let k = browser.shrink, from = CGRect(x: whole.minX + whole.width * (1 - k) / 2, y: full.height / 2 + (whole.minY - full.height / 2) * k, width: whole.width * k, height: whole.height * k)
            if t.url != nil, let i = t.snapshot { hero = Hero(image: i, from: from, to: nil) }
            withAnimation(.easeOut(duration: 0.3)) { browser.grid = true } completion: { browser.squeeze = 0 }
            guard hero != nil else { return }
            try? await Task.sleep(for: .milliseconds(30))
            hero?.to = DeckShape(full: full, safe: safe).rect(0)
            try? await Task.sleep(for: .seconds(0.52)); hero = nil
        }
    }
    private func choose(_ t: WebTab) {
        Sounds.shared.open(); Haptics.shared.soft()
        marvin.forget()
        if t.url != nil, let i = t.snapshot {
            hero = Hero(image: i, from: DeckShape(full: full, safe: safe).rect(deck.distance(t.id)), to: nil)
            browser.select(t)
            Task {
                try? await Task.sleep(for: .milliseconds(20))
                hero?.to = whole
                withAnimation(.easeOut(duration: 0.3)) { browser.grid = false }
                try? await Task.sleep(for: .seconds(0.5))
                withAnimation(.easeOut(duration: 0.2)) { hero = nil }
            }
        } else { browser.select(t); withAnimation(.spring(duration: 0.45)) { browser.grid = false } }
    }
    private func closeGrid() { choose(browser.current) }

    // MARK: Screenshots

    private func stage() {
        guard let s = Demo.screen else { return }
        style.welcomed = s != "welcome"
        if let v = UserDefaults.standard.string(forKey: "veilstyle"), let n = Int(v) { style.veil = VeilStyle(rawValue: n) ?? .clouds }
        let page = UserDefaults.standard.string(forKey: "page").flatMap(URL.init) ?? URL(string: "https://en.m.wikipedia.org/wiki/Cumulus_cloud")!
        switch s {
        case "page", "ask", "veil", "reader", "menu": browser.go(page)
            if s == "ask" { after(9) { browser.asking = true } }
            if s == "menu" { after(9) { browser.sheet = .menu } }
            if s == "reader" { after(9) { Task { if let a = await browser.current.read() { browser.sheet = .reader(a) } } } }
        case "search": after(1.5) { withAnimation(.spring) { browser.searching = true }; browser.draft = "cloud" }
        case "tabs":
            Task {      // one at a time, so every card has a picture
                for u in ["https://en.m.wikipedia.org/wiki/Aurora", "https://www.nasa.gov", "https://en.m.wikipedia.org/wiki/Coral_reef", "https://news.ycombinator.com", "https://en.m.wikipedia.org/wiki/Cumulus_cloud"] {
                    browser.insert(WebTab(url: URL(string: u)!, title: ""), after: nil, show: true); try? await Task.sleep(for: .seconds(5))
                }
                browser.select(browser.tabs[max(browser.tabs.count - 2, 0)]); try? await Task.sleep(for: .seconds(1)); openGrid()
            }
        case "library": browser.sheet = .library
        case "customize": browser.sheet = .customize
        case "settings": browser.sheet = .settings
        case "brief": let b = Brief("why do clouds float"); browser.briefing = b
        default: break
        }
    }
    private func after(_ s: Double, _ f: @escaping () -> Void) { Task { try? await Task.sleep(for: .seconds(s)); f() } }
}

/// A picture of a page on its way between full screen and its card.
struct Hero { var image: UIImage; var from: CGRect; var to: CGRect? }
struct HeroView: View {
    var hero: Hero
    var body: some View {
        let r = hero.to ?? hero.from, small = r.width < 440 && r.minX > 4
        Image(uiImage: hero.image).resizable().scaledToFill()
            .frame(width: r.width, height: r.height, alignment: .top).clipShape(.rect(cornerRadius: small ? 27 : 44, style: .continuous))
            .shadow(color: .black.opacity(0.25), radius: 24, y: 12)
            .position(x: r.midX, y: r.midY)
            .animation(.spring(duration: 0.5, bounce: 0.14), value: hero.to)
            .allowsHitTesting(false)
    }
}

/// A tab as it was last seen, filling the screen, for sliding past.
struct TabPeek: View {
    var tab: WebTab?
    var full: CGSize
    var safe: UIEdgeInsets
    var body: some View {
        ZStack(alignment: .top) {
            if let tab, tab.url != nil {
                tab.edge.map { Color($0) } ?? tab.tint.map { Color($0) } ?? (tab.light ? .white : Color(0x121212))
                if let i = tab.snapshot { Image(uiImage: i).resizable().scaledToFill().frame(width: full.width, height: max(0, full.height - safe.top), alignment: .top).clipped().offset(y: safe.top) }
                else { SiteIcon(url: tab.url, size: 72).frame(maxHeight: .infinity) }
            } else {
                Image("home-" + Style.shared.world.id).resizable().scaledToFill().frame(width: full.width, height: full.height).clipped()
                Image(uiImage: Portrait.figure(hiding: tab?.isPrivate ?? Browser.shared.isPrivate)).resizable().interpolation(.high).frame(width: min(full.width * 0.92, full.height * 0.46, 400), height: min(full.width * 0.92, full.height * 0.46, 400))
                    .position(x: full.width / 2, y: full.height * 0.37)
            }
        }
        .frame(width: full.width, height: full.height)
    }
}

/// A swipe in from one side of the screen.
struct EdgeSwipe: UIGestureRecognizerRepresentable {
    var side: UIRectEdge
    var on: Bool
    var moved: (UIScreenEdgePanGestureRecognizer) -> Void
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldBeRequiredToFailBy other: UIGestureRecognizer) -> Bool { other is UIPanGestureRecognizer }
    }
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }
    func makeUIGestureRecognizer(context: Context) -> UIScreenEdgePanGestureRecognizer { let g = UIScreenEdgePanGestureRecognizer(); g.edges = side; g.isEnabled = on; g.delegate = context.coordinator; return g }
    func updateUIGestureRecognizer(_ g: UIScreenEdgePanGestureRecognizer, context: Context) { if g.isEnabled != on, on || g.state == .possible { g.isEnabled = on } }
    func handleUIGestureRecognizerAction(_ g: UIScreenEdgePanGestureRecognizer, context: Context) { moved(g) }
}

struct ToastView: View {
    var toast: Toast
    var body: some View {
        VStack {
            Label(toast.text, systemImage: toast.icon).label(15, .medium).padding(.horizontal, 18).padding(.vertical, 12).glassEffect(.regular, in: .capsule).padding(.top, 6)
            Spacer()
        }
        .id(toast.id)
        .transition(.move(edge: .top).combined(with: .opacity))
        .animation(.spring(duration: 0.5, bounce: 0.3), value: toast)
        .allowsHitTesting(false)
    }
}

/// Hides what is below a line, apart from a half circle that fits the seat.
struct SeatMask: Shape {
    var cut: CGFloat, cup: CGFloat
    var animatableData: AnimatablePair<CGFloat, CGFloat> { get { .init(cut, cup) } set { cut = newValue.first; cup = newValue.second } }
    func path(in r: CGRect) -> Path {
        var p = Path(CGRect(x: r.minX - 80, y: r.minY - 80, width: r.width + 160, height: cut + 80))
        if cup > 0 { p.addEllipse(in: CGRect(x: r.midX - cup, y: r.minY + cut - cup, width: cup * 2, height: cup * 2)) }
        return p
    }
}
