import SwiftUI

/// Open tabs, laid out as sheets on the marbled desk. Close one and it's crumpled and thrown away.
struct DeskView: View {
    var paper: Paper
    var safe: UIEdgeInsets
    var full: CGSize
    var hidden: UUID?
    @Binding var cards: [UUID: CGRect]
    var open: (Tab) -> Void
    @State private var browser = Browser.shared
    @State private var going: Set<UUID> = []
    @State private var query = ""
    @State private var finding = false
    @FocusState private var focus: Bool

    private var tabs: [Tab] {
        let all = browser.tabs(private: browser.privateDesk).filter { !$0.isHome || browser.tabs(private: browser.privateDesk).count == 1 || $0.id == browser.currentID }
        guard finding, !query.isEmpty else { return all }
        return all.filter { $0.name.localizedCaseInsensitiveContains(query) || $0.host.localizedCaseInsensitiveContains(query) }
    }

    var body: some View {
        let list = tabs, columns = full.width > 700 ? 4 : 2
        ZStack(alignment: .bottom) {
            Color.black.opacity(paper.dark ? 0.25 : 0.10)
            ScrollViewReader { reader in
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18), count: columns), spacing: 22) {
                        ForEach(list) { t in
                            CardView(tab: t, paper: paper, width: (full.width - 40 - 18 * CGFloat(columns - 1)) / CGFloat(columns) - 14, screen: full.width, current: t.id == browser.currentID, going: going.contains(t.id), open: { open(t) }, close: { crumple(t) })
                                .opacity(hidden == t.id ? 0 : 1)
                                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { cards[t.id] = $0 }
                                .draggable(t.id.uuidString) { StampView(mark: Mark(url: t.url ?? URL(string: "https://home")!, title: t.name), paper: paper, seed: 1).frame(width: 90) }
                                .dropDestination(for: String.self) { ids, _ in if let s = ids.first, let id = UUID(uuidString: s) { browser.move(id, before: t.id); Sounds.shared.rustle() }; return true }
                                .transition(.asymmetric(insertion: .scale(scale: 0.8).combined(with: .opacity), removal: .identity))
                                .id(t.id)
                        }
                    }
                    .padding(.horizontal, 20).padding(.top, safe.top + 74).padding(.bottom, safe.bottom + 110)
                    if list.isEmpty { empty }
                }
                .scrollIndicators(.hidden)
                .onAppear { if let id = browser.currentID { reader.scrollTo(id, anchor: .center) } }
            }
            header.frame(maxHeight: .infinity, alignment: .top)
            controls
        }
        .foregroundStyle(paper.words)
        .animation(.spring(duration: 0.45, bounce: 0.2), value: list.map(\.id))
        .onDisappear { cards = [:] }
        .onReceive(NotificationCenter.default.publisher(for: .init("deckle.crumple"))) { _ in for (i, t) in tabs.prefix(3).enumerated() { Task { try? await Task.sleep(for: .seconds(Double(i) * 0.9)); crumple(t) } } }
    }

    private var header: some View {
        HStack(spacing: 10) {
            if finding {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Find a tab", text: $query).focused($focus).autocorrectionDisabled().submitLabel(.done)
                    Button { finding = false; query = ""; focus = false } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.tertiary) }.accessibilityLabel("Stop finding")
                }
                .font(.plain(16)).foregroundStyle(.primary).padding(.horizontal, 16).frame(height: 44).glassEffect(.regular.interactive(), in: .capsule)
            } else {
                Picker("Which tabs", selection: Binding(get: { browser.privateDesk }, set: { p in Sounds.shared.page(); withAnimation(.easeInOut(duration: 0.3)) { browser.privateDesk = p } })) {
                    Text("Tabs").tag(false); Text("Private").tag(true)
                }
                .pickerStyle(.segmented).frame(width: 190).padding(5).glassEffect(.regular, in: .capsule)
                Spacer()
                if browser.tabs(private: browser.privateDesk).count > 5 { Knob(icon: "magnifyingglass", label: "Find a tab", size: 44) { withAnimation(.spring) { finding = true }; focus = true }.glassEffect(.regular.interactive(), in: .circle) }
                Menu {
                    if !browser.closed.isEmpty { Menu("Recently closed", systemImage: "clock.arrow.circlepath") { ForEach(browser.closed.prefix(12)) { c in Button(c.title.isEmpty ? Address.display(c.url) : c.title) { browser.reopen(c) } } } }
                    Button("Bookmark every tab", systemImage: "bookmark") {
                        let f = "Tabs, " + Date.now.formatted(.dateTime.day().month(.abbreviated)); var n = 0
                        for t in browser.tabs(private: false) { if let u = t.url, Library.shared.marked(u) == nil { Library.shared.marks.insert(Mark(url: u, title: t.name, folder: f), at: 0); n += 1 } }
                        Sounds.shared.stamp(); browser.toast = Toast(text: n == 1 ? "1 bookmark added" : "\(n) bookmarks added", icon: "bookmark.fill")
                    }
                    Button("Close every tab", systemImage: "xmark", role: .destructive) { closeAll() }
                } label: { Image(systemName: "ellipsis").font(.system(size: 16, weight: .medium)).foregroundStyle(.primary).frame(width: 44, height: 44).contentShape(.circle) }
                    .glassEffect(.regular.interactive(), in: .circle).accessibilityLabel("More")
            }
        }
        .padding(.horizontal, 16).padding(.top, safe.top + 8)
    }

    private var controls: some View {
        GlassEffectContainer(spacing: 10) {
            HStack(spacing: 12) {
                Knob(icon: "scissors", label: "Shred everything", size: 52) { Task { if await Ask.confirm("Shred everything?", "This closes every tab and deletes your history, cookies and website data. Bookmarks and saved articles stay.", yes: "Shred") { browser.shredAll() } } }.glassEffect(.regular.interactive(), in: .circle)
                Button { browser.newTab(private: browser.privateDesk) } label: { Image(systemName: "plus").font(.system(size: 22, weight: .medium)).foregroundStyle(paper.onSpot).frame(width: 92, height: 56).contentShape(.capsule) }
                    .glassEffect(.regular.tint(paper.spot).interactive(), in: .capsule).accessibilityLabel(browser.privateDesk ? "New private tab" : "New tab")
                Knob(icon: "checkmark", label: "Done", size: 52) { done() }.glassEffect(.regular.interactive(), in: .circle)
            }
        }
        .padding(.bottom, max(safe.bottom - 2, 14))
    }
    private var empty: some View {
        VStack(spacing: 8) {
            Text(finding ? "No tab matches" : browser.privateDesk ? "No private tabs" : "A clear desk").font(.title(24))
            if browser.privateDesk, !finding { Text("Private tabs leave nothing behind on this phone.").font(.body(15)).foregroundStyle(paper.quiet) }
        }
        .multilineTextAlignment(.center).padding(26).onSheet(paper, seed: 6).padding(.top, 90)
    }

    private func done() {
        if let c = browser.current, c.isPrivate == browser.privateDesk { open(c) } else if let t = browser.tabs(private: browser.privateDesk).last { open(t) } else { browser.newTab(private: browser.privateDesk) }
    }
    private func crumple(_ t: Tab) {
        guard going.insert(t.id).inserted else { return }
        Sounds.shared.crumple(); Touch.shared.crumple()
        Task { try? await Task.sleep(for: .seconds(0.78)); browser.close(t); going.remove(t.id) }
    }
    private func closeAll() {
        let list = browser.tabs(private: browser.privateDesk)
        Task {
            for t in list.reversed().prefix(8) { crumple(t); try? await Task.sleep(for: .seconds(0.07)) }
            try? await Task.sleep(for: .seconds(0.75))
            for t in list where browser.tabs.contains(where: { $0.id == t.id }) { browser.close(t) }
        }
    }
}

