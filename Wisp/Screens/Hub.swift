import SwiftUI
import WebKit

/// The one panel for everything: ask Marvin, use the buttons you picked, and get to the rest of the app.
struct Hub: View {
    var tab: WebTab
    var room: Room
    @Binding var top: CGFloat
    @State private var talking = false          // the conversation is open
    @State private var draft = ""
    @State private var article: Article?
    @State private var ready = false
    @State private var picked = ""
    @State private var work: Task<Void, Never>?
    @State private var down: CGFloat = 0
    @State private var on = false
    @State private var library = Library.shared
    @FocusState private var typing: Bool
    private var style: Style { .shared }
    private var browser: Browser { .shared }

    /// Where it stands from side to side. On a phone that opens like a book it keeps to one half, so the page stays in view.
    static func frame(_ r: Room) -> CGRect {
        let l = r.sided ? r.left : r.safe.left, e = r.full.width - (r.sided ? r.right : r.safe.right), w = min(e - l - 20, r.broad ? 440 : 560)
        return CGRect(x: r.broad ? e - 10 - w : (l + e - w) / 2, y: 0, width: w, height: 0)
    }

    var body: some View {
        let ask = style.asks, page = tab.url != nil, order = ask ? Order.match(draft) : nil, low = room.full.height < 620, open = talking && !tab.talk.isEmpty
        ZStack(alignment: room.broad ? .bottomTrailing : .bottom) {
            Color.black.opacity(0.10).ignoresSafeArea().onTapGesture { if typing { typing = false } else { leave() } }.accessibilityLabel("Close").accessibilityAddTraits(.isButton)
            VStack(alignment: .leading, spacing: 12) {
                Capsule().fill(style.ink.opacity(0.22)).frame(width: 38, height: 5).frame(maxWidth: .infinity).padding(.top, -8).padding(.bottom, -6).accessibilityHidden(true)
                header(ask, page, open)
                if open { talk }
                if ask {
                    if order == nil, !low { chips(open) }
                    if let order {
                        Button { let q = draft; draft = ""; if order.stays { typing = false; make(order, q) } else { leave(); order.carryOut() } } label: {
                            Label(order.title, systemImage: order.icon).label(16, .semibold).foregroundStyle(style.onAccent).padding(.horizontal, 18).frame(maxWidth: .infinity, alignment: .leading).frame(height: 46).background(style.accent, in: .capsule).contentShape(.capsule)
                        }.buttonStyle(Press()).transition(.scale(scale: 0.95).combined(with: .opacity)).accessibilityIdentifier("order")
                    }
                    field
                }
                if !typing, !open {
                    controls(page, low).transition(.opacity)
                } else if !Mind.clever, !typing, tab.talk.last?.worlds.isEmpty != false, tab.talk.last?.change == nil { Text(Mind.why).label(12).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4) }
            }
            .padding(16)
            .glassEffect(.regular.tint(style.pane.opacity(page ? 0.58 : 0.34)), in: .rect(cornerRadius: 36, style: .continuous))
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { top = $0 }
            .frame(maxWidth: room.broad ? 440 : 560)
            .padding(.horizontal, 10).padding(.bottom, 4)
            .offset(y: max(0, down))
            .animation(.spring(duration: 0.4, bounce: 0.15), value: typing)
            .animation(.spring(duration: 0.45, bounce: 0.15), value: open)
            .animation(.spring(duration: 0.35, bounce: 0.2), value: order?.title)
            .gesture(DragGesture(minimumDistance: 12).onChanged { down = $0.translation.height }.onEnded { g in if g.translation.height > 90 || g.predictedEndTranslation.height > 260 { leave() }; withAnimation(.spring) { down = 0 } })
        }
        .onChange(of: typing) { _, on in Marvin.shared.pondering = on && ask }
        .task {
            on = true
            if browser.seed == .chat { browser.seed = nil; if ask, !tab.talk.isEmpty { withAnimation(.spring(duration: 0.45)) { talking = true } } }
            guard page else { ready = true; return }
            if ask { Marvin.shared.scanning = true }
            article = await tab.read()
            if ask { picked = await Gather.screen(tab).picked }
            withAnimation(.spring) { ready = true }
            Marvin.shared.scanning = false
            guard ask, let seed = browser.seed else { browser.seed = nil; return }
            browser.seed = nil
            switch seed {
            case .summary: go(.summary)
            case .selection(let s): explain(s)
            case .link(let u, let title): peek(u, title)
            case .chat: withAnimation(.spring(duration: 0.45)) { talking = true }
            }
        }
        .onChange(of: tab.talk.filter(\.done).count) { _, _ in library.keep(tab) }
        .onChange(of: tab.talk.last?.snap) { _, _ in library.keep(tab) }
        .onChange(of: browser.seed) { _, s in if s == .chat { browser.seed = nil; withAnimation(.spring(duration: 0.45)) { talking = true } } }
        .onDisappear { library.keep(tab); work?.cancel(); let m = Marvin.shared; m.thinking = false; m.scanning = false; m.pondering = false; m.interest = nil }
    }

    // MARK: Top

    private func header(_ ask: Bool, _ page: Bool, _ open: Bool) -> some View {
        HStack(spacing: 12) {
            if ask { Color.clear.frame(width: 62, height: 48) } else if page { SiteIcon(url: tab.url, size: 46) } else { Image(systemName: browser.isPrivate ? "sunglasses" : "square.grid.2x2").font(.system(size: 21, weight: .medium)).frame(width: 46, height: 46).background(style.ink.opacity(0.08), in: .rect(cornerRadius: 14, style: .continuous)) }
            VStack(alignment: .leading, spacing: 2) {
                Text(page ? tab.name : browser.isPrivate ? "Private" : ask ? "What do you need?" : "Wisp").display(19, .semibold).lineLimit(1)
                Text(page ? facts : browser.isPrivate ? "Nothing here is remembered." : ask ? "Ask me anything." : "Everything in one place.").label(14).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.85).contentTransition(.opacity)
            }
            Spacer(minLength: 4)
            if open { round("Done talking", "chevron.down") { Sounds.shared.close(); withAnimation(.spring(duration: 0.45)) { talking = false } } }
            else if page { round("Reload", "arrow.clockwise") { leave(); tab.reload() } }
            else { round("Close", "xmark") { leave() } }
        }
        .frame(minHeight: 48)
    }
    private func round(_ title: String, _ icon: String, _ f: @escaping () -> Void) -> some View {
        Button { Sounds.shared.tap(); f() } label: { Image(systemName: icon).font(.system(size: 16, weight: .semibold)).contentTransition(.symbolEffect(.replace)).frame(width: 42, height: 42).background(style.ink.opacity(0.08), in: .circle).contentShape(.circle) }.buttonStyle(Press()).accessibilityLabel(title)
    }
    private var facts: String {
        guard ready else { return tab.host }
        var out: [String] = []
        if let a = article, a.readable { out.append("\(max(1, a.words / 230)) min read") }
        if tab.stopped > 0 { out.append("\(tab.stopped) blocked") }
        return out.isEmpty ? tab.host : out.joined(separator: ", ")
    }

    // MARK: Asking

    private var field: some View {
        HStack(spacing: 8) {
            TextField(tab.talk.isEmpty || !talking ? "Ask or tell \(style.marvin)" : "Ask more", text: $draft, axis: .vertical).label(17).lineLimit(1...4).focused($typing).submitLabel(.send)
                .onChange(of: draft) { _, d in if d.hasSuffix("\n") { draft = String(d.dropLast()); send() } else { Sounds.shared.key(); Marvin.shared.keystroke() } }
                .padding(.leading, 18).padding(.vertical, 11).accessibilityIdentifier("ask")
            Button(action: send) { Image(systemName: "arrow.up").font(.system(size: 17, weight: .bold)).foregroundStyle(style.onAccent).frame(width: 38, height: 38).background(style.accent.opacity(draft.isEmpty ? 0.35 : 1), in: .circle) }
                .buttonStyle(Press()).disabled(draft.isEmpty).padding(5).accessibilityLabel("Ask")
        }
        .background(style.ink.opacity(0.08), in: .rect(cornerRadius: 24, style: .continuous))
    }

    private var suggestions: [Mind.Idea] {
        if talking, let last = tab.talk.last {
            if !last.worlds.isEmpty { return ["Darker", "Brighter", "More colorful", "With water", "Surprise me"].map { .init(title: $0, ask: "taste:" + $0, icon: ["Darker": "moon", "Brighter": "sun.max", "More colorful": "paintpalette", "With water": "drop", "Surprise me": "shuffle"][$0]!) } }
            let new = Mind.Idea(title: "New chat", ask: "new:", icon: "square.and.pencil")
            if last.change != nil { return [new] }
            return last.done ? Mind.next + [new] : []
        }
        var out: [Mind.Idea] = []
        if !tab.talk.isEmpty { out.append(.init(title: "Back to our chat", ask: "chat:", icon: "bubble.left.and.text.bubble.right")) }
        if !picked.isEmpty { out.append(.init(title: "Explain what I selected", ask: "picked:", icon: "text.cursor")) }
        if tab.url != nil { if ready { out += Mind.ideas(article, url: tab.url, engine: style.engine) } }
        let others = browser.tabs(private: false).filter { $0.url != nil && $0.id != tab.id }.count
        if others > (tab.url == nil ? 0 : 1) { out.append(.init(title: tab.url == nil ? "Sum up my tabs" : "Compare my tabs", ask: tab.url == nil ? "What is in each of my open tabs? One short line for each." : "How does this page compare with my other tabs?", icon: "square.on.square")) }
        if tab.url == nil { out.append(.init(title: "Find me a theme", ask: "theme:", icon: "paintpalette")) }
        if tab.url == nil, !library.visits.isEmpty { out.append(.init(title: "What was I reading yesterday?", ask: "What was I reading yesterday?", icon: "clock")); out.append(.init(title: "What's new today?", ask: "brief:top news today", icon: "newspaper")) }
        return out
    }
    @ViewBuilder private func chips(_ open: Bool) -> some View {
        let list = suggestions
        if !list.isEmpty, !typing || open {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(list, id: \.self) { i in
                        Button { Sounds.shared.tap(); pick(i) } label: { Label(i.title, systemImage: i.icon).labelStyle(Chip()).label(15, .medium).padding(.horizontal, 14).frame(height: 38).background(style.ink.opacity(0.08), in: .capsule).contentShape(.capsule) }.buttonStyle(Press())
                    }
                }.padding(.horizontal, 16)
            }.scrollIndicators(.hidden).padding(.horizontal, -16).mask { LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.045), .init(color: .black, location: 0.955), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing).padding(.horizontal, -16) }
                .transition(.opacity)
        }
    }
    private struct Chip: LabelStyle { func makeBody(configuration: Configuration) -> some View { HStack(spacing: 7) { configuration.icon.font(.system(size: 13, weight: .semibold)).opacity(0.7); configuration.title } } }

    private func pick(_ i: Mind.Idea) {
        switch i.ask {
        case "new:": library.keep(tab); Haptics.shared.soft(); work?.cancel(); withAnimation(.spring(duration: 0.45)) { talking = false; tab.fresh() }
        case "chat:": withAnimation(.spring(duration: 0.45)) { talking = true }
        case "picked:": explain(picked)
        case "theme:": offer(Taste.read("something calm and pretty theme", home: true)!, "Find me a theme")
        case "taste:Surprise me": offer(.init(worlds: Array(World.all.shuffled().prefix(6)), wants: []), i.title)
        case let s where s.hasPrefix("taste:"): if let p = Taste.read(s == "taste:Darker" ? "dark theme" : s == "taste:Brighter" ? "bright theme" : s == "taste:More colorful" ? "colorful theme" : "theme with water", after: tab.talk.last?.wants ?? [], home: true) { offer(p, i.title) }
        case "task:summary": go(.summary)
        case "task:points": go(.points)
        case "task:simple": go(.simple)
        case let s where s.hasPrefix("brief:"): leave(); let b = Brief(String(s.dropFirst(6))); Haptics.shared.double(); withAnimation(.spring(duration: 0.5)) { browser.briefing = b }
        default: go(.question(i.ask), title: i.title)
        }
    }

    private var talk: some View {
        ScrollViewReader { r in
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(tab.talk) { t in TurnView(turn: t, show: show) { u in leave(); browser.insert(WebTab(url: u, title: "", isPrivate: false), after: tab, show: true) }.id(t.id) }
                    Color.clear.frame(height: 1).id("end")
                }.padding(.vertical, 4).frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: room.full.height * (typing ? 0.30 : 0.50)).fixedSize(horizontal: false, vertical: tab.talk.count == 1 && (tab.talk.last?.reply.count ?? 0) < 420)
            .onChange(of: tab.talk.last?.reply) { _, _ in r.scrollTo("end", anchor: .bottom) }
            // Finished: back to where the answer starts, so you see the photo and the first line and not the end of it.
            .onChange(of: tab.talk.last?.done) { _, d in if d == true { start(r, 0.25) } }
            .onChange(of: tab.talk.last?.snap) { _, s in if s != nil { start(r, 0.1) } }
            .onChange(of: tab.talk.count) { _, _ in Task { try? await Task.sleep(for: .seconds(0.45)); withAnimation(.easeOut(duration: 0.3)) { r.scrollTo("end", anchor: .bottom) } } }
            .onAppear { if let t = tab.talk.last, t.done { r.scrollTo(t.id, anchor: .top); start(r, 0.3) } else { r.scrollTo("end", anchor: .bottom) } }
        }
    }

    private func start(_ r: ScrollViewProxy, _ wait: Double) {
        guard let id = tab.talk.last?.id else { return }
        Task { try? await Task.sleep(for: .seconds(wait)); guard tab.talk.last?.id == id else { return }; withAnimation(.easeOut(duration: 0.35)) { r.scrollTo(id, anchor: .top) } }
    }

    // MARK: Buttons

    @ViewBuilder private func controls(_ page: Bool, _ low: Bool) -> some View {
        let list = style.quick.filter { page || !$0.needsPage && $0 != .close }.prefix(low ? 4 : QuickAction.most)
        VStack(spacing: 10) {
            if !list.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 9), count: 4), spacing: 9) {
                    ForEach(Array(list.enumerated()), id: \.element) { i, a in tile(a).arrive(i / 2, on) }
                }
            }
            if page, !low, style.hubShield || style.hubText {
                HStack(spacing: 9) { if style.hubShield { shield }; if style.hubText { size } }.arrive(4, on)
            }
            HStack(spacing: 0) {
                place("New tab", "plus") { browser.new() }
                place("Private", "sunglasses") { browser.new(private: true) }
                place("Library", "books.vertical") { browser.sheet = .library }
                place("Themes", "paintpalette") { browser.sheet = .themes }
                place("Customize", "slider.horizontal.3") { browser.sheet = .customize }
                place("Settings", "gearshape") { browser.sheet = .settings }
            }.arrive(5, on)
        }
    }
    private func tile(_ a: QuickAction) -> some View {
        let lit = a.lit(tab), off = a.off(tab, article), face = a.face(tab)
        return Button { Sounds.shared.tap(); if a.stays { withAnimation(.spring(duration: 0.3)) { a.run(tab, article) } } else { leave(quiet: true); later { a.run(tab, article) } } } label: {
            VStack(spacing: 6) { Image(systemName: face.1).font(.system(size: 20, weight: .medium)).frame(height: 25).contentTransition(.symbolEffect(.replace)); Text(face.0).label(12, .medium).lineLimit(1).minimumScaleFactor(0.75) }
                .padding(.horizontal, 4).frame(maxWidth: .infinity).frame(height: 68).foregroundStyle(lit ? AnyShapeStyle(style.onAccent) : AnyShapeStyle(style.ink))
                .background(lit ? AnyShapeStyle(style.accent) : AnyShapeStyle(style.ink.opacity(0.08)), in: .rect(cornerRadius: 20, style: .continuous)).contentShape(.rect(cornerRadius: 20))
        }
        .buttonStyle(Press()).disabled(off).opacity(off ? 0.38 : 1).accessibilityAddTraits(lit ? .isSelected : [])
        .contextMenu { Button("Change buttons", systemImage: "square.grid.2x2") { browser.sheet = .panel; leave(quiet: true) } }
    }
    private var shield: some View {
        let on = style.shields && !library.open.contains(tab.host)
        return Button {
            if !style.shields { style.shields = true; browser.applyShields() } else { if library.open.remove(tab.host) == nil { library.open.insert(tab.host) }; tab.applyRules(for: tab.url) }
            Sounds.shared.toggle(!library.open.contains(tab.host)); Haptics.shared.double(); tab.stopped = 0; tab.reload()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: on ? "shield.lefthalf.filled" : "shield.slash").font(.system(size: 21, weight: .medium)).foregroundStyle(on ? style.accent : style.ink.opacity(0.6)).contentTransition(.symbolEffect(.replace)).frame(width: 26)
                VStack(alignment: .leading, spacing: 1) { Text(on ? "Ads blocked" : "Ads allowed").label(15, .semibold).lineLimit(1); Text(on ? (tab.stopped > 0 ? "\(tab.stopped) on this page" : "Tap to allow") : "Tap to block").label(12).foregroundStyle(.secondary).lineLimit(1).contentTransition(.numericText()) }
                Spacer(minLength: 0)
            }.padding(.horizontal, 13).frame(maxWidth: .infinity).frame(height: 58).background(style.ink.opacity(0.08), in: .rect(cornerRadius: 20, style: .continuous)).contentShape(.rect)
        }.buttonStyle(Press()).accessibilityIdentifier("shield")
    }
    private var size: some View {
        func step(_ by: Double) { withAnimation(.spring(duration: 0.3)) { tab.zoom = max(0.5, min(3, ((tab.zoom + by) * 10).rounded() / 10)) }; Sounds.shared.pluck(by > 0 ? 0.6 : 0.45); Haptics.shared.tick() }
        return HStack(spacing: 0) {
            Button { step(-0.1) } label: { Image(systemName: "textformat.size.smaller").font(.system(size: 17, weight: .medium)).frame(width: 46, height: 58).contentShape(.rect) }.buttonStyle(Press()).accessibilityLabel("Smaller text")
            Button { step(1 - tab.zoom) } label: { Text("\(Int((tab.zoom * 100).rounded()))%").label(15, .semibold).monospacedDigit().contentTransition(.numericText()).frame(maxWidth: .infinity).frame(height: 58).contentShape(.rect) }.buttonStyle(Press()).accessibilityLabel("Text size \(Int((tab.zoom * 100).rounded())) percent. Tap for normal size")
            Button { step(0.1) } label: { Image(systemName: "textformat.size.larger").font(.system(size: 17, weight: .medium)).frame(width: 46, height: 58).contentShape(.rect) }.buttonStyle(Press()).accessibilityLabel("Larger text")
        }.frame(maxWidth: .infinity).background(style.ink.opacity(0.08), in: .rect(cornerRadius: 20, style: .continuous))
    }
    private func place(_ title: String, _ icon: String, _ f: @escaping () -> Void) -> some View {
        Button { Sounds.shared.tap(); leave(quiet: true); f() } label: {
            VStack(spacing: 5) { Image(systemName: icon).font(.system(size: 17, weight: .medium)).frame(width: 44, height: 44).background(style.ink.opacity(0.08), in: .circle); Text(title).label(11, .medium).lineLimit(1).minimumScaleFactor(0.8).opacity(0.8) }.frame(maxWidth: .infinity).contentShape(.rect)
        }.buttonStyle(Press()).accessibilityLabel(title)
    }

    // MARK: Doing it

    private func later(_ f: @escaping () -> Void) { Task { try? await Task.sleep(for: .seconds(0.32)); f() } }
    private func leave(quiet: Bool = false) { typing = false; if !quiet { Sounds.shared.close() }; browser.asking = false }
    private func send() {
        let q = draft.trimmingCharacters(in: .whitespacesAndNewlines); guard !q.isEmpty else { return }
        draft = ""; typing = false
        let order = Order.match(q)
        if let order, order.stays, !q.lowercased().contains("theme") { make(order, q) }
        else if let p = Taste.read(q, after: tab.talk.last?.wants ?? [], home: tab.url == nil) { offer(p, q) }
        else if let order { if order.stays { make(order, q) } else { leave(); order.carryOut() } }
        else if Mind.clever, Control.sounds(q) { Marvin.shared.thinking = true; Task { let o = await Control.guess(q); Marvin.shared.thinking = false; if let o { make(o, q) } else { go(.question(q)) } } }
        else { go(.question(q)) }
    }
    /// Changes something in the app, says what he did, and keeps the way back.
    private func make(_ o: Order, _ q: String) {
        let back = o.prepare?()
        o.run(); Haptics.shared.double(); Marvin.shared.play(.aha)
        var t = Turn(ask: q); t.reply = o.said ?? "Done."; t.done = true; if let back { t.change = Change(title: o.title, icon: o.icon, back: back) }
        withAnimation(.spring(duration: 0.45)) { tab.talk.append(t); talking = true }
    }
    /// Picks out themes and shows them.
    private func offer(_ p: Taste.Pick, _ q: String) {
        let m = Marvin.shared; var t = Turn(ask: q); t.doing = "Looking through the themes…"
        withAnimation(.spring(duration: 0.45)) { tab.talk.append(t); talking = true }
        m.thinking = true; Haptics.shared.soft()
        Task {
            try? await Task.sleep(for: .seconds(0.8)); m.thinking = false; m.play(p.worlds.isEmpty ? .shrug : .starry); Sounds.shared.keep(); Haptics.shared.double()
            guard let i = tab.talk.firstIndex(where: { $0.id == t.id }) else { return }
            withAnimation(.spring(duration: 0.45, bounce: 0.2)) { tab.talk[i].reply = Taste.words(p); tab.talk[i].worlds = p.worlds.map(\.id); tab.talk[i].wants = p.wants; tab.talk[i].done = true }
        }
    }
    /// Words picked out on the page: explained with the paragraphs around them.
    private func explain(_ words: String) {
        let short = words.count > 90 ? String(words.prefix(88)) + "…" : words
        go(.question(words.split(separator: " ").count < 6 ? "What does “\(words)” mean here?" : "Explain this part simply: “\(words.prefix(1200))”"), title: "“\(short)”")
    }
    /// A link, summed up without opening it.
    private func peek(_ u: URL, _ title: String) {
        go(.summary, title: title.isEmpty ? Address.short(u) : title) {
            guard let f = await Scout.read(.init(url: u, title: title)) else { return nil }
            return Article(title: title, by: "", site: "", lang: "", image: "", blocks: f.text.split(separator: "\n").enumerated().map { .init(t: "p", s: String($1), i: $0) })
        }
    }

    private func go(_ t: Mind.Task, title: String? = nil, elsewhere: (@MainActor () async -> Article?)? = nil) {
        work?.cancel()
        var turn = Turn(ask: title ?? t.title); turn.page = tab.url
        let tab = tab, said = tab.talk.filter(\.done), m = Marvin.shared, here = tab.url, id = turn.id
        withAnimation(.spring(duration: 0.45)) { tab.talk.append(turn); talking = true }
        Haptics.shared.soft(); library.keep(tab)
        m.interest = nil; m.scanning = false; m.thinking = true
        work = Task {
            @MainActor func change(_ f: (inout Turn) -> Void) { if let i = tab.talk.firstIndex(where: { $0.id == id }) { f(&tab.talk[i]) } }
            @MainActor func say(_ s: String) { withAnimation(.easeOut(duration: 0.25)) { change { $0.doing = s } } }
            var page: Article?
            if let elsewhere { say("Reading the link…"); page = await elsewhere() } else if tab.url != nil { page = await tab.read(fresh: true) }        // as it is now, not as it was
            if elsewhere != nil, page == nil, !Task.isCancelled {
                change { $0.reply = "That page wouldn't let me read it from here. Opening it should work."; $0.done = true }
                m.thinking = false; m.play(.shrug); return
            }
            var a = page ?? Article(title: "", by: "", site: "", lang: "", image: "", blocks: [])
            var around = Surroundings(host: elsewhere == nil ? tab.host : "", notes: style.notes), sight: Sight?, before = said.map { ($0.ask, $0.reply) }, clear = ""
            if elsewhere == nil, here != nil {
                sight = await tab.sight()
                // A shop, a cart or an app: no article, but plenty on it.
                if let s = sight, a.words < 90 || !s.goods.isEmpty && a.words < 250, s.lines.count > 3 {
                    a = Article(title: a.title.isEmpty ? s.title : a.title, by: a.by, site: a.site, lang: a.lang, image: a.image, blocks: s.lines.enumerated().map { .init(t: "p", s: $1, i: $0) }); around.loose = true
                }
            }
            if case .question(let q) = t, elsewhere == nil {
                if let n = Mind.maker(q, name: style.marvin) ?? Mind.sum(q) { change { $0.reply = n; $0.done = true }; m.thinking = false; m.play(.aha); Sounds.shared.keep(); return }
                let last = said.last, near = last == nil || last?.page == here && last?.looked != true && !(last?.reply.isEmpty ?? true)        // nothing else has come up since that "it" could be
                let need = Need.read(q, page: page != nil || sight != nil), leans = page != nil && !around.loose && near && Mind.leans(q), about = leans || !need.isDisjoint(with: [.about, .page, .here])
                let topic = around.loose ? nil : Mind.topic(a)
                // On another page now, so what was said about the last one doesn't count.
                if about { before = said.filter { $0.page == here }.map { ($0.ask, $0.reply) } }
                let named = topic.map { Mind.resolve(q, [("What is \($0)?", "")]) } ?? q
                let full = leans ? named : about ? q : Mind.whole(q, after: before); clear = full; if leans, named != q { around.meaning = named }
                if need.contains(.notes) {
                    change { $0.reply = style.notes.isEmpty ? "Nothing yet. Tell me “remember that…” and I will, only on this phone." : "You asked me to remember:\n" + style.notes.map { "- " + $0 }.joined(separator: "\n"); $0.done = true }
                    m.thinking = false; m.play(style.notes.isEmpty ? .shrug : .aha); return
                }
                if need.contains(.past) {
                    say("Looking back…")
                    try? await Task.sleep(for: .seconds(0.7))
                    let been = Mind.been(q), when = been.when.isEmpty ? "" : " from \(been.when)"
                    change { $0.reply = been.pages.isEmpty ? "I couldn't find anything\(when) in your history that fits." : been.pages.count == 1 ? "I think it was this one\(when)." : "Here's what I found\(when)."; $0.links = been.pages.map { .init(url: $0.url, title: $0.title) }; $0.done = true }
                    m.thinking = false; m.play(been.pages.isEmpty ? .shrug : .aha); if !been.pages.isEmpty { Sounds.shared.keep() }; return
                }
                if page != nil || sight != nil {
                    let s = await Gather.screen(tab); around.picked = s.picked
                    around.seen = around.loose || s.seen.count < 80 ? String((sight?.screen ?? []).joined(separator: "\n").prefix(1100)) : s.seen
                    around.sight = sight.map { $0.goods.isEmpty ? "" : $0.brief } ?? ""
                }
                if let s = sight, Deal.asked(q), about || Mind.terms(q).filter({ !["good", "bad", "deal", "price", "fair", "worth", "cheaper", "expensive", "buy", "right", "better", "best", "value", "get"].contains($0) }).isEmpty {
                    let goods = Array(s.goods.filter { $0.price != nil }.prefix(3))
                    if !goods.isEmpty {
                        guard style.lookups else { change { $0.reply = "It's \(Deal.money(goods[0].price!, goods[0].sign)) here. I can't compare it, because looking things up is turned off in Customize."; $0.done = true }; m.thinking = false; m.play(.shrug); return }
                        say(goods.count == 1 ? "Checking what others charge…" : "Checking \(goods.count) things in your cart…")
                        var deals: [Deal] = []
                        for g in goods { deals.append(await Deal.check(g, besides: tab.host)); if Task.isCancelled { return } }
                        let known = deals.contains { $0.verdict != .unsure }
                        withAnimation(.spring) { change { t in t.reply = Deal.words(deals); t.links = Array(deals.flatMap(\.others).prefix(5)).map { .init(url: $0.page.url, title: "\(Deal.money($0.price)) · \($0.page.title)") }; t.looked = !t.links.isEmpty; t.done = true } }
                        m.thinking = false; m.play(known ? .aha : .shrug); Sounds.shared.keep(); Haptics.shared.double(); return
                    }
                    if about, !s.lines.contains(where: { $0.contains("$") || $0.contains("£") || $0.contains("€") }) { change { $0.reply = "I can't see a price on this page yet. Open the product, or let the page finish loading, and ask me again."; $0.done = true }; m.thinking = false; m.play(.shrug); return }
                }
                if need.contains(.tabs) { say("Looking through your tabs…"); around.tabs = await Gather.tabs(except: tab) }
                let unsaid = page == nil && sight == nil || !Mind.covers(a, full), subject = !about ? "" : sight?.goods.count == 1 ? sight!.subject : topic ?? sight?.subject ?? a.title
                if style.lookups, !Mind.chatty(q), around.tabs.isEmpty, around.picked.isEmpty, !need.contains(.page), !need.contains(.here), need.contains(.web) || (unsaid || about && Mind.deep(q)) && (!about || Mind.facty(q) || Mind.deep(q)), !q.hasPrefix("Say that again") {
                    // He works out what you mean, and what to search for, before he goes looking.
                    say("Thinking about it…")
                    let plan = await Mind.plan(leans ? named : q, after: leans ? [] : before, page: about ? sight.map { $0.brief + "\n" + $0.screen.prefix(12).joined(separator: "\n") } ?? a.title : "", subject: subject, now: around.now)
                    guard !Task.isCancelled else { return }
                    if !plan.meaning.isEmpty { around.meaning = plan.meaning }; if !plan.meaning.isEmpty { clear = plan.meaning }
                    if let first = plan.searches.first {
                        say("Looking up “\(first.count > 34 ? String(first.prefix(32)) + "…" : first)”"); around.web = await Gather.web(plan.searches, most: 6).filter { Mind.fits($0, plan.searches + [clear]) }.prefix(4).map { $0 }
                    }
                }
                guard !Task.isCancelled else { return }
                if !around.web.isEmpty { change { $0.links = around.web; $0.looked = true } }
                say(page == nil && around.web.isEmpty && around.tabs.isEmpty ? "Thinking…" : "Reading…")
            }
            do {
                for try await r in Mind.answer(t, about: a, before: elsewhere == nil ? before : [], name: style.marvin, person: style.person, around: around) {
                    if m.thinking { m.thinking = false; m.scanning = true }
                    change { $0.reply = r.text; $0.source = elsewhere == nil ? r.source : nil }
                }
            } catch {}
            guard !Task.isCancelled else { return }
            m.thinking = false; m.scanning = false
            withAnimation(.spring) { change { $0.done = true } }
            let reply = tab.talk.first { $0.id == id }?.reply ?? "", said = reply.lowercased()
            // Who or what it turned out to be, to look at.
            if case .question(let q) = t, elsewhere == nil, !around.web.isEmpty, Mind.pictured(clear.isEmpty ? q : clear) {
                let names = [Mind.named(reply), Mind.named(clear), around.web.first { Address.display($0.url).contains("wikipedia") }.map { $0.title.replacingOccurrences(of: " - Wikipedia", with: "") }].compactMap { $0 }
                Task { for n in names.prefix(3) { if let s = await Scout.snap(n), Mind.shows(s, reply + " " + clear) { withAnimation(.spring(duration: 0.5)) { change { $0.snap = s } }; library.keep(tab); break } } }
            }
            m.play(["doesn't say", "does not say", "doesn't mention", "not sure", "couldn't find", "can't find", "doesn't seem to"].contains { said.prefix(160).contains($0) } ? .shrug : .aha); Sounds.shared.keep(); Haptics.shared.double()
        }
    }
    private func show(_ i: Int) { Sounds.shared.sweep(); tab.show(i); leave() }
}
