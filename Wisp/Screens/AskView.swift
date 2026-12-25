import SwiftUI

/// Marvin's panel: ask about the page, tell him to do something, or use the buttons.
struct AskView: View {
    var tab: WebTab
    @Binding var top: CGFloat
    struct Turn: Identifiable { let id = UUID(); var ask: String; var reply = ""; var source: Int?; var done = false }
    @State private var turns: [Turn] = []
    @State private var draft = ""
    @State private var article: Article?
    @State private var ready = false
    @State private var work: Task<Void, Never>?
    @State private var down: CGFloat = 0
    @State private var library = Library.shared
    @FocusState private var typing: Bool
    private var style: Style { .shared }
    private var browser: Browser { .shared }

    var body: some View {
        let order = Order.match(draft)
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.0001).ignoresSafeArea().onTapGesture { if typing { typing = false } else { leave() } }.accessibilityLabel("Close").accessibilityAddTraits(.isButton)
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(tab.name).display(19, .semibold).lineLimit(1)
                        Text(facts).label(14).foregroundStyle(.secondary).lineLimit(1).contentTransition(.opacity)
                    }
                    Spacer(minLength: 8)
                    Orb(icon: "xmark", label: "Close", size: 42, action: leave)
                }
                .padding(.leading, 92)

                if !turns.isEmpty {
                    ScrollViewReader { r in
                        ScrollView {
                            VStack(alignment: .leading, spacing: 18) { ForEach(turns) { t in TurnView(turn: t) { i in show(i) }.id(t.id) }; Color.clear.frame(height: 1).id("end") }.padding(.vertical, 4).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .frame(maxHeight: 340).fixedSize(horizontal: false, vertical: turns.count == 1 && (turns.last?.reply.count ?? 0) < 420)
                        .onChange(of: turns.last?.reply) { _, _ in r.scrollTo("end", anchor: .bottom) }
                    }
                }

                if ready, (article?.words ?? 0) > 30, order == nil {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(Array([Mind.Task.summary, .points, .simple].enumerated()), id: \.offset) { _, t in
                                Button { ask(t) } label: { Text(t.title).label(15, .semibold).padding(.horizontal, 16).frame(height: 42).background(style.ink.opacity(0.09), in: .capsule).contentShape(.capsule) }.buttonStyle(Press())
                            }
                        }
                    }.scrollIndicators(.hidden).scrollClipDisabled().transition(.opacity)
                }
                if let order {
                    Button { draft = ""; leave(); order.carryOut() } label: {
                        Label(order.title, systemImage: order.icon).label(16, .semibold).foregroundStyle(style.onAccent).padding(.horizontal, 18).frame(maxWidth: .infinity, alignment: .leading).frame(height: 46).background(style.accent, in: .capsule).contentShape(.capsule)
                    }.buttonStyle(Press()).transition(.scale(scale: 0.95).combined(with: .opacity)).accessibilityIdentifier("order")
                }

                HStack(spacing: 8) {
                    TextField("Ask or tell \(style.marvin)", text: $draft, axis: .vertical).label(17).lineLimit(1...4).focused($typing).submitLabel(.send)
                        .onChange(of: draft) { _, d in if d.hasSuffix("\n") { draft = String(d.dropLast()); send() } else { Sounds.shared.key(); Marvin.shared.keystroke() } }
                        .padding(.leading, 18).padding(.vertical, 12).accessibilityIdentifier("ask")
                    Button(action: send) { Image(systemName: "arrow.up").font(.system(size: 17, weight: .bold)).foregroundStyle(style.onAccent).frame(width: 40, height: 40).background(style.accent.opacity(draft.isEmpty ? 0.35 : 1), in: .circle) }
                        .buttonStyle(Press()).disabled(draft.isEmpty).padding(5).accessibilityLabel("Ask")
                }
                .background(style.ink.opacity(0.08), in: .rect(cornerRadius: 26, style: .continuous))

                if turns.isEmpty, !typing { tiles.transition(.opacity) } else if !Mind.clever, !typing { Text(Mind.why).label(12).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4) }
            }
            .padding(18)
            .glassEffect(.regular.tint(Color(uiColor: .systemBackground).opacity(0.52)), in: .rect(cornerRadius: 34, style: .continuous))
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .global).minY } action: { top = $0 }
            .padding(.horizontal, 10).padding(.bottom, 4)
            .offset(y: max(0, down))
            .animation(.spring(duration: 0.4, bounce: 0.15), value: typing)
            .animation(.spring(duration: 0.35, bounce: 0.2), value: order?.title)
            .gesture(DragGesture(minimumDistance: 12).onChanged { down = $0.translation.height }.onEnded { g in if g.translation.height > 90 || g.predictedEndTranslation.height > 260 { leave() }; withAnimation(.spring) { down = 0 } })
        }
        .onChange(of: typing) { _, on in Marvin.shared.pondering = on }
        .task {
            Marvin.shared.scanning = true
            article = await tab.read()
            withAnimation(.spring) { ready = true }
            Marvin.shared.scanning = false
            guard let seed = browser.seed else { return }
            browser.seed = nil
            switch seed {
            case .summary: ask(.summary)
            case .selection(let s): explain(s)
            case .link(let u, let title): peek(u, title)
            }
        }
        .onDisappear { work?.cancel(); let m = Marvin.shared; m.thinking = false; m.scanning = false; m.pondering = false; m.interest = nil }
    }

    private var tiles: some View {
        HStack(spacing: 8) {
            if let u = tab.url {
                let saved = library.isFavorite(u)
                tile("Share", "square.and.arrow.up") { leave(); later { share([u]) } }
                tile(saved ? "Saved" : "Bookmark", saved ? "bookmark.fill" : "bookmark") { let on = library.toggleFavorite(u, title: tab.title); Sounds.shared.keep(); Haptics.shared.double(); if on { Marvin.shared.play(.nod) } }
            }
            tile("Reader", "text.page", off: article?.readable != true) { if let a = article { leave(); later { browser.sheet = .reader(a) } } }
            tile("Find", "text.magnifyingglass") { leave(); later { tab.web?.findInteraction?.presentFindNavigator(showingReplace: false) } }
            tile("More", "ellipsis") { leave(); later { browser.sheet = .menu } }
        }
    }
    private var facts: String {
        guard ready else { return "Reading the page…" }
        var out: [String] = []
        if let a = article, a.readable { out.append("\(max(1, a.words / 230)) min read") }
        if tab.stopped > 0 { out.append("\(tab.stopped) ad\(tab.stopped == 1 ? "" : "s") and tracker\(tab.stopped == 1 ? "" : "s") stopped") }
        return out.isEmpty ? tab.host : out.joined(separator: ", ")
    }
    private func tile(_ title: String, _ icon: String, off: Bool = false, _ f: @escaping () -> Void) -> some View {
        Button { Sounds.shared.tap(); f() } label: {
            VStack(spacing: 6) { Image(systemName: icon).font(.system(size: 19)).frame(height: 24).contentTransition(.symbolEffect(.replace)); Text(title).label(12, .medium).lineLimit(1).minimumScaleFactor(0.8) }
                .frame(maxWidth: .infinity).frame(height: 64).background(style.ink.opacity(0.07), in: .rect(cornerRadius: 18, style: .continuous)).contentShape(.rect)
        }.buttonStyle(Press()).disabled(off).opacity(off ? 0.4 : 1)
    }
    private func later(_ f: @escaping () -> Void) { Task { try? await Task.sleep(for: .seconds(0.4)); f() } }
    private func leave() { typing = false; Sounds.shared.close(); browser.asking = false }
    private func send() {
        let q = draft.trimmingCharacters(in: .whitespacesAndNewlines); guard !q.isEmpty else { return }
        draft = ""; typing = false
        if let o = Order.match(q) { leave(); o.carryOut() } else { ask(.question(q)) }
    }

    /// Words picked out on the page: explained with the paragraphs around them.
    private func explain(_ words: String) {
        let short = words.count > 90 ? String(words.prefix(88)) + "…" : words
        ask(.question(words.split(separator: " ").count < 6 ? "What does “\(words)” mean here?" : "Explain this part simply: “\(words.prefix(1200))”"), title: "“\(short)”")
    }
    /// A link, summed up without opening it.
    private func peek(_ u: URL, _ title: String) {
        ask(.summary, title: title.isEmpty ? Address.short(u) : title) {
            guard let f = await Scout.read(.init(url: u, title: title)) else { return nil }
            return Article(title: title, by: "", site: "", lang: "", image: "", blocks: f.text.split(separator: "\n").enumerated().map { .init(t: "p", s: String($1), i: $0) })
        }
    }

    private func ask(_ t: Mind.Task, title: String? = nil, elsewhere: (@MainActor () async -> Article?)? = nil) {
        work?.cancel()
        let before = turns.filter(\.done).map { ($0.ask, $0.reply) }
        let turn = Turn(ask: title ?? t.title), m = Marvin.shared
        withAnimation(.spring(duration: 0.45)) { turns.append(turn) }
        Haptics.shared.soft()
        m.interest = nil; m.scanning = false; m.thinking = true
        work = Task {
            @MainActor func change(_ f: (inout Turn) -> Void) { if let i = turns.firstIndex(where: { $0.id == turn.id }) { f(&turns[i]) } }
            var page: Article?
            if let elsewhere { page = await elsewhere() } else if let article { page = article } else { page = await tab.read() }
            if elsewhere != nil, page == nil, !Task.isCancelled {
                change { $0.reply = "That page wouldn't let me read it from here. Opening it should work."; $0.done = true }
                m.thinking = false; m.play(.shake); return
            }
            let a = page ?? Article(title: tab.title, by: "", site: "", lang: "", image: "", blocks: [])
            do {
                for try await r in Mind.answer(t, about: a, before: elsewhere == nil ? before : [], name: style.marvin, person: style.person) {
                    if m.thinking { m.thinking = false; m.scanning = true }
                    change { $0.reply = r.text; $0.source = elsewhere == nil ? r.source : nil }
                }
            } catch {}
            guard !Task.isCancelled else { return }
            m.thinking = false; m.scanning = false
            withAnimation(.spring) { change { $0.done = true } }
            m.play(.nod); Sounds.shared.keep(); Haptics.shared.double()
        }
    }
    private func show(_ i: Int) { Sounds.shared.sweep(); tab.show(i); leave() }
}

