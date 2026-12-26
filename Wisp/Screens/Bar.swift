import SwiftUI

/// The glass bar at the bottom. It holds the address, opens into search, shrinks out of the way while you read,
/// and pours itself into the tab cards. It is one piece of glass the whole time: buttons sink into it and bud out of it, but nothing is ever swapped.
struct Bar: View {
    @Binding var panelTop: CGFloat
    var deck: Deck
    var full: CGSize
    var safe: UIEdgeInsets
    var openGrid: (CGRect?) -> Void
    var rise: (CGFloat) -> Void
    var drop: (Bool, CGFloat) -> Void
    @State private var browser = Browser.shared
    @State private var words: [String] = []
    @State private var drag: CGFloat = 0
    @State private var upward: Bool?         // which way this swipe is going
    @FocusState private var typing: Bool
    @State private var began = Date.distantPast
    private var style: Style { .shared }
    private var room: Room { Room(full: full, safe: safe) }

    var body: some View {
        let searching = browser.searching, home = browser.atStart, small = browser.collapsed && !home && !searching && !browser.grid && !browser.rising
        ZStack(alignment: .bottom) {
            if searching {
                Rectangle().fill(.ultraThinMaterial).opacity(home ? 0.35 : 0.94).ignoresSafeArea()
                    .contentShape(.rect).onTapGesture { cancel() }.transition(.opacity)
                    .accessibilityLabel("Close search").accessibilityAddTraits(.isButton)
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    Matches(draft: browser.draft, words: Array(words.prefix(room.sided ? 3 : 4)), few: room.sided) { fill in browser.draft = fill }
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { panelTop = $0 }
                }
                .frame(maxWidth: room.broad ? 548 : .infinity).frame(maxWidth: .infinity)
                .padding(.bottom, 72).padding(.leading, room.left).padding(.trailing, room.right)
                .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
            }
            liquid(home: home, small: small, searching: searching)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        .springs(.spring(duration: 0.5, bounce: 0.22), on: searching)
        .springs(.spring(duration: 0.55, bounce: 0.26), on: small)
        .springs(.spring(duration: 0.5, bounce: 0.22), on: home)
        .ignoresSafeArea(searching ? [] : .keyboard, edges: .bottom)
        .ignoresSafeArea(.container, edges: room.sided ? .horizontal : [])        // the buttons stand in the column, beside the safe area
        .onChange(of: searching) { _, on in
            if on { Sounds.shared.open(); Haptics.shared.soft(); focus() } else { typing = false; words = [] }
        }
        .onAppear { if browser.searching { focus() } }      // the bar can arrive already searching, from the tab cards
        .onChange(of: typing) { _, on in if !on, browser.searching, -began.timeIntervalSinceNow > 1 { Task { try? await Task.sleep(for: .milliseconds(150)); if !typing, browser.searching { cancel() } } } }
        .onChange(of: browser.draft) { _, d in if browser.searching { Sounds.shared.key(); guess(d) } }
        .task(id: browser.draft) {
            let q = browser.draft.trimmingCharacters(in: .whitespaces)
            guard searching, !q.isEmpty, style.suggestions, !browser.isPrivate else { words = []; return }
            try? await Task.sleep(for: .milliseconds(140))
            guard !Task.isCancelled else { return }
            let found = await Suggest.fetch(q, engine: style.engine)
            if !Task.isCancelled { withAnimation(.spring(duration: 0.35)) { words = found } }
        }
    }

