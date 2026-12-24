import SwiftUI

/// Everything on screen, back to front: the ink, the page, the curtain, the bar, and whatever is laid on top.
struct RootView: View {
    @State private var browser = Browser.shared
    @State private var look = Look.shared
    @State private var full = CGSize(width: 393, height: 852)
    @State private var safe = UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0)
    @State private var hero: Hero?
    @State private var cards: [UUID: CGRect] = [:]

    var body: some View {
        let paper = browser.paper, covered = !browser.isHome && !browser.desk
        ZStack {
            // Everything but the search field fills the whole screen and keeps clear of its edges itself.
            // It hangs off one clear sheet the exact size of the screen, so nothing laid on top can stretch the layout and push the bar about.
            Color.clear.onGeometryChange(for: CGSize.self) { $0.size } action: { full = $0; safe = Ask.window?.safeAreaInsets ?? safe }.overlay { ZStack {
                MarbleView(paper: paper, colors: browser.isPrivate ? [] : Library.shared.today, paused: covered && browser.drag == 0 && browser.fold == nil && browser.shred == nil && hero == nil, playful: browser.isHome && !browser.desk && !browser.searching) { p in
                    Sounds.shared.drop(p.y / max(full.height / full.width, 1), pan: Float(p.x * 2 - 1)); Touch.shared.soft()
                }
                .accessibilityHidden(true)
                // Keeps the clock readable over dark ink.
                LinearGradient(colors: [paper.sheet.opacity(0.8), paper.sheet.opacity(0)], startPoint: UnitPoint(x: 0.5, y: 0.35), endPoint: .bottom).frame(height: safe.top + 14).frame(maxHeight: .infinity, alignment: .top).allowsHitTesting(false)

                Group {
                    if let t = browser.current {
                        if t.isHome { HomeView(paper: paper, safe: safe, isPrivate: t.isPrivate).offset(x: browser.drag).transition(.opacity) }
                        else { PageView(tab: t, paper: paper, safe: safe, full: full).id(t.id).offset(x: browser.drag) }
                    }
                    neighbours
                }
                .opacity(browser.desk && hero == nil ? 0 : 1)

                if let v = browser.veil, v.tab == browser.currentID, !browser.desk {
                    VeilView(paper: paper, opening: look.opening == .none ? .marble : look.opening, first: v.first, seed: v.seed, progress: browser.current?.progress ?? 0, open: v.open) { browser.lifted(v.id) }
                        .id(v.id).allowsHitTesting(false).accessibilityHidden(true)
                        .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.12)), removal: .identity))
                }

                if browser.desk { DeskView(paper: paper, safe: safe, full: full, hidden: hero?.id, cards: $cards, open: leaveDesk).transition(.opacity.animation(.easeOut(duration: 0.18))) }
                if let hero { HeroView(hero: hero).allowsHitTesting(false) }

                if browser.searching || browser.menu {
                    Color.black.opacity(browser.menu ? 0.10 : 0.26).contentShape(.rect)
                        .onTapGesture { dismissTop() }.transition(.opacity).accessibilityAddTraits(.isButton).accessibilityLabel("Close")
                }
                if !browser.desk, !browser.searching { Bar(paper: paper, safe: safe, full: full).transition(.move(edge: .bottom).combined(with: .opacity)) }

                if let f = browser.fold { FoldView(fold: f, paper: paper, full: full, safe: safe).id(f.id) }
                if let s = browser.shred { ShredView(shred: s, paper: look.paper, full: full).id(s.id) }
                toast(paper)
                if browser.isPrivate || (browser.desk && browser.privateDesk), browser.locked, look.lockPrivate { LockView().transition(.opacity) }
                if browser.covered, browser.isPrivate || (browser.desk && browser.privateDesk) { Sheet(color: Paper.find("carbon").sheet, dark: true) }
                if !look.welcomed { WelcomeView(safe: safe, full: full).transition(.opacity) }
            }.frame(width: full.width, height: full.height) }
            .ignoresSafeArea()

            if browser.searching { SearchView(paper: paper).transition(.move(edge: .bottom).combined(with: .opacity)) }
        }
        .modifier(PageTranslator())
        .sheet(item: $browser.panel) { p in PanelView(panel: p).presentationBackground { Sheet(color: look.paper.sheet, dark: look.paper.dark) } }
        .onChange(of: browser.desk) { _, on in if on { arriveAtDesk() } }
        .statusBarHidden(browser.shred != nil)
        .persistentSystemOverlays(browser.collapsed ? .hidden : .automatic)
    }

    private func dismissTop() {
        if browser.menu { withAnimation(.spring(duration: 0.35, bounce: 0.2)) { browser.menu = false }; return }
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        withAnimation(.spring(duration: 0.38, bounce: 0.12)) { browser.searching = false }
        Sounds.shared.rustle()
    }

    /// The tabs either side, while a finger drags the bar.
    @ViewBuilder private var neighbours: some View {
        if browser.drag != 0, let t = browser.neighbour(browser.drag < 0 ? 1 : -1), !t.isHome {
            let w = full.width + 16
            StillPage(tab: t, full: full).offset(x: browser.drag + (browser.drag < 0 ? w : -w)).allowsHitTesting(false)
        }
    }

    private func toast(_ paper: Paper) -> some View {
        VStack {
            if let t = browser.toast {
                HStack(spacing: 10) {
                    Image(systemName: t.icon).foregroundStyle(paper.spot)
                    Text(t.text).lineLimit(1)
                    if let undo = t.undo { Button("Undo") { undo(); withAnimation { browser.toast = nil } }.fontWeight(.semibold).foregroundStyle(paper.spot) }
                }
                .font(.plain(15, .medium)).padding(.horizontal, 18).frame(height: 44).pageGlass(.capsule, solid: 0.5)
                .padding(.top, safe.top + 6).padding(.horizontal, 20)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            Spacer()
        }
        .animation(.spring(duration: 0.45, bounce: 0.3), value: browser.toast)
    }

    // MARK: Between a page and its card

    private func arriveAtDesk() {
        guard let t = browser.current, !t.isHome else { return }
        hero = Hero(id: t.id, image: t.snapshot, ground: t.ground, rect: CGRect(origin: .zero, size: full), corner: 46)
        Task {
            await pause(0.06)
            for _ in 0..<12 where cards[t.id] == nil { await pause(0.02) }
            guard let to = cards[t.id] else { hero = nil; return }
            withAnimation(.spring(duration: 0.46, bounce: 0.18)) { hero?.rect = to; hero?.corner = 4 }
            await pause(0.44)
            hero = nil
        }
    }
    private func leaveDesk(_ t: Tab) {
        Sounds.shared.page()
        guard !t.isHome, let from = cards[t.id] else { browser.show(t.id); withAnimation(.easeOut(duration: 0.25)) { browser.desk = false }; return }
        hero = Hero(id: t.id, image: t.snapshot, ground: t.ground, rect: from, corner: 4)
        browser.show(t.id)
        Task {
            await pause(0.02)
            withAnimation(.spring(duration: 0.42, bounce: 0.12)) { hero?.rect = CGRect(origin: .zero, size: full); hero?.corner = 46 }
            await pause(0.30)
            withAnimation(.easeOut(duration: 0.18)) { browser.desk = false }
            await pause(0.16)
            hero = nil
        }
    }
}