struct TurnView: View {
    var turn: AskView.Turn
    var show: (Int) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(turn.ask).label(15, .semibold).foregroundStyle(.secondary)
            if turn.reply.isEmpty { Pondering() } else {
                Prose(text: turn.reply)
                if turn.done {
                    HStack(spacing: 8) {
                        if let i = turn.source { Button { show(i) } label: { Label("Show on page", systemImage: "text.magnifyingglass") } }
                        Button { UIPasteboard.general.string = turn.reply; Sounds.shared.keep(); Browser.shared.toast = Toast("Copied", icon: "doc.on.doc") } label: { Label("Copy", systemImage: "doc.on.doc") }
                    }
                    .label(14, .medium).buttonStyle(.bordered).buttonBorderShape(.capsule).transition(.opacity)
                }
            }
        }
    }
}

/// Three lights passing a thought between them.
struct Pondering: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            HStack(spacing: 7) { ForEach(0..<3) { i in let k = 0.5 + 0.5 * sin(t * 4 - Double(i) * 0.9); Circle().fill(Style.shared.accent).frame(width: 9, height: 9).scaleEffect(0.6 + 0.5 * k).opacity(0.35 + 0.65 * k).offset(y: -4 * k) } }
        }
        .frame(height: 24).accessibilityLabel("\(Style.shared.marvin) is thinking")
    }
}