    /// Everything made of glass, in one container so the pieces flow together by themselves.
    private func liquid(home: Bool, small: Bool, searching: Bool) -> some View {
        let sided = room.sided, tab = browser.current, away = small && !sided || searching, size: CGFloat = small && !sided ? 30 : 52, t = deck.turn.x
        func ease(_ a: Double, _ b: Double) -> Double { Deck.smooth(a, b, t) }
        let grid = browser.grid, private_ = browser.showsPrivate, tapped = (deck.origin?.width ?? 99) < 60
        // The everyday buttons sink into the bar first. Once the card has let go, the buttons for the cards bud back out.
        let back: Double = home || away ? 0 : 1 - ease(0, 0.26), specs = away ? 0 : ease(0.66, 0.98), first = max(back, specs)
        let stack: Double = away ? 0 : 1 - (tapped ? ease(0.12, 0.50) : ease(0, 0.24)), last: Double = away ? 0 : max(1 - ease(0, 0.26), ease(0.66, 0.98))
        let iconOut = 1 - ease(0, 0.14), iconIn = ease(0.80, 1), later = t > 0.5
        let solid: Double = (home ? 0 : style.hushed ? 0.88 : small ? 0.55 : 0.32) * (1 - ease(0, 0.6)), open = browser.tabs(private: browser.isPrivate).count
        // Glass this close together runs into one piece. While a card is being drawn out it reaches further, which is what makes the neck.
        let reach: CGFloat = 9 + (deck.pouring ? 38 * ease(0.01, 0.12) * (1 - ease(0.84, 0.99)) : 10 * ease(0, 0.2) * (1 - ease(0.8, 1)))
        return GlassEffectContainer(spacing: reach) {
            ZStack(alignment: .bottom) {
                if deck.pouring {
                    let shape = DeckShape(full: full, safe: safe), f = deck.form(0, shape), rim = 4 * (1 - ease(0.84, 0.98)), r = f.rect.insetBy(dx: -rim, dy: -rim)
                    GeometryReader { g in
                        let o = g.frame(in: .global).origin
                        Color.clear.frame(width: r.width, height: r.height)
                            .glassEffect(.regular.tint(style.pane.opacity(solid)), in: RoundedRectangle(cornerRadius: f.corner + rim, style: .continuous))
                            .offset(x: r.minX - o.x, y: r.minY - o.y)
                    }
                    .allowsHitTesting(false).accessibilityHidden(true).transition(.identity)
                }
                if sided {
                    // iPhone Duo keeps its clock in a column down one side. The buttons stand at the foot of it, and the page has the rest to itself.
                    VStack(spacing: 0) {
                    Orb(icon: later ? (private_ ? "sunglasses.fill" : "sunglasses") : "chevron.left", label: grid ? (private_ ? "Show normal tabs" : "Show private tabs") : "Back", size: size, seen: later ? iconIn : iconOut, faded: away || home && !later) {
                        if grid { flip() } else { self.back(tab) }
                    }
                    .contextMenu { if !home, !away, !grid { if tab.canGoForward { Button("Forward", systemImage: "chevron.right") { tab.forward() } }; Button("New tab", systemImage: "plus") { browser.new() } } }
                    .pageGlass(.circle, solid, later && private_ ? style.accent.opacity(0.35 * iconIn) : nil).onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { if $0.width > 51, first > 0.98 { browser.flip = $0 } }
                        .melted(first, size, sided ? .bottom : .trailing)

                    Orb(icon: "square.on.square", label: "Tabs, \(open) open", size: size, badge: "\(open)", seen: tapped ? 1 - ease(0, 0.2) : iconOut, faded: away) { openGrid(browser.stack) }
                        .pageGlass(.circle, solid).onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { if deck.turn.x < 0.02 { browser.stack = $0 } }.melted(stack, size, sided ? .bottom : .leading)

                    // Marvin's seat. While he is away, or if he is switched off, it is a plain menu button.
                    Orb(icon: "ellipsis", label: seated ? "\(style.marvin) and everything else" : "Menu", size: size, seen: later ? iconIn : iconOut, faded: away || seated && !later) { seated ? self.open() : menu() }
                        .contextMenu { if !away, !grid { if seated, style.asks { Button("Sum up this page", systemImage: "text.append") { browser.seed = .summary; browser.asking = true } }; Button("Themes", systemImage: "paintpalette") { browser.sheet = .themes }; Button("Change the panel", systemImage: "square.grid.2x2") { browser.sheet = .panel }; Button("Settings", systemImage: "gearshape") { browser.sheet = .settings } } }
                        .pageGlass(.circle, solid)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { if $0.width > 51, deck.turn.x < 0.02 { browser.seat = $0 } }
                        .accessibilityIdentifier("seat").accessibilityHidden(grid)
                        .overlay { if grid { more } }
                        .melted(last, size, sided ? .bottom : .leading)
                    }
                    .padding(.bottom, -8).frame(width: room.column).frame(maxWidth: .infinity, alignment: room.trailing ? .trailing : .leading)
                    address(tab, small: small, solid: solid, t: t).frame(maxWidth: room.broad ? 520 : .infinity).frame(maxWidth: .infinity)
                        .padding(.leading, room.left + 11).padding(.trailing, room.right + 11).padding(.bottom, searching ? 10 : 2)
                } else {
                HStack(spacing: 0) {
                    Orb(icon: later ? (private_ ? "sunglasses.fill" : "sunglasses") : "chevron.left", label: grid ? (private_ ? "Show normal tabs" : "Show private tabs") : "Back", size: size, seen: later ? iconIn : iconOut, faded: away || home && !later) {
                        if grid { flip() } else { self.back(tab) }
                    }
                    .contextMenu { if !home, !away, !grid { if tab.canGoForward { Button("Forward", systemImage: "chevron.right") { tab.forward() } }; Button("New tab", systemImage: "plus") { browser.new() } } }
                    .pageGlass(.circle, solid, later && private_ ? style.accent.opacity(0.35 * iconIn) : nil).melted(first, size, .trailing)
                    address(tab, small: small, solid: solid, t: t).zIndex(1)
                    Orb(icon: "square.on.square", label: "Tabs, \(open) open", size: size, badge: "\(open)", seen: tapped ? 1 - ease(0, 0.2) : iconOut, faded: away) { openGrid(browser.stack) }
                        .pageGlass(.circle, solid).onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { if deck.turn.x < 0.02 { browser.stack = $0 } }.melted(stack, size, .leading)
                    // Marvin's seat. While he is away, or if he is switched off, it is a plain menu button.
                    Orb(icon: "ellipsis", label: seated ? "\(style.marvin) and everything else" : "Menu", size: size, seen: later ? iconIn : iconOut, faded: away || seated && !later) { seated ? self.open() : menu() }
                        .contextMenu { if !away, !grid { if seated, style.asks { Button("Sum up this page", systemImage: "text.append") { browser.seed = .summary; browser.asking = true } }; Button("Themes", systemImage: "paintpalette") { browser.sheet = .themes }; Button("Change the panel", systemImage: "square.grid.2x2") { browser.sheet = .panel }; Button("Settings", systemImage: "gearshape") { browser.sheet = .settings } } }
                        .pageGlass(.circle, solid)
                        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { if $0.width > 51, deck.turn.x < 0.02 { browser.seat = $0 } }
                        .accessibilityIdentifier("seat").accessibilityHidden(grid)
                        .overlay { if grid { more } }
                        .melted(last, size, .leading)
                }
                .frame(maxWidth: full.width > 600 && !room.low ? 600 : .infinity).padding(.horizontal, 14).padding(.bottom, searching ? 10 : 2)
                }
            }
            .frame(maxHeight: deck.pouring ? .infinity : nil, alignment: .bottom)      // only as tall as it needs to be, so it never lies over the page
        }
    }

