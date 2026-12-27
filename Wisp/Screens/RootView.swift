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
    @State private var flight = Leaving.Flight.none
    @State private var deck = Deck()
    @State private var carry = CGSize.zero
    @State private var naming = false
    @State private var holding: Task<Void, Never>?
    @State private var petted = false
    private var style: Style { .shared }
    private var room: Room { Room(full: full, safe: safe) }

    var body: some View {
        let page = !browser.isHome && !browser.grid, still = !browser.turning && browser.sliding == 0 && browser.side == 0 && browser.squeeze == 0 && browser.lift == 0 && !browser.grid
        let start = browser.isHome || browser.turning, showing = !browser.isHome || (browser.turning && browser.current.ahead != nil)
        // While the cards are out, a picture stands in for the page. The page itself never moves, so nothing on it shifts.
        let stand = (browser.grid || browser.rising) && deck.origin != nil && browser.current.url != nil && browser.current.snapshot != nil && flight == .none
        let far = full.width + 14, round: CGFloat = still ? 0 : 44
        ZStack {
            Color.clear.onGeometryChange(for: CGSize.self) { $0.size } action: { _ in measure(); for wait in [0.05, 0.3, 0.8] { after(wait) { measure() } } }.ignoresSafeArea().ignoresSafeArea(.keyboard)

            SkyView(world: style.world, paused: page && still && browser.veil == nil && browser.briefing == nil && !browser.searching && browser.sheet == nil,
                    lift: browser.searching ? 0.5 : browser.grid ? 0.8 : 0, dim: 0, touch: touch)
                .ignoresSafeArea()
            if !page { MoteField(color: Color(style.world.sky[3])).ignoresSafeArea() }

            if style.welcomed {
                if start {
                    HomeView(full: full, safe: safe, touch: $touch).opacity(browser.searching || browser.briefing != nil ? 0 : 1)
                        .animation(.easeInOut(duration: 0.3), value: browser.searching)
                        .scaleEffect(browser.isHome ? browser.shrink : 1).offset(x: browser.isHome ? browser.side * far : 0).modifier(Leaving(deck: deck, on: browser.grid || browser.rising)).transition(.opacity)
                        .simultaneousGesture(MagnifyGesture(minimumScaleDelta: 0.03).onChanged { browser.squeezed($0.magnification) }.onEnded { browser.letGo($0.magnification) })
                }
                if showing {
                    PageView(tab: browser.current, safe: safe, collapsed: browser.collapsed)
                        .clipShape(.rect(cornerRadius: round, style: .continuous))
                        .overlay(alignment: .leading) { if browser.turning { LinearGradient(colors: [.clear, .black.opacity(0.22)], startPoint: .leading, endPoint: .trailing).frame(width: 26).offset(x: -26).allowsHitTesting(false) } }
                        .scaleEffect(browser.shrink).offset(x: ((browser.isHome ? 1 : 0) + browser.edge) * full.width + browser.side * far)
                        .id(browser.currentID).ignoresSafeArea()
                        .modifier(Leaving(deck: deck, on: browser.grid || browser.rising, flight: stand ? .flying : flight)).transition(.opacity)
                }
                if stand {
                    Stage { TabPeek(tab: browser.current, full: full, safe: safe).clipShape(.rect(cornerRadius: 44, style: .continuous)) }
                        .modifier(Leaving(deck: deck, on: true)).allowsHitTesting(false).transition(.identity)
                }
                if browser.sliding != 0 {
                    Stage { TabPeek(tab: browser.neighbour(browser.sliding), full: full, safe: safe).clipShape(.rect(cornerRadius: round, style: .continuous)).offset(x: (browser.side + CGFloat(browser.sliding)) * far) }
                        .allowsHitTesting(false).transition(.identity)
                }
                if let c = browser.cover { Stage { TabPeek(tab: c, full: full, safe: safe) }.allowsHitTesting(false).transition(.opacity) }
                if let v = browser.veil {
                    VeilView(world: style.world, style: v.style, tint: v.tint, progress: browser.current.progress, opening: v.opening) { browser.veilOpened() }
                        .id(v.id).ignoresSafeArea().allowsHitTesting(!v.opening).transition(.asymmetric(insertion: .opacity, removal: .identity))
                }
                if browser.grid || browser.rising { TabsView(full: full, safe: safe, deck: deck, choose: choose, done: closeGrid).allowsHitTesting(browser.grid).transition(.opacity).zIndex(deck.pouring ? 6.2 : 2) }
                if let hero { HeroView(hero: hero).ignoresSafeArea().zIndex(deck.pouring ? 6.3 : 3) }
                if let b = browser.briefing { BriefView(brief: b, safe: safe).transition(.opacity.combined(with: .offset(y: 30))).zIndex(4) }
                if browser.asking {
                    Hub(tab: browser.current, room: room, top: $askTop).id(browser.currentID).transition(.move(edge: .bottom).combined(with: .opacity)).zIndex(5)
                }
                if browser.briefing == nil, !browser.asking {
                    Bar(panelTop: $panelTop, deck: deck, full: full, safe: safe, openGrid: openGrid, rise: riseTabs, drop: dropTabs).transition(.move(edge: .bottom).combined(with: .opacity)).zIndex(6)
                }
            }
            droid.zIndex(browser.asking || browser.briefing != nil ? 5.5 : 6.5)
            if !style.welcomed { WelcomeView(full: full, safe: safe, naming: $naming).transition(.opacity).zIndex(8) }
            if let t = browser.toast { ToastView(toast: t).zIndex(9) }
            if Demo.screen == "faces" { FaceSheet().zIndex(20) }
        }
        .gesture(EdgeSwipe(side: .left, on: free && !browser.isHome && (!browser.current.canGoBack || browser.current.failure != nil)) { edgeMoved($0, back: true) })
        .gesture(EdgeSwipe(side: .right, on: free && browser.isHome && browser.current.ahead != nil) { edgeMoved($0, back: false) })
        .foregroundStyle(style.ink)
        .onChange(of: brightness, initial: true) { _, b in style.pageLight = b }
        .onChange(of: browser.grid) { _, on in if !on { deck.fold() } }
        .onChange(of: style.own) { _, _ in for t in browser.tabs { t.web?.overrideUserInterfaceStyle = style.own.dark ? .dark : .light } }
        .onChange(of: browser.grid ? browser.showsPrivate : browser.isPrivate, initial: true) { _, p in style.hushed = p }
        .animation(.spring(duration: 0.55, bounce: 0.18), value: browser.asking)
        .animation(.spring(duration: 0.55, bounce: 0.18), value: browser.briefing == nil)
        .animation(.easeInOut(duration: 0.9), value: style.welcomed)
        .animation(.easeInOut(duration: 0.55), value: style.hushed)
        .animation(.easeInOut(duration: 1.2), value: style.own)
        .sheet(item: $browser.sheet) { s in
            Group {
                switch s {
                case .themes: ThemesSheet()
                case .panel: NavigationStack { PanelEditor().toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { browser.sheet = nil } } } }.presentationDragIndicator(.visible)
                case .library: LibrarySheet()
                case .customize: CustomizeSheet()
                case .settings: SettingsSheet()
                case .backup: NavigationStack { BackupView().toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { browser.sheet = nil } } } }.presentationDragIndicator(.visible)
                case .reader(let a): ReaderSheet(article: a)
                }
            }
            .preferredColorScheme(style.world.dark ? .dark : .light).tint(style.accent)
        }
        .onReceive(NotificationCenter.default.publisher(for: .shaken)) { _ in if spot.shown, browser.sheet == nil { marvin.jolt(9) } }
        .onReceive(NotificationCenter.default.publisher(for: .showTabs)) { _ in if !browser.grid { browser.squeeze > 0 ? openGrid(nil) : openGrid(browser.stack) } }
        .onAppear { measure(); if browser.current.url != nil { browser.current.wake() }; stage(); ready() }
    }

    /// Nothing is lying over the page.
    private var free: Bool { style.welcomed && !browser.grid && !browser.searching && !browser.asking && browser.briefing == nil && browser.sheet == nil && browser.sliding == 0 }

    /// From the left edge back to the new tab page, and from the right edge to the page you just left. Between pages, the web view does this itself.
    private func edgeMoved(_ g: UIScreenEdgePanGestureRecognizer, back: Bool) {
        let x = g.translation(in: g.view).x / max(full.width, 1), v = g.velocity(in: g.view).x
        Demo.say("EDGE back \(back) state \(g.state.rawValue) x \(x)")
        switch g.state {
        case .began: if back { let t = browser.current; Task { await t.capture() } }; browser.turning = true; marvin.forget()
        case .changed: browser.edge = back ? max(0, min(1, x)) : max(-1, min(0, x))
        case .ended where back ? (x > 0.34 || v > 480) && v > -200 : (x < -0.34 || v < -480) && v < 200:
            if !back { browser.toPage() } else if browser.current.failure != nil || browser.current.canGoBack { browser.current.back(); browser.stay() } else { browser.toStart() }
        default: browser.stay()
        }
    }

    /// The window knows its own size and margins, whatever is on it.
    private func measure() {
        guard let w = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first else { return }
        if full != w.bounds.size { full = w.bounds.size }
        if safe != w.safeAreaInsets { safe = w.safeAreaInsets }
        browser.width = w.bounds.width
    }
    /// Opens with the keyboard up, if that is how you like your new tabs.
    private func ready() {
        guard style.readyToType, style.welcomed, browser.isHome, !Demo.on else { return }
        after(0.7) { if browser.isHome, !browser.grid, browser.sheet == nil { withAnimation(.spring(duration: 0.45)) { browser.searching = true } } }
    }

    // MARK: Marvin's places

    private struct Spot: Equatable { var x, y, size: CGFloat; var shown = true; var tucked = false; var cloud = Cloud.none; var weight = 1.0 }
    /// Where his thoughts float, seen from him.
    private enum Cloud { case none, below, left, above, over, aside }

    /// How far down the screen he floats.
    static let perch = 0.352

    private var spot: Spot {
        let r = room, broad = r.broad, w = r.area.maxX, m = r.mid, h = full.height, big = broad ? min(full.width * 0.42, h * 0.58, 400) : min(r.area.width * 0.92, h * 0.46, 400), wide = r.low, at = h * (wide || broad ? 0.46 : Self.perch), own = broad ? r.half : m
        if !style.welcomed, !style.here { return Spot(x: own, y: -big, size: big * 0.7, shown: false) }
        if !style.welcomed, naming, r.sided, !broad { return Spot(x: own, y: h * 0.262, size: 96, weight: 1.1) }        // between the question and the keyboard
        if !style.welcomed { return naming ? Spot(x: own, y: h * (broad ? 0.30 : 0.32), size: big * (broad ? 0.62 : 0.72)) : Spot(x: own, y: at, size: big) }
        if style.alone || browser.isPrivate { return Spot(x: own, y: at, size: big * 0.9, shown: false) }       // private means private
        if browser.briefing != nil { return Spot(x: w - 56, y: safe.top + 46, size: 104, weight: 1.1) }
        if browser.grid {        // the cards have the screen to themselves, so he fades where he stands
            if browser.isHome { return Spot(x: own, y: at, size: wide ? h * 0.62 : big, shown: false) }
            return Spot(x: browser.seat == .zero ? w - 40 : browser.seat.midX, y: browser.seat == .zero ? h - 60 : browser.seat.midY, size: 94, shown: false, tucked: true, weight: 1.15)
        }
        if browser.asking {
            if !style.hubAsk { return Spot(x: 58, y: h + 90, size: 80, shown: false) }
            return Spot(x: Hub.frame(r).minX + 48, y: max(askTop, safe.top) + 45, size: 92, weight: 1.15)
        }
        if browser.searching, r.sided {        // the list needs the height, so he waits in the column, under the clock
            return Spot(x: r.trailing ? full.width - r.column / 2 : r.column / 2, y: broad ? 170 : 214, size: 92, cloud: .below, weight: 1.15)
        }
        if browser.searching { return Spot(x: w - 66, y: max(safe.top + 46, panelTop - 48), size: 118, cloud: .left, weight: 1.1) }
        if let v = browser.veil, !v.opening { return Spot(x: m, y: at, size: big) }
        if browser.atStart { return Spot(x: own, y: at, size: wide ? h * 0.62 : big, cloud: .below) }
        if browser.current.failure != nil { return Spot(x: m, y: broad ? h * 0.30 : at, size: big * (broad ? 0.7 : 0.86)) }
        if !style.marvinOnPages { return Spot(x: w - 40, y: h + 90, size: 80, shown: false) }
        let seat = browser.seat == .zero ? CGRect(x: r.sided ? (r.trailing ? full.width - r.column / 2 : r.column / 2) - 26 : w - 66, y: h - max(safe.bottom, 12) - 54, width: 52, height: 52) : browser.seat
        if browser.collapsed, !r.sided { return Spot(x: browser.pill == .zero ? w / 2 : browser.pill.maxX - 22, y: browser.pill == .zero ? seat.midY : browser.pill.midY, size: 58, tucked: true, cloud: .over, weight: 1.25) }
        return Spot(x: seat.midX, y: seat.midY + 0.5, size: 94, tucked: true, cloud: r.sided && r.trailing ? .aside : .above, weight: 1.15)
    }

    /// In the bar, the button underneath takes the taps.
    private var seated: Bool { spot.tucked }
    /// Out in a theme he takes the theme's own ink, which is white on the dark ones. Over a page he matches the page.
    private var tone: Color { style.chosen ?? (seated || browser.asking ? style.ink : Color(Room(full: full, safe: safe).broad ? style.world.openInk : style.world.ink)) }
    /// The controls take their colours from the page while one is showing, and from the sky otherwise.
    private var brightness: Bool? { !browser.isHome && (!browser.grid && !deck.late || deck.early) && browser.briefing == nil && (browser.veil == nil || browser.veil?.opening == true) && browser.sheet == nil && browser.current.failure == nil && style.welcomed ? browser.current.light : nil }
    /// A page is on its way and nothing is covering the wait.
    private var waiting: Bool { !browser.isHome && !browser.grid && browser.veil == nil && browser.current.loading && browser.current.progress < 0.9 }

    private var droid: some View {
        let s = spot, face = browser.isHome || browser.searching || browser.grid || !style.welcomed
        return ZStack {
            MarvinView(brain: marvin, color: tone, weight: s.weight, paused: !s.shown)
                .frame(width: s.size, height: s.size)
                .shadow(color: s.tucked || browser.asking ? .clear : style.world.dark ? .black.opacity(0.38) : .white.opacity(0.55), radius: 12)      // keeps him readable on anything, without a shape behind him
                .overlay { if s.shown, !seated { Color.clear.contentShape(.circle).frame(width: s.size * 0.66, height: s.size * 0.80).gesture(touching(s)).accessibilityElement().accessibilityLabel(style.marvin).accessibilityAddTraits(.isButton)
                    .accessibilityHint(face ? "Tap to play" : "Ask about this page").accessibilityIdentifier("marvin").accessibilityAction { tapped(CGPoint(x: 0, y: 0)) } } }
                .allowsHitTesting(!seated && s.shown)
                .offset(carry)
                .position(x: s.x, y: s.y)
            if let t = marvin.thought, s.shown, s.cloud != .none, browser.sheet == nil { cloud(t, s) }
        }
        .springs(.spring(duration: 0.85, bounce: 0.24), on: s)
        .animation(s.shown ? .easeOut(duration: 0.3).delay(0.28) : .easeOut(duration: 0.14)) { $0.opacity(s.shown ? 1 : 0) }
        .opacity(1 - min(1, Double(browser.lift) * 5))
        .ignoresSafeArea()
        .ignoresSafeArea(.keyboard)
        .onChange(of: s, initial: true) { a, b in marvin.tucked = b.tucked; marvin.push = CGSize(width: (b.x - a.x) * 2.6, height: (b.y - a.y) * 2.0) }
        .onChange(of: browser.searching) { _, on in marvin.pondering = on; if !on { marvin.forget() } }
        .onChange(of: waiting) { _, on in marvin.waiting = on }
        .onChange(of: browser.current.failure) { _, f in marvin.sad = f != nil; if f != nil { marvin.waiting = false; marvin.play(.shake) } }
        .onChange(of: browser.currentID) { _, _ in marvin.sad = browser.current.failure != nil }
    }

    /// A small cloud of glass, and two puffs that lead back to him.
    private func cloud(_ t: Marvin.Thought, _ s: Spot) -> some View {
        let r = s.size, w = full.width, edge: CGFloat = 14, over = s.cloud == .over
        let (at, puffs, side): (CGPoint, [CGPoint], Alignment) = switch s.cloud {
        case .below: (CGPoint(x: s.x, y: s.y + r * 0.42), [CGPoint(x: s.x - 5, y: s.y + r * 0.42 - 33), CGPoint(x: s.x + 3, y: s.y + r * 0.42 - 45)], .center)
        case .left: (CGPoint(x: s.x - r * 0.40, y: s.y - r * 0.02), [CGPoint(x: s.x - r * 0.33, y: s.y + 1), CGPoint(x: s.x - r * 0.25, y: s.y + 3)], .trailing)
        case .aside: (CGPoint(x: s.x - 38, y: s.y - 62), [CGPoint(x: s.x - 40, y: s.y - 34), CGPoint(x: s.x - 31, y: s.y - 24)], .trailing)        // clear of the address and of the buttons above him
        case .over: (CGPoint(x: w / 2, y: s.y - 58), [CGPoint(x: s.x - 8, y: s.y - 30), CGPoint(x: s.x - 3, y: s.y - 20)], .center)
        default: (CGPoint(x: min(w - edge, s.x + 26), y: s.y - 66), [CGPoint(x: s.x - 5, y: s.y - 38), CGPoint(x: s.x + 1, y: s.y - 28)], .trailing)
        }
        return ZStack {
            ForEach(0..<2, id: \.self) { i in
                Circle().fill(.clear).frame(width: i == 0 ? 11 : 6, height: i == 0 ? 11 : 6).pageGlass(.circle, 0.5).position(puffs[i])
                    .transition(.scale.combined(with: .opacity).animation(.spring(duration: 0.4, bounce: 0.4).delay(i == 0 ? 0.08 : 0)))
            }
            Color.clear.frame(width: 1, height: 1).overlay(alignment: over ? .center : side) {
                ThoughtView(thought: t) { marvin.act?() }.fixedSize()
            }
            .position(at)
            .transition(.scale(scale: 0.4, anchor: UnitPoint(x: at.x / max(w, 1), y: (s.y - r * 0.2) / max(full.height, 1))).combined(with: .opacity))
        }
    }

    private func touching(_ s: Spot) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { g in
                let d = g.translation
                if holding == nil, carry == .zero, !s.tucked {        // a finger left resting on him
                    holding = Task { try? await Task.sleep(for: .seconds(0.5)); guard !Task.isCancelled, carry == .zero else { return }; petted = true; for _ in 0..<16 where !Task.isCancelled { marvin.pet(); Haptics.shared.soft(); try? await Task.sleep(for: .seconds(0.55)) } }
                }
                guard !s.tucked, hypot(d.width, d.height) > 10 || carry != .zero else { return }
                let pull = 1 / (1 + hypot(d.width, d.height) / 190)
                let next = CGSize(width: d.width * pull, height: d.height * pull)
                holding?.cancel(); holding = nil
                marvin.jolt(Double(hypot(next.width - carry.width, next.height - carry.height)) * 0.010)
                marvin.push = CGSize(width: marvin.push.width + (next.width - carry.width) * 22, height: marvin.push.height + (next.height - carry.height) * 22)
                if carry == .zero { marvin.play(.surprise); Sounds.shared.say(.surprise) }
                carry = next
            }
            .onEnded { g in
                holding?.cancel(); holding = nil
                if petted { petted = false; if carry == .zero { return } }
                if carry != .zero {
                    marvin.push = CGSize(width: -carry.width * 9, height: -carry.height * 9)
                    withAnimation(.spring(duration: 0.75, bounce: 0.55)) { carry = .zero }
                    if marvin.heat < 6 { Sounds.shared.say(.happy); marvin.play(.hop) }; Haptics.shared.arrive()
                    return
                }
                // The gesture's own space is the hit area; the middle is his middle.
                tapped(CGPoint(x: (g.location.x / (s.size * 0.66)) * 2 - 1, y: 1 - (g.location.y / (s.size * 0.80)) * 2))
            }
    }
    private func tapped(_ p: CGPoint) {
        if !style.welcomed { WelcomeView.poked(); return }
        if browser.veil != nil { marvin.play(.wave); Sounds.shared.say(.hello); return }
        if browser.isHome || browser.searching || browser.asking || browser.grid || browser.briefing != nil || browser.current.failure != nil {
            if browser.isHome { let s = spot; Motes.shared.pop(CGPoint(x: s.x + p.x * s.size * 0.33, y: s.y - p.y * s.size * 0.40)) }
            marvin.poke(p)
        } else {
            marvin.forget(); marvin.play(.hop); Sounds.shared.say(.hello); Haptics.shared.soft()
            browser.asking = true
        }
    }

    // MARK: Into and out of the tab overview

    /// Pictures of pages leave out the strip under the clock, so they start just below it.
    private var whole: CGRect { CGRect(x: room.left, y: safe.top, width: room.area.width, height: full.height - safe.top) }

    /// From a control, the cards pour out of it. From a pinch, the page itself shrinks down into its card.
    private func openGrid(_ from: CGRect?) {
        guard !browser.grid else { return }
        let t = browser.current
        Sounds.shared.phrase([10, 7, 5], volume: 0.26); Haptics.shared.soft()
        marvin.forget(); marvin.scanning = false
        Task {
            await t.capture()
            guard !browser.grid else { return }
            browser.showsPrivate = t.isPrivate; browser.origin = from; deck.prepare(from)
            let k = browser.shrink, rect = CGRect(x: whole.minX + whole.width * (1 - k) / 2, y: full.height / 2 + (whole.minY - full.height / 2) * k, width: whole.width * k, height: whole.height * k)
            if from == nil, t.url != nil, let i = t.snapshot { hero = Hero(image: i, from: rect, to: nil); flight = .flying }
            withAnimation(.easeOut(duration: 0.3)) { browser.grid = true } completion: { browser.squeeze = 0 }
            guard hero != nil else { return }
            try? await Task.sleep(for: .milliseconds(30))
            hero?.to = DeckShape(full: full, safe: safe).rect(0)
            try? await Task.sleep(for: .seconds(0.64)); hero = nil; flight = .none
        }
    }
    private func riseTabs(_ p: CGFloat) {
        if !browser.rising {
            let t = browser.current
            if !t.grab() { Task { await t.capture() } }
            browser.showsPrivate = t.isPrivate; browser.origin = browser.address; deck.prepare(browser.address)
            deck.sank = {
                guard !browser.grid else { return }
                flight = .landed; browser.rising = false; browser.lift = 0        // the page is back exactly where its picture was
                Task { try? await Task.sleep(for: .milliseconds(80)); if flight == .landed { flight = .none } }
            }
            browser.rising = true; marvin.forget(); marvin.scanning = false; Haptics.shared.tick()
        }
        browser.lift = p; deck.rise(Double(p))
    }
    private func dropTabs(_ open: Bool, _ speed: CGFloat) {
        guard browser.rising else { return }
        deck.release(open, open ? Double(speed) : 0)
        if open {
            Sounds.shared.phrase([10, 7, 5], volume: 0.26); Haptics.shared.soft()
            withAnimation(.easeOut(duration: 0.28)) { browser.grid = true } completion: { browser.rising = false; browser.lift = 0 }
        } else { withAnimation(.spring(duration: 0.38, bounce: 0)) { browser.lift = 0 } }
    }
    private func choose(_ t: WebTab) {
        Sounds.shared.open(); Haptics.shared.soft()
        marvin.forget()
        if t.url != nil, let i = t.snapshot {
            hero = Hero(image: i, from: DeckShape(full: full, safe: safe).rect(deck.distance(t.id)), to: nil)
            flight = .flying; browser.select(t)
            Task {
                try? await Task.sleep(for: .milliseconds(20))
                hero?.to = whole
                withAnimation(.easeOut(duration: 0.3)) { browser.grid = false }
                try? await Task.sleep(for: .seconds(0.62))
                flight = .landed      // the real page is underneath now, exactly where its picture is
                try? await Task.sleep(for: .milliseconds(50))
                withAnimation(.easeOut(duration: 0.22)) { hero = nil } completion: { flight = .none }
            }
        } else { browser.select(t); withAnimation(.spring(duration: 0.45)) { browser.grid = false } }
    }
    private func closeGrid() { choose(browser.current) }

    // MARK: Screenshots

    private func stage() {
        guard let s = Demo.screen else { return }
        style.welcomed = s != "welcome"; style.here = UserDefaults.standard.string(forKey: "without") == nil; if style.here { style.hubAsk = true }
        if let v = UserDefaults.standard.string(forKey: "veilstyle"), let n = Int(v) { style.veil = VeilStyle(rawValue: n) ?? .clouds }
        if let m = UserDefaults.standard.string(forKey: "look").flatMap(MarkLook.init) { style.marks = m }
        let page = UserDefaults.standard.string(forKey: "page").flatMap(URL.init) ?? URL(string: "https://en.m.wikipedia.org/wiki/Cumulus_cloud")!
        switch s {
        case "page", "ask", "veil", "reader", "menu", "talk": browser.go(page)
            if s == "ask" { after(9) { browser.asking = true } }
            if s == "talk" { after(9) { browser.seed = .summary; browser.asking = true } }
            if s == "reader" { after(9) { Task { if let a = await browser.current.read() { browser.sheet = .reader(a) } } } }
        case "pull": browser.go(page); after(10) { withAnimation(.easeOut(duration: 0.3)) { browser.current.pull = UserDefaults.standard.double(forKey: "at") } }
        case "island": browser.go(page); after(10) { withAnimation(.spring(duration: 0.35)) { browser.current.refreshing = true } }
        case "melt": browser.go(page); after(10) { for i in 0...20 { try? await Task.sleep(for: .milliseconds(16)); riseTabs(UserDefaults.standard.double(forKey: "at") * Double(i) / 20) } }
        case "pour":        // out by a tap and back, then drawn out slowly with a finger
            if UserDefaults.standard.string(forKey: "page") != "none" { browser.go(page) }
            after(10) {
                openGrid(browser.stack); try? await Task.sleep(for: .seconds(3.5)); choose(browser.current); try? await Task.sleep(for: .seconds(3))
                for i in 0...70 { riseTabs(CGFloat(i) / 100); try? await Task.sleep(for: .milliseconds(20)) }
                dropTabs(true, 0)
            }
        case "private":
            browser.new(private: true)
            if UserDefaults.standard.string(forKey: "page") != nil { browser.go(page) }
            if UserDefaults.standard.bool(forKey: "cards") { after(10) { openGrid(browser.stack) } }
        case "drain": after(8) { browser.new(private: true); try? await Task.sleep(for: .seconds(3)); browser.go(page); try? await Task.sleep(for: .seconds(8)); openGrid(browser.stack); try? await Task.sleep(for: .seconds(3)); browser.showsPrivate = false }
        case "trail": browser.go(page); after(16) { browser.current.load(URL(string: "https://example.org")!) }
        case "search": after(1.5) { withAnimation(.spring) { browser.searching = true }; browser.draft = "cloud" }
        case "tabs":
            Task {      // one at a time, so every card has a picture
                for u in ["https://en.m.wikipedia.org/wiki/Aurora", "https://www.nasa.gov", "https://en.m.wikipedia.org/wiki/Coral_reef", "https://news.ycombinator.com", "https://en.m.wikipedia.org/wiki/Cumulus_cloud"] {
                    browser.insert(WebTab(url: URL(string: u)!, title: ""), after: nil, show: true); try? await Task.sleep(for: .seconds(5))
                }
                browser.select(browser.tabs[max(browser.tabs.count - 2, 0)]); try? await Task.sleep(for: .seconds(2)); openGrid(browser.stack)
            }
        case "library": if UserDefaults.standard.string(forKey: "part") == "bookmarks" { LibrarySheet.start = .bookmarks }; browser.sheet = .library
        case "themes": browser.sheet = .themes
        case "panel": browser.sheet = .panel
        case "hub": after(3) { browser.asking = true }
        case "talked":        // a conversation from this morning, picked up again
            let tower = Snap(name: "Eiffel Tower", line: "tower in Paris, France", image: URL(string: "https://upload.wikimedia.org/wikipedia/commons/thumb/8/85/Tour_Eiffel_Wikimedia_Commons_%28cropped%29.jpg/500px-Tour_Eiffel_Wikimedia_Commons_%28cropped%29.jpg")!, page: URL(string: "https://en.wikipedia.org/wiki/Eiffel_Tower")!, tall: true)
            let c = Library.shared.chats.first ?? Chat(id: UUID(), date: .now, lines: [.init(ask: "What is the Eiffel Tower?", reply: "The **Eiffel Tower** is an iron lattice tower in Paris, France. It is named after the engineer Gustave Eiffel, whose company built it from 1887 to 1889.", links: [.init(url: tower.page, title: "Eiffel Tower - Wikipedia")], snap: tower, looked: true)])
            after(3) { browser.resume(c) }
        case "poke":        // tapped until he falls over, then made up with
            after(5) { for _ in 0..<13 { marvin.poke(CGPoint(x: 0, y: 0)); try? await Task.sleep(for: .milliseconds(420)) }; try? await Task.sleep(for: .seconds(9)); marvin.pet() }
        case "customize": browser.sheet = .customize
        case "photo": Task { if let i = UIImage(named: "home-peaks"), let id = await Photos.shared.add(i) { style.mode = .one; style.worldID = id } }
        case "settings": browser.sheet = .settings
        case "backup": browser.sheet = .backup
        case "brief": let b = Brief("why do clouds float"); browser.briefing = b
        default: break
        }
    }
    private func after(_ s: Double, _ f: @escaping () async -> Void) { Task { try? await Task.sleep(for: .seconds(s)); await f() } }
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
            .animation(.spring(duration: 0.62, bounce: 0.10), value: hero.to)
            .allowsHitTesting(false)
    }
}

