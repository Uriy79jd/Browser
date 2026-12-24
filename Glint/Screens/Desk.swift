import SwiftUI

/// Open tabs, leaning against the lit wall as panes of glass. Close one and it shatters.
struct DeskView: View {
    var pane: Pane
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
            pane.ground.opacity(0.28)
            ScrollViewReader { reader in
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 18), count: columns), spacing: 22) {
                        ForEach(list) { t in
                            CardView(tab: t, pane: pane, width: (full.width - 40 - 18 * CGFloat(columns - 1)) / CGFloat(columns) , screen: full.width, current: t.id == browser.currentID, going: going.contains(t.id), open: { open(t) }, close: { crumple(t) }, place: { cards[t.id] = $0 })
                                .opacity(hidden == t.id ? 0 : 1)
                                .zIndex(going.contains(t.id) ? 1 : 0)
                                .draggable(t.id.uuidString) { HStack(spacing: 8) { SiteIcon(url: t.url, size: 24); Text(t.name).font(.plain(14, .semibold)).lineLimit(1) }.padding(12).background(pane.ground, in: .capsule) }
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
        .foregroundStyle(pane.words)
        .animation(.spring(duration: 0.45, bounce: 0.2), value: list.map(\.id))
        .onDisappear { cards = [:] }
        .onReceive(NotificationCenter.default.publisher(for: .init("glint.crumple"))) { _ in for (i, t) in tabs.prefix(3).enumerated() { Task { try? await Task.sleep(for: .seconds(Double(i) * 0.9)); crumple(t) } } }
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
                Knob(icon: "burst", label: "Shatter everything", size: 52) { Task { if await Ask.confirm("Shatter everything?", "This closes every tab and deletes your history, cookies and website data. Bookmarks and saved articles stay.", yes: "Shatter") { browser.shredAll() } } }.glassEffect(.clear.interactive(), in: .circle)
                Button { browser.newTab(private: browser.privateDesk) } label: { Image(systemName: "plus").font(.system(size: 22, weight: .medium)).foregroundStyle(pane.onSpot).frame(width: 92, height: 56).contentShape(.capsule) }
                    .glassEffect(.regular.tint(pane.spot.opacity(0.88)).interactive(), in: .capsule).spills("desk-new", strength: 0.6).accessibilityLabel(browser.privateDesk ? "New private tab" : "New tab")
                Knob(icon: "checkmark", label: "Done", size: 52) { done() }.glassEffect(.regular.interactive(), in: .circle)
            }
        }
        .padding(.bottom, max(safe.bottom - 2, 14))
    }
    private var empty: some View {
        VStack(spacing: 8) {
            Text(finding ? "No tab matches" : browser.privateDesk ? "No private tabs" : "No tabs open").font(.title(22))
            if browser.privateDesk, !finding { Text("Private tabs leave nothing behind on this phone.").font(.plain(15)).foregroundStyle(pane.quiet) }
        }
        .multilineTextAlignment(.center).padding(28).slab(pane).padding(.top, 90)
    }

    private func done() {
        if let c = browser.current, c.isPrivate == browser.privateDesk { open(c) } else if let t = browser.tabs(private: browser.privateDesk).last { open(t) } else { browser.newTab(private: browser.privateDesk) }
    }
    private func crumple(_ t: Tab) {
        guard going.insert(t.id).inserted else { return }
        Sounds.shared.crumple(); Touch.shared.crumple()
        guard Demo.hold == 0 else { return }
        Task { try? await Task.sleep(for: .seconds(0.86)); browser.close(t); going.remove(t.id) }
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
    var pane: Pane
    var width: CGFloat
    var screen: CGFloat
    var current: Bool
    var going: Bool
    var open: () -> Void
    var close: () -> Void
    var place: (CGRect) -> Void
    @State private var slide: CGFloat = 0
    @State private var t = 0.0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous), tall = width * 1.30
        VStack(spacing: 9) {
            picture(tall)
                .frame(width: width, height: tall).clipShape(shape)
                .overlay { shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.95), .white.opacity(0.25), .white.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.6) }
                .overlay { if current { shape.inset(by: -3).stroke(pane.spot, lineWidth: 2.5) } }
                .modifier(Shattering(t: t, seed: Double(tab.id.uuid.1) / 3, pieces: 4.6, hit: UnitPoint(x: 0.72, y: 0.18)))
                .shadow(color: .black.opacity(t > 0 ? 0 : pane.dark ? 0.5 : 0.16), radius: 12, y: 7)
                .overlay(alignment: .topTrailing) {
                    Button(action: close) { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.primary).frame(width: 30, height: 30).glassEffect(.regular.interactive(), in: .circle).padding(7).contentShape(.rect) }
                        .accessibilityLabel("Close \(tab.name)").opacity(going ? 0 : 1)
                }
                .overlay(alignment: .topLeading) { if tab.pinned { Image(systemName: "pin.fill").font(.system(size: 12, weight: .bold)).foregroundStyle(pane.onSpot).frame(width: 28, height: 28).background(pane.spot, in: .circle).padding(8).opacity(going ? 0 : 1).accessibilityLabel("Pinned") } }
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { place($0) }
                .modifier(SpillsUnless(id: "card-\(tab.id)", gone: going))
            HStack(spacing: 7) {
                if tab.isHome { Image(systemName: "sun.max.fill").font(.system(size: 12)).frame(width: 18) } else { SiteIcon(url: tab.url, size: 18) }
                Text(tab.name).font(.plain(13, .semibold)).lineLimit(1)
            }
            .padding(.horizontal, 4).opacity(going ? 0 : 1).animation(.easeOut(duration: 0.2), value: going)
            .shadow(color: pane.ground.opacity(0.9), radius: 4)
        }
        .rotationEffect(.degrees(Double(slide) / 22))
        .offset(x: slide)
        .contentShape(.rect)
        .onTapGesture(perform: open)
        .simultaneousGesture(DragGesture(minimumDistance: 18).onChanged { v in if abs(v.translation.width) > abs(v.translation.height) * 1.4 || slide != 0 { slide = v.translation.width } }.onEnded { v in
            if abs(slide) > 86 || (abs(v.predictedEndTranslation.width) > 230 && slide != 0) { close(); withAnimation(.spring(duration: 0.4)) { slide *= 0.6 } } else { withAnimation(.spring(duration: 0.4, bounce: 0.4)) { slide = 0 } }
        })
        .contextMenu {
            Button(tab.pinned ? "Unpin" : "Pin", systemImage: tab.pinned ? "pin.slash" : "pin") { withAnimation(.spring) { tab.pinned.toggle() }; Browser.shared.save(); Sounds.shared.tap() }
            if let u = tab.url {
                Button("Copy link", systemImage: "link") { UIPasteboard.general.url = u }
                Button("Duplicate", systemImage: "plus.square.on.square") { Browser.shared.duplicate(tab); Browser.shared.desk = false }
            }
            Button("Close", systemImage: "xmark", role: .destructive, action: close)
        }
        .onChange(of: going) { _, g in if g { if Demo.hold > 0 { t = Demo.hold } else { withAnimation(.linear(duration: 0.95)) { t = 1 } } } }
        .accessibilityElement(children: .contain).accessibilityLabel(tab.name).accessibilityIdentifier("card")
        .accessibilityAction { open() }
    }

    @ViewBuilder private func picture(_ tall: CGFloat) -> some View {
        if tab.isHome { if let i = Shine.picture(pane, size: CGSize(width: 170, height: 221)) { Image(uiImage: i).resizable().scaledToFill() } else { pane.ground } }
        else {
            Color(hex: tab.ground).overlay(alignment: .top) {
                if let i = tab.snapshot { Image(uiImage: i).resizable().frame(width: width, height: width * i.size.height / max(i.size.width, 1)).offset(y: -tab.topInset * width / max(screen, 1)) }
                else { SiteIcon(url: tab.url, size: 48).padding(.top, tall * 0.34) }
            }
        }
    }
}
private struct SpillsUnless: ViewModifier {
    var id: String
    var gone: Bool
    func body(content: Content) -> some View { if gone { content } else { content.spills(id, corner: 24, strength: 0.7) } }
}