/// Simple formatted text: headings, bullets, bold, and tappable source numbers.
struct Prose: View {
    var text: String
    var size: CGFloat = 17
    var cite: ((Int) -> Void)? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(Array(text.split(separator: "\n").enumerated()), id: \.offset) { _, line in
                let l = line.trimmingCharacters(in: .whitespaces)
                if l.hasPrefix("#") { Text(inline(l.trimmingCharacters(in: CharacterSet(charactersIn: "# ")))).display(size * 1.25, .semibold).padding(.top, 8).accessibilityAddTraits(.isHeader) }
                else if l.hasPrefix("- ") || l.hasPrefix("* ") || l.hasPrefix("• ") {
                    HStack(alignment: .firstTextBaseline, spacing: 11) { Circle().fill(Style.shared.accent).frame(width: 6, height: 6).offset(y: -3); Text(inline(String(l.dropFirst(2)))).label(size).lineSpacing(3) }
                } else if !l.isEmpty { Text(inline(l)).label(size).lineSpacing(4) }
            }
        }
        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        .environment(\.openURL, OpenURLAction { u in if u.scheme == "wispsource", let n = Int(u.host() ?? "") { cite?(n); return .handled }; Browser.shared.briefing = nil; Browser.shared.go(u); return .handled })
    }
    private func inline(_ s: String) -> AttributedString {
        let linked = cite == nil ? s : s.replacing(/\[(\d)\]/) { m in "[\u{2009}\(m.1)\u{2009}](wispsource://\(m.1))" }
        return (try? AttributedString(markdown: linked, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }
}

/// Browse for Me: Marvin reads several sites and writes one page.
struct BriefView: View {
    var brief: Brief
    var safe: UIEdgeInsets
    private var style: Style { .shared }
    private var browser: Browser { .shared }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(brief.question).display(33, .semibold).fixedSize(horizontal: false, vertical: true).padding(.trailing, 92).accessibilityAddTraits(.isHeader)
                if brief.stage != .done, brief.stage != .failed {
                    HStack(spacing: 12) { Pondering(); Text(status).label(17, .medium).contentTransition(.opacity).id(status).transition(.opacity) }
                }
                if !brief.sources.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 10) {
                            ForEach(Array(brief.sources.enumerated()), id: \.element.url) { i, f in
                                Button { open(f.url) } label: {
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack(spacing: 8) { SiteIcon(url: f.url, size: 24); Text(Address.display(f.url)).label(13, .medium).lineLimit(1); Spacer(minLength: 0); Text("\(i + 1)").label(12, .semibold).foregroundStyle(.secondary) }
                                        Text(f.title).label(14).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
                                    }
                                    .padding(13).frame(width: 190, alignment: .leading).glass(.rect(cornerRadius: 20, style: .continuous))
                                    .opacity(brief.stage == .reading && !brief.read.contains(f.url) ? 0.55 : 1).scaleEffect(brief.stage == .reading && !brief.read.contains(f.url) ? 0.95 : 1)
                                }.buttonStyle(Press())
                            }
                        }.padding(.horizontal, 22)
                    }.scrollIndicators(.hidden).padding(.horizontal, -22)
                }
                if !brief.text.isEmpty {
                    Prose(text: brief.text, size: 18) { n in if brief.sources.indices.contains(n - 1) { open(brief.sources[n - 1].url) } }
                        .padding(20).frame(maxWidth: .infinity, alignment: .leading).glassEffect(.regular, in: .rect(cornerRadius: 28, style: .continuous))
                        .transition(.opacity.combined(with: .offset(y: 20)))
                }
                if brief.stage == .failed {
                    Text("I couldn't find a good answer just now. A normal search may do better.").label(18).fixedSize(horizontal: false, vertical: true)
                }
                if brief.stage == .done { Text(Mind.clever ? "\(style.marvin) wrote this on your phone from the pages above. He can get things wrong, so check anything important." : Mind.why).label(13).foregroundStyle(style.soft).fixedSize(horizontal: false, vertical: true) }
            }
            .padding(.horizontal, 22).padding(.top, 18).padding(.bottom, 110)
        }
        .scrollIndicators(.hidden)
        .background { Rectangle().fill(.ultraThinMaterial).ignoresSafeArea() }
        .overlay(alignment: .bottom) {
            GlassEffectContainer(spacing: 4) {
                HStack(spacing: 10) {
                    Orb(icon: "xmark", label: "Close", size: 54) { leave() }.pageGlass(.circle, 0.6)
                    Button { let q = brief.question; leave(); browser.submit(q) } label: { Label("Search the web", systemImage: "magnifyingglass").label(17, .semibold).frame(maxWidth: .infinity).frame(height: 54).contentShape(.capsule) }.buttonStyle(Press()).pageGlass(.capsule, 0.6)
                    if brief.stage == .done { Orb(icon: "square.and.arrow.up", label: "Share", size: 54) { share([brief.question + "\n\n" + brief.text]) }.pageGlass(.circle, 0.6).transition(.scale.combined(with: .opacity)) }
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 2)
        }
        .onAppear { brief.start() }
        .animation(.spring(duration: 0.5), value: brief.stage)
    }
    private var status: String {
        switch brief.stage { case .searching: "Looking around…"; case .reading: "Reading \(brief.sources.count) pages…"; case .writing: "Writing it up…"; default: "" }
    }
    private func leave() { brief.stop(); Sounds.shared.close(); browser.briefing = nil }
    private func open(_ u: URL) { brief.stop(); browser.briefing = nil; browser.go(u) }
}
