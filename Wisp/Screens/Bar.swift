import SwiftUI

/// The glass bar at the bottom. It holds the address, opens into search, and shrinks out of the way while you read.
struct Bar: View {
    @Binding var panelTop: CGFloat
    var openGrid: (CGRect?) -> Void
    var rise: (CGFloat) -> Void
    var drop: (Bool, CGFloat) -> Void
    @State private var browser = Browser.shared
    @State private var words: [String] = []
    @State private var drag: CGFloat = 0
    @State private var upward: Bool?         // which way this swipe is going
    @State private var moved = false         // a touch that has travelled is a swipe, anything else is a tap
    @GestureState private var touching = false
    @FocusState private var typing: Bool
    @State private var began = Date.distantPast
    private var style: Style { .shared }

    var body: some View {
        let tab = browser.current, searching = browser.searching, home = browser.atStart, small = browser.collapsed && !home && !searching
        ZStack(alignment: .bottom) {
            if searching {
                Rectangle().fill(.ultraThinMaterial).opacity(home ? 0.35 : 0.94).ignoresSafeArea()
                    .contentShape(.rect).onTapGesture { cancel() }.transition(.opacity)
                    .accessibilityLabel("Close search").accessibilityAddTraits(.isButton)
            }
            VStack(spacing: 10) {
                Spacer(minLength: 0)
                if searching {
                    Matches(draft: browser.draft, words: words) { fill in browser.draft = fill }
                        .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { panelTop = $0 }
                        .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
                }
                let away = small || searching, size: CGFloat = small ? 30 : 52, open = browser.tabs(private: browser.isPrivate).count, solid: Double = home ? 0 : small ? 0.55 : 0.32
                GlassEffectContainer(spacing: 9) {      // glass this close together flows into one piece
                    HStack(spacing: 0) {
                        Orb(icon: "chevron.left", label: "Back", size: size, faded: home || away) { back(tab) }
                            .contextMenu { if !home, !away { if tab.canGoForward { Button("Forward", systemImage: "chevron.right") { tab.forward() } }; Button("New tab", systemImage: "plus") { browser.new() } } }
                            .pageGlass(.circle, solid).melted(home || away, size, .trailing)
                        address(tab, small: small).zIndex(1)
                        Orb(icon: "square.on.square", label: "Tabs, \(open) open", size: size, badge: "\(open)", faded: away) { openGrid(browser.stack) }
                            .pageGlass(.circle, solid).onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { browser.stack = $0 }.melted(away, size, .leading)
                        // Marvin's seat. While he is away, or if he is switched off, it is a plain menu button.
                        Orb(icon: "ellipsis", label: seated ? "\(style.marvin): ask, or do something with this page" : "Menu", size: size, faded: away || seated) { seated ? self.open() : menu() }
                            .contextMenu { if seated, !away { Button("All actions", systemImage: "ellipsis") { menu() }; Button("Sum up this page", systemImage: "text.append") { browser.seed = .summary; browser.asking = true } } }
                            .pageGlass(.circle, solid)
                            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { if $0.width > 51 { browser.seat = $0 } }
                            .accessibilityIdentifier("seat").melted(away, size, .leading)
                    }
                }
                .padding(.horizontal, 14)
            }
            .padding(.bottom, searching ? 10 : 2)
        }
        .springs(.spring(duration: 0.5, bounce: 0.22), on: searching)
        .springs(.spring(duration: 0.55, bounce: 0.26), on: small)
        .springs(.spring(duration: 0.5, bounce: 0.22), on: home)
        .ignoresSafeArea(searching ? [] : .keyboard, edges: .bottom)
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

    private func focus() {
        began = .now
        Task { for wait in [60, 200, 350] { try? await Task.sleep(for: .milliseconds(wait)); guard browser.searching, !typing else { return }; typing = true } }
    }
    private var seated: Bool { !browser.isHome && style.marvinOnPages && (browser.veil == nil || browser.veil?.opening == true) && browser.current.failure == nil }
    private func menu() { Sounds.shared.open(); browser.sheet = .menu }
    private func open() { Haptics.shared.soft(); Sounds.shared.say(.hello); Marvin.shared.forget(); Marvin.shared.play(.hop); browser.asking = true }

    private func address(_ tab: WebTab, small: Bool) -> some View {
        let searching = browser.searching, home = browser.atStart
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
                            Image(systemName: "magnifyingglass").font(.system(size: 18, weight: .medium)).opacity(0.7)
                            Text("Search or ask").label(18).opacity(0.82)
                            Spacer(minLength: 0)
                        } else {
                            if browser.isPrivate { Image(systemName: "sunglasses").font(.system(size: small ? 11 : 14)) }
                            else if !tab.secure { Image(systemName: "lock.open.trianglebadge.exclamationmark").font(.system(size: 13)).foregroundStyle(.orange).accessibilityLabel("Not secure") }
                            Text(style.engine.query(in: tab.url ?? URL(filePath: "/")) ?? tab.host).label(small ? 13 : 17, .medium).lineLimit(1).minimumScaleFactor(0.82).truncationMode(.middle)
                        }
                    }
                    .padding(.leading, small ? 16 : home ? 20 : 16).padding(.trailing, small ? (seated ? 42 : 16) : home ? 20 : 38)
                    .frame(maxWidth: small ? nil : .infinity).frame(height: small ? 30 : 52)
                    .offset(x: drag * 0.5).opacity(1 - min(0.6, abs(drag) / 260))
                    .contentShape(.capsule)
                    .gesture(touch(tab))
                    .onChange(of: touching) { _, on in if !on { letGo() } }
                    .accessibilityElement(children: .ignore).accessibilityAddTraits(.isButton).accessibilityAction { start(tab) }
                .accessibilityLabel(home ? "Search or ask" : "Address, \(tab.host)").accessibilityValue(Demo.on ? "Reloads \(tab.refreshes)" : tab.refreshing ? "Reloading" : "").accessibilityIdentifier("address")
                .overlay(alignment: .trailing) {
                    if !small, !home {      // reload, or stop while it loads
                        Button { if tab.loading { tab.stop() } else { Sounds.shared.phrase([9, 12], glass: true, volume: 0.24, gap: 0.07); tab.reload() } } label: {
                            Image(systemName: tab.loading ? "xmark" : "arrow.clockwise").font(.system(size: 14, weight: .semibold)).opacity(0.7).contentTransition(.symbolEffect(.replace)).frame(width: 44, height: 52).contentShape(.rect)
                        }.buttonStyle(Press()).accessibilityLabel(tab.loading ? "Stop loading" : "Reload").accessibilityIdentifier("reload").transition(.opacity)
                    }
                }
            }
        }
        .frame(minHeight: small ? 30 : 52)
        .fixedSize(horizontal: small, vertical: true)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { browser.address = $0; if small { browser.pill = $0 } }
        .pageGlass(.capsule, home ? 0 : small ? 0.55 : 0.32)
        .overlay { LightThread(progress: tab.progress, active: tab.loading && !searching && browser.veil == nil, color: Color(style.light)) }
    }

    /// One gesture for everything the address does, so a tap can't be mistaken for a swipe or lost to one.
    /// Sideways slides between tabs. Up draws the tab cards out of the bar, as far as your finger goes.
    private func touch(_ tab: WebTab) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .updating($touching) { _, on, _ in on = true }
            .onChanged { g in
                let x = g.translation.width, y = g.translation.height
                if !moved { if hypot(x, y) < 10 { return }; moved = true; upward = -y > abs(x) }
                if upward == true { rise(max(0, min(1, (-y - 8) / 300))) } else { drag = x; browser.slide(x) }
            }
            .onEnded { g in
                let x = g.translation.width, y = g.translation.height
                guard moved else { start(tab); return }
                withAnimation(.spring(duration: 0.4, bounce: 0.3)) { drag = 0 }
                if upward == true { drop(-y > 76 || -g.predictedEndTranslation.height > 190, max(0, -g.velocity.height / 420)) } else { browser.letSlide(x, g.predictedEndTranslation.width) }
                moved = false; upward = nil
            }
    }
    /// The system can take a touch away halfway, for a call or a swipe home. Everything goes back to where it was.
    private func letGo() {
        guard moved else { return }
        if upward == true { drop(false, 0) } else { browser.letSlide(0, 0) }
        withAnimation(.spring(duration: 0.4, bounce: 0.3)) { drag = 0 }
        moved = false; upward = nil
    }

    /// Marvin turns over what you might mean, and pictures it.
    private func guess(_ d: String) {
        let q = d.trimmingCharacters(in: .whitespaces), m = Marvin.shared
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
                    ForEach(Library.shared.best(q, limit: 3).reversed()) { v in
                        row(url: v.url, title: v.title, detail: Address.short(v.url)) { browser.go(v.url) }
                    }
                    if let o = Order.match(q) {
                        Button { withAnimation(.spring(duration: 0.4)) { browser.searching = false; browser.draft = "" }; o.carryOut() } label: {
                            HStack(spacing: 13) {
                                Face(size: 32).frame(width: 30)
                                VStack(alignment: .leading, spacing: 1) { Text(o.title).label(17, .semibold).lineLimit(1); Text("\(style.marvin) can do this").label(13).foregroundStyle(.secondary) }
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
                if typed, Address.parse(q) == nil, Order.match(q) == nil {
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
    func melted(_ on: Bool, _ size: CGFloat, _ edge: Edge.Set) -> some View { padding(edge, on ? -size : 10).allowsHitTesting(!on).accessibilityHidden(on) }
}