    // MARK: While the cards are out

    private func flip() {
        Sounds.shared.toggle(!browser.showsPrivate); Haptics.shared.soft()
        withAnimation(.spring(duration: 0.45)) { browser.showsPrivate.toggle() }
    }
    private func fresh() { browser.new(private: browser.showsPrivate); withAnimation(.spring(duration: 0.5)) { browser.grid = false } }
    private var more: some View {
        let extra = browser.clutter(private: browser.showsPrivate), shape = DeckShape(full: full, safe: safe)
        return Menu {
            if !extra.isEmpty { Button("Close \(extra.count) duplicate\(extra.count == 1 ? "" : "s")", systemImage: "square.stack.3d.up") { deck.tidy(extra, shape: shape) } }
            Button("Close all", systemImage: "xmark", role: .destructive) { Sounds.shared.close(); deck.tidy(browser.tabs(private: browser.showsPrivate), shape: shape) }
            if !browser.closed.isEmpty { Section("Closed recently") { ForEach(browser.closed.prefix(6)) { c in Button(c.title) { browser.reopen(c); withAnimation { browser.grid = false } } } } }
        } label: { Color.clear.frame(width: 52, height: 52).contentShape(.circle) }.accessibilityLabel("More")
    }

    private func focus() {
        began = .now
        Task { for wait in [60, 200, 350] { try? await Task.sleep(for: .milliseconds(wait)); guard browser.searching, !typing else { return }; typing = true } }
    }
    private var seated: Bool { !browser.isHome && !browser.isPrivate && style.here && style.marvinOnPages && (browser.veil == nil || browser.veil?.opening == true) && browser.current.failure == nil }
    private func menu() { Sounds.shared.open(); Haptics.shared.soft(); if !browser.isPrivate, browser.isHome { Marvin.shared.forget() }; browser.asking = true }
    private func open() { Haptics.shared.soft(); Sounds.shared.say(.hello); Marvin.shared.forget(); Marvin.shared.play(.hop); browser.asking = true }