struct Hero { var id: UUID; var image: UIImage?; var ground: UInt32; var rect: CGRect; var corner: CGFloat }
struct HeroView: View {
    var hero: Hero
    var body: some View {
        Color(hex: hero.ground)
            .overlay(alignment: .top) { if let i = hero.image { Image(uiImage: i).resizable().scaledToFill().frame(width: hero.rect.width, alignment: .top) } }
            .frame(width: hero.rect.width, height: hero.rect.height, alignment: .top)
            .clipShape(.rect(cornerRadius: hero.corner, style: .continuous))
            .shadow(color: .black.opacity(0.25), radius: 18, y: 10)
            .position(x: hero.rect.midX, y: hero.rect.midY)
    }
}

/// A page's last picture, standing in while it slides past.
struct StillPage: View {
    var tab: Tab
    var full: CGSize
    var body: some View {
        Color(hex: tab.ground)
            .overlay(alignment: .top) { if let i = tab.snapshot { Image(uiImage: i).resizable().scaledToFill().frame(width: full.width, alignment: .top) } else { SiteIcon(url: tab.url, size: 64).padding(.top, full.height * 0.4) } }
            .frame(width: full.width, height: full.height, alignment: .top).clipped()
    }
}

struct LockView: View {
    var body: some View {
        let paper = Paper.find("carbon")
        ZStack {
            Sheet(color: paper.sheet, dark: true)
            VStack(spacing: 18) {
                Image(systemName: "eye.slash").font(.system(size: 40, weight: .light))
                Text("Private tabs are locked").font(.title(26))
                Button("Unlock") { Task { await Browser.shared.unlock() } }.buttonStyle(InkButton(paper: paper)).padding(.top, 10)
                Button("Go back to normal tabs") { Browser.shared.privateDesk = false; if let t = Browser.shared.tabs(private: false).last { Browser.shared.show(t.id) } else { Browser.shared.newTab() }; Browser.shared.desk = false }
                    .font(.plain(16, .medium)).foregroundStyle(paper.quiet).frame(height: 44)
            }
        }
        .foregroundStyle(paper.words)
        .task { await Browser.shared.unlock() }
    }
}

/// What opens over the browser.
struct PanelView: View {
    var panel: Browser.Panel
    var body: some View {
        switch panel {
        case .library(let i): LibraryView(shelf: i).presentationDetents([.large]).presentationDragIndicator(.visible)
        case .settings: SettingsView().presentationDragIndicator(.visible)
        case .papers: PapersView().presentationDragIndicator(.visible)
        case .site: SiteView().presentationDetents([.medium, .large]).presentationDragIndicator(.visible)
        case .reader(let a): ReaderView(article: a).presentationDragIndicator(.visible)
        case .page(let q): OnePagerView(question: q).presentationDragIndicator(.visible)
        case .share(let u): ShareSheet(items: [u]).presentationDetents([.medium, .large]).ignoresSafeArea()
        }
    }
}
struct ShareSheet: UIViewControllerRepresentable {
    var items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ c: UIActivityViewController, context: Context) {}
}