struct CardView: View {
    var tab: Tab
    var paper: Paper
    var width: CGFloat
    var screen: CGFloat
    var current: Bool
    var going: Bool
    var open: () -> Void
    var close: () -> Void
    @State private var slide: CGFloat = 0
    @State private var squash = 0.0
    @State private var fall = false

    var body: some View {
        var c = Chance(tab.id.uuid.0)
        let turn = c.next(-1.5, 1.5), seed = Int(tab.id.uuid.1) + 1, edge = DeckleEdge(seed: seed, rough: 1.7)
        return VStack(spacing: 0) {
            HStack(spacing: 7) {
                if tab.isHome { Image(systemName: "sparkles").font(.system(size: 12)).frame(width: 18) } else { SiteIcon(url: tab.url, size: 18) }
                Text(tab.name).font(.system(size: 13, weight: .semibold, design: .serif)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.leading, 11).padding(.trailing, 32).frame(height: 38)
            Group {
                if tab.isHome { if let i = Marble.picture(paper, size: CGSize(width: 170, height: 190), zoom: 0.62) { Image(uiImage: i).resizable().scaledToFill() } }
                else { Color(hex: tab.ground).overlay(alignment: .top) { if let i = tab.snapshot { Image(uiImage: i).resizable().frame(width: width, height: width * i.size.height / max(i.size.width, 1)).offset(y: -tab.topInset * width / max(screen, 1)) } else { SiteIcon(url: tab.url, size: 44).padding(.top, 60) } } }
            }
            .frame(height: 190).frame(maxWidth: .infinity).clipped()
            .padding(.horizontal, 7).padding(.bottom, 8)
        }
        .background { Sheet(color: paper.sheet, dark: paper.dark) }
        .clipShape(edge)
        .overlay { edge.stroke(current ? paper.spot : .white.opacity(paper.dark ? 0.12 : 0.6), lineWidth: current ? 2.4 : 0.8) }
        .overlay(alignment: .topTrailing) {
            Button(action: close) { Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(paper.quiet).frame(width: 38, height: 38).contentShape(.rect) }.accessibilityLabel("Close \(tab.name)")
        }
        .overlay(alignment: .top) { if tab.pinned { Image(systemName: "paperclip").font(.system(size: 30, weight: .medium)).foregroundStyle(paper.words.opacity(0.75)).rotationEffect(.degrees(-24)).offset(x: 34, y: -17).shadow(radius: 1, y: 1) } }
        .modifier(Crumple(t: squash, seed: Double(seed) / 300))
        .shadow(color: .black.opacity(0.24), radius: 1.5, y: 1).shadow(color: .black.opacity(0.20), radius: 11, y: 8)
        .rotationEffect(.degrees(turn + Double(slide) / 14 + (fall ? 240 : 0)))
        .scaleEffect(fall ? 0.5 : 1)
        .offset(x: slide, y: fall ? 620 : 0)
        .contentShape(.rect)
        .onTapGesture(perform: open)
        .simultaneousGesture(DragGesture(minimumDistance: 18).onChanged { v in if abs(v.translation.width) > abs(v.translation.height) * 1.4 || slide != 0 { slide = v.translation.width } }.onEnded { v in
            if abs(slide) > 86 || (abs(v.predictedEndTranslation.width) > 230 && slide != 0) { close(); withAnimation(.spring(duration: 0.4)) { slide *= 0.4 } } else { withAnimation(.spring(duration: 0.4, bounce: 0.4)) { slide = 0 } }
        })
        .contextMenu {
            Button(tab.pinned ? "Unpin" : "Pin", systemImage: tab.pinned ? "paperclip.badge.ellipsis" : "paperclip") { withAnimation(.spring) { tab.pinned.toggle() }; Browser.shared.save(); Sounds.shared.tap() }
            if let u = tab.url {
                Button("Copy link", systemImage: "link") { UIPasteboard.general.url = u }
                Button("Duplicate", systemImage: "plus.square.on.square") { Browser.shared.duplicate(tab); Browser.shared.desk = false }
            }
            Button("Close", systemImage: "xmark", role: .destructive, action: close)
        }
        .onChange(of: going) { _, g in
            guard g else { return }
            withAnimation(.easeIn(duration: 0.46)) { squash = 1 }
            withAnimation(.easeIn(duration: 0.34).delay(0.44)) { fall = true }
        }
        .accessibilityElement(children: .contain).accessibilityLabel(tab.name).accessibilityIdentifier("card")
        .accessibilityAction { open() }
    }
}