    private func address(_ tab: WebTab, small: Bool, solid: Double, t: Double) -> some View {
        let searching = browser.searching, home = browser.atStart, grid = browser.grid, old = 1 - Deck.smooth(0, 0.16, t), new = Deck.smooth(0.72, 0.98, t), jolt = deck.recoil.x
        return ZStack {
            if searching {
                HStack(spacing: 12) {
                    Image(systemName: "magnifyingglass").font(.system(size: 18, weight: .medium)).opacity(0.7)
                    TextField("Search or type a website", text: $browser.draft)
                        .label(18).focused($typing).keyboardType(.webSearch).textInputAutocapitalization(.never).autocorrectionDisabled().submitLabel(.go)
                        .onSubmit { let s = browser.draft; if s.isEmpty { cancel() } else { browser.submit(s) } }
                        .accessibilityIdentifier("search")
                    Button { Sounds.shared.tap(); if browser.draft.isEmpty { cancel() } else { browser.draft = "" } } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 20)).symbolRenderingMode(.hierarchical).frame(width: 40, height: 44).contentShape(.rect)
                    }.buttonStyle(Press()).accessibilityLabel(browser.draft.isEmpty ? "Close search" : "Clear")
                }
                .padding(.leading, 18).padding(.trailing, 6)
            } else {
                    HStack(spacing: 8) {
                        if home {
                            Image(systemName: browser.isPrivate ? "sunglasses" : "magnifyingglass").font(.system(size: 18, weight: .medium)).opacity(0.7)
                            Text(browser.isPrivate ? "Search privately" : style.here ? "Search or ask" : "Search").label(18).opacity(0.82)
                            Spacer(minLength: 0)
                        } else {
                            if browser.isPrivate { Image(systemName: "sunglasses").font(.system(size: small ? 12 : 15, weight: .medium)).padding(.trailing, -3).accessibilityLabel("Private") }
                            else if !tab.secure { Image(systemName: "lock.open.trianglebadge.exclamationmark").font(.system(size: 13)).foregroundStyle(.orange).accessibilityLabel("Not secure") }
                            Text(style.engine.query(in: tab.url ?? URL(filePath: "/")) ?? tab.host).label(small ? 13 : 17, .medium).lineLimit(1).minimumScaleFactor(0.82).truncationMode(.middle)
                        }
                    }
                    .padding(.leading, small ? 16 : home ? 20 : browser.isPrivate ? 12 : 16).padding(.trailing, small ? (seated && !room.sided ? 42 : 16) : home ? 20 : 38)
                    .frame(maxWidth: small ? nil : .infinity).frame(height: small ? 30 : 52)
                    .offset(x: drag * 0.5).opacity(1 - min(0.6, abs(drag) / 260))
                    .opacity(old).blur(radius: 6 * (1 - old)).offset(y: -14 * (1 - old))
                    .overlay { if t > 0.6 { Label(browser.showsPrivate ? "New private tab" : "New tab", systemImage: "plus").label(17, .semibold).foregroundStyle(style.onAccent).fixedSize().opacity(new).blur(radius: 5 * (1 - new)).scaleEffect(0.8 + 0.2 * new) } }
                    .contentShape(.capsule)
                    .onTapGesture { grid ? fresh() : start(tab) }
                    .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton).accessibilityAction { grid ? fresh() : start(tab) }
                .accessibilityLabel(grid ? (browser.showsPrivate ? "New private tab" : "New tab") : home ? (browser.isPrivate ? "Search privately" : "Search or ask") : "Address, \(tab.host)").accessibilityValue(Demo.on ? "Reloads \(tab.refreshes)" : tab.refreshing ? "Reloading" : "").accessibilityIdentifier(grid ? "new" : "address")
                .overlay(alignment: .trailing) {
                    if !small, !home, t < 0.5 {      // reload, or stop while it loads
                        Button { if tab.loading { tab.stop() } else { Sounds.shared.phrase([9, 12], glass: true, volume: 0.24, gap: 0.07); tab.reload() } } label: {
                            Image(systemName: tab.loading ? "xmark" : "arrow.clockwise").font(.system(size: 14, weight: .semibold)).opacity(0.7).contentTransition(.symbolEffect(.replace)).frame(width: 44, height: 52).contentShape(.rect)
                        }.buttonStyle(Press()).accessibilityLabel(tab.loading ? "Stop loading" : "Reload").accessibilityIdentifier("reload").opacity(old).allowsHitTesting(t == 0).transition(.opacity)
                    }
                }
                .gesture(BarPan { pulled($0) })        // over the reload button too, so a slide can start anywhere
            }
        }
        .frame(minHeight: small ? 30 : 52)
        .fixedSize(horizontal: small, vertical: true)
        .padding(.vertical, -4 * jolt).padding(.horizontal, 3 * jolt)       // the jolt when a card lets go
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { if deck.turn.x < 0.02 { browser.address = $0; if small { browser.pill = $0 } } }
        .pageGlass(.capsule, solid, t > 0.5 ? style.accent : nil, Deck.smooth(0.58, 0.94, t))
        .overlay { LightThread(progress: tab.progress, active: tab.loading && !searching && browser.veil == nil && t < 0.1, color: Color(style.light)) }
    }

    /// Sideways slides between tabs. Up draws the tab cards out of the bar, as far as your finger goes.
    private func pulled(_ g: UIPanGestureRecognizer) {
        let p = g.translation(in: nil), v = g.velocity(in: nil)
        switch g.state {
        case .began: upward = browser.grid ? nil : v.y < 0 && abs(v.y) > abs(v.x)
        case .changed:
            guard let up = upward else { return }
            if up { rise(max(0, min(1, -p.y / 300))) } else { drag = p.x; browser.slide(p.x) }
        case .ended:
            guard let up = upward else { return }
            if up { drop(-p.y > 72 || v.y < -520, max(0, -v.y / 420)) } else { browser.letSlide(p.x, p.x + v.x * 0.2) }
            settle()
        default:        // the system took the touch away, for a call or a swipe home
            guard let up = upward else { return }
            if up { drop(false, 0) } else { browser.letSlide(0, 0) }
            settle()
        }
    }
    private func settle() { upward = nil; withAnimation(.spring(duration: 0.4, bounce: 0.3)) { drag = 0 } }

    /// Marvin turns over what you might mean, and pictures it.
    private func guess(_ d: String) {
        let q = d.trimmingCharacters(in: .whitespaces), m = Marvin.shared
        guard !browser.isPrivate, style.here else { return }
        m.keystroke()
        guard q.count > 1, q != browser.current.url?.absoluteString else { m.forget(); return }
        if let o = Order.match(q) { m.think(.init(icon: o.icon), for: nil); return }
        if let u = Address.parse(q) { m.think(.init(site: u), for: nil); return }
        if let v = Library.shared.best(q, limit: 1).first, Address.siteName(v.url).lowercased().hasPrefix(q.lowercased()) { m.think(.init(site: v.url), for: nil); return }
        let first = q.lowercased().split(separator: " ").first.map(String.init) ?? ""
        m.think(.init(icon: q.hasSuffix("?") || ["who", "what", "when", "where", "why", "how", "is", "are", "can", "does", "should", "which"].contains(first) ? "questionmark" : "magnifyingglass"), for: nil)
    }

    private func start(_ tab: WebTab) {
        if browser.collapsed { browser.collapsed = false; Haptics.shared.tick(); return }
        browser.draft = tab.url.map { style.engine.query(in: $0) ?? $0.absoluteString } ?? ""
        withAnimation(.spring(duration: 0.45, bounce: 0.2)) { browser.searching = true }
        if tab.url != nil { Task { try? await Task.sleep(for: .milliseconds(160)); UIApplication.shared.sendAction(#selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil) } }
    }
    private func cancel() {
        guard browser.searching else { return }
        Sounds.shared.close()
        withAnimation(.spring(duration: 0.45, bounce: 0.15)) { browser.searching = false }
        browser.draft = ""
    }
    private func back(_ tab: WebTab) {
        if tab.canGoBack || tab.failure != nil { Sounds.shared.phrase([9, 7], volume: 0.26, gap: 0.06); Haptics.shared.tick(); tab.back() } else { browser.toStart() }
    }
}

/// What might match as you type: go there, ask for it, places you have been, and live suggestions. The best sits nearest your thumb.
struct Matches: View {
    var draft: String
    var words: [String]
    var few = false            // on a short screen
    var fill: (String) -> Void
    private var browser: Browser { .shared }
    private var style: Style { .shared }

    var body: some View {
        let q = draft.trimmingCharacters(in: .whitespaces), typed = !q.isEmpty && q != browser.current.url?.absoluteString
        VStack(spacing: 8) {
            VStack(spacing: 0) {
                if typed {
                    ForEach(Array(words.filter { $0.lowercased() != q.lowercased() }.prefix(4).reversed()), id: \.self) { w in
                        row(icon: "magnifyingglass", title: w, detail: nil, fill: w) { browser.submit(w) }
                    }
                    ForEach(Library.shared.best(q, limit: few ? 2 : 3).reversed()) { v in
                        row(url: v.url, title: v.title, detail: Address.short(v.url)) { browser.go(v.url) }
                    }
                    if let o = Order.match(q) {
                        Button { withAnimation(.spring(duration: 0.4)) { browser.searching = false; browser.draft = "" }; o.carryOut() } label: {
                            HStack(spacing: 13) {
                                Group { if style.alone { Image(systemName: "wand.and.stars").font(.system(size: 17, weight: .medium)) } else { Face(size: 32) } }.frame(width: 30)
                                VStack(alignment: .leading, spacing: 1) { Text(o.title).label(17, .semibold).lineLimit(1); Text(style.alone ? "Do it now" : "\(style.marvin) can do this").label(13).foregroundStyle(.secondary) }
                                Spacer(minLength: 0); Image(systemName: o.icon).font(.system(size: 16, weight: .medium)).opacity(0.75)
                            }.padding(.horizontal, 16).padding(.vertical, 9).frame(minHeight: 50).contentShape(.rect)
                        }.buttonStyle(Press()).accessibilityIdentifier("order")
                    }
                    if let u = Address.parse(q) { row(icon: "arrow.up.right", title: Address.short(u), detail: "Open website") { browser.go(u) } }
                    else { row(icon: "magnifyingglass", title: q, detail: "Search \(style.engine.name)") { browser.submit(q) } }
                } else {
                    ForEach(browser.closed.prefix(1)) { c in row(icon: "arrow.uturn.backward", title: c.title, detail: "Closed recently") { withAnimation { browser.searching = false }; browser.reopen(c) } }
                    ForEach(recent.reversed()) { v in row(url: v.url, title: v.title, detail: Address.short(v.url)) { browser.go(v.url) } }
                }
            }
            .padding(.vertical, 6)
            .glassEffect(.regular.tint(Color(uiColor: .systemBackground).opacity(browser.isHome ? 0 : 0.45)), in: .rect(cornerRadius: 28, style: .continuous))
            .opacity(empty(q, typed) ? 0 : 1)

            HStack(spacing: 8) {
                if typed, !style.alone, Address.parse(q) == nil, Order.match(q) == nil {
                    Button {
                        let b = Brief(q)
                        Sounds.shared.open(); Haptics.shared.double()
                        withAnimation(.spring(duration: 0.5)) { browser.searching = false; browser.draft = ""; browser.briefing = b }
                    } label: { HStack(spacing: 8) { Face(size: 30); Text("Ask \(style.marvin)").label(16, .semibold) }.foregroundStyle(style.onAccent).padding(.leading, 10).padding(.trailing, 18).frame(height: 46).background(style.accent, in: .capsule).contentShape(.capsule) }
                    .buttonStyle(Press()).transition(.scale(scale: 0.8).combined(with: .opacity)).accessibilityIdentifier("browseForMe")
                }
                Spacer(minLength: 0)
                if !typed {
                    PasteButton(payloadType: String.self) { s in if let t = s.first { DispatchQueue.main.async { browser.submit(t) } } }.labelStyle(.titleAndIcon).buttonBorderShape(.capsule).tint(style.accent)
                }
            }
            .animation(.spring(duration: 0.35, bounce: 0.3), value: typed)
        }
        .padding(.horizontal, 14)
    }
    private var recent: [Visit] {
        guard !browser.isPrivate else { return [] }
        var seen: Set<String> = [], out: [Visit] = []
        for v in Library.shared.visits.prefix(60) where seen.insert(Address.display(v.url)).inserted { out.append(v); if out.count == 4 { break } }
        return out
    }
    private func empty(_ q: String, _ typed: Bool) -> Bool { !typed && recent.isEmpty && browser.closed.isEmpty }

    private func row(icon: String? = nil, url: URL? = nil, title: String, detail: String?, fill f: String? = nil, _ go: @escaping () -> Void) -> some View {
        HStack(spacing: 0) {
            Button { Sounds.shared.tap(); go() } label: {
                HStack(spacing: 13) {
                    Group { if let url { SiteIcon(url: url, size: 28) } else if let icon { Image(systemName: icon).font(.system(size: 16, weight: .medium)).opacity(0.75) } }.frame(width: 30)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title).label(17).lineLimit(1)
                        if let detail { Text(detail).label(13).foregroundStyle(.secondary).lineLimit(1) }
                    }
                    Spacer(minLength: 0)
                }
                .padding(.leading, 16).padding(.vertical, 9).frame(minHeight: 46).contentShape(.rect)
            }.buttonStyle(Press())
            if let f { Button { Sounds.shared.tap(); fill(f + " ") } label: { Image(systemName: "arrow.up.left").font(.system(size: 14, weight: .medium)).opacity(0.6).frame(width: 46, height: 46).contentShape(.rect) }.buttonStyle(Press()).accessibilityLabel("Edit \(f)") }
        }
        .transition(.opacity)
    }
}

private extension View {
    /// Tucks a round button inside the end of the capsule next to it, where its glass becomes part of the capsule's.
func melted(_ out: Double, _ size: CGFloat, _ edge: Edge.Set) -> some View { padding(edge, (size + 10) * out - size).allowsHitTesting(out > 0.95).accessibilityHidden(out < 0.5) }
}

/// A finger moving along the bar. Taps are left alone.
struct BarPan: UIGestureRecognizerRepresentable {
    var moved: (UIPanGestureRecognizer) -> Void
    func makeUIGestureRecognizer(context: Context) -> UIPanGestureRecognizer { let g = UIPanGestureRecognizer(); g.maximumNumberOfTouches = 1; return g }
    func handleUIGestureRecognizerAction(_ g: UIPanGestureRecognizer, context: Context) { moved(g) }
}