/// A tab as it was last seen, filling the screen, for sliding past.
struct TabPeek: View {
    var tab: WebTab?
    var full: CGSize
    var safe: UIEdgeInsets
    private var room: Room { Room(full: full, safe: safe) }
    var body: some View {
        let own = room.broad ? room.half : room.mid, size = room.broad ? min(full.width * 0.42, full.height * 0.58, 400) : min(room.area.width * 0.92, full.height * 0.46, 400), at = full.height * (room.broad || room.low ? 0.46 : RootView.perch)
        ZStack(alignment: .top) {
            if let tab, tab.url != nil {
                tab.isPrivate ? Style.shared.pane : tab.edge.map { Color($0) } ?? tab.tint.map { Color($0) } ?? (tab.light ? .white : Color(0x121212))
                if let i = tab.snapshot { Image(uiImage: i).resizable().scaledToFill().frame(width: room.area.width, height: max(0, full.height - safe.top), alignment: .top).clipped().position(x: room.mid, y: safe.top + max(0, full.height - safe.top) / 2) }
                else { SiteIcon(url: tab.url, size: 72).frame(maxHeight: .infinity) }
            } else {
                WorldPicture(world: Style.shared.world, tall: true, wide: room.broad).frame(width: full.width, height: full.height).clipped()
                if tab?.isPrivate ?? Browser.shared.isPrivate { PrivateMark().position(x: own, y: at) } else if Style.shared.here {
                MarvinStill(look: Look()).foregroundStyle(Style.shared.chosen ?? Color(Style.shared.world.ink)).frame(width: size, height: size)
                    .position(x: own, y: at)
                }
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
        func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool { !(other is UIPanGestureRecognizer) }     // the new tab page follows touches of its own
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

/// Shaking the phone shakes Marvin.
extension Notification.Name { static let shaken = Notification.Name("wisp.shaken") }
extension UIWindow {
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        super.motionEnded(motion, with: event)
        if motion == .motionShake { NotificationCenter.default.post(name: .shaken, object: nil) }
    }
}

/// Every expression at once, for checking how he looks.
private struct FaceSheet: View {
    var body: some View {
        let all: [(String, Look)] = [("hello", Look()), ("love", Look(open: 0.25, blush: 1.1, eyes: .hearts, fancy: 1)), ("starry", Look(open: 0.8, eyes: .stars, fancy: 1)), ("woozy", Look(gx: 0.7, brow: 1, slant: -0.9, sweat: 1, wavy: 1)),
            ("dizzy", Look(dizzy: 1, time: 1.3, whirl: 1, wavy: 1)), ("faint", Look(roll: 1.45, mouth: 0.3, ko: 1, whirl: 1, tongue: 0.9)), ("huff", Look(gx: -1, yaw: -0.3, openL: 0.72, openR: 0.72, mouth: -0.65, brow: 1, slant: 1)), ("cry", Look(openL: 0.25, openR: 0.25, mouth: -0.9, open: 0.4, time: 2.4, brow: 1, slant: -1, tear: 1)),
            ("sneeze", Look(squash: -0.1, openL: 0.1, openR: 0.1, mouth: 0, open: 0.5, brow: 1, slant: -0.6)), ("yawn", Look(openL: 0, openR: 0, mouth: 0.05, open: 1.1)), ("cool", Look(roll: 0.09, shades: 1)), ("sing", Look(roll: 0.12, smileL: 1, smileR: 1, mouth: 0.35, open: 0.7, time: 1.2, notes: 1)),
            ("blep", Look(roll: 0.12, smileR: 1, mouth: 0.95, tongue: 1)), ("aha", Look(gy: 0.9, wide: 1, mouth: 1, open: 0.75, brow: 1)), ("shrug", Look(gx: 0.7, gy: 0.6, roll: 0.14, mouth: -0.18, brow: 1, slant: -0.7)), ("worry", Look(mouth: -0.35, brow: 1, slant: -1, sweat: 1))]
        return ZStack { Color(0xF3ECE2).ignoresSafeArea(); LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 0) { ForEach(all, id: \.0) { n, l in VStack(spacing: 0) { MarvinStill(look: l).foregroundStyle(Color(0x2B2440)).frame(width: 124, height: 118); Text(n).font(.caption).foregroundStyle(.black) } } } }
    }
}
