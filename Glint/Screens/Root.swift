import SwiftUI

/// Everything on screen, back to front: the lit wall, the page, the glass it arrives behind, the bar, and whatever is laid on top.
struct RootView: View {
    @State private var browser = Browser.shared
    @State private var look = Look.shared
    @State private var full = CGSize(width: 393, height: 852)
    @State private var safe = UIEdgeInsets(top: 59, left: 0, bottom: 34, right: 0)
    @State private var hero: Hero?
    @State private var cards: [UUID: CGRect] = [:]

    var body: some View {
        let pane = browser.pane, covered = !browser.isHome && !browser.desk
        ZStack {
            // Everything but the search field fills the whole screen and keeps clear of its edges itself.
            ZStack {
                Color.clear.onGeometryChange(for: CGSize.self) { $0.size } action: { measure($0) }

                LightView(pane: pane, colors: browser.isPrivate ? [] : Library.shared.today, cast: cast, paused: covered && browser.drag == 0 && browser.shred == nil && hero == nil, playful: browser.isHome && !browser.desk && !browser.searching) { p in
                    Sounds.shared.drop(p.y / max(full.height / full.width, 1), pan: Float(p.x * 2 - 1)); Touch.shared.soft()
                }
                .accessibilityHidden(true)

                Group {
                    if look.welcomed, let t = browser.current {
                        if t.isHome { HomeView(pane: pane, safe: safe, full: full, isPrivate: t.isPrivate).opacity(browser.searching ? 0 : 1).offset(x: browser.drag).transition(.opacity) }
                        else { PageView(tab: t, pane: pane, safe: safe, full: full).id(t.id).offset(x: browser.drag) }
                    }
                    neighbours
                }
                .opacity(browser.desk && hero == nil ? 0 : 1)

                if let v = browser.veil, v.tab == browser.currentID, !browser.desk {
                    VeilView(pane: pane, opening: look.opening == .none ? .fan : look.opening, first: v.first, seed: v.seed, progress: browser.current?.progress ?? 0, open: v.open) { browser.lifted(v.id) }
                        .id(v.id).allowsHitTesting(false).accessibilityHidden(true)
                        .transition(.asymmetric(insertion: .opacity.animation(.easeOut(duration: 0.12)), removal: .identity))
                }

                if browser.desk { DeskView(pane: pane, safe: safe, full: full, hidden: hero?.id, cards: $cards, open: leaveDesk).transition(.opacity.animation(.easeOut(duration: 0.18))) }
                if let hero { HeroView(hero: hero).allowsHitTesting(false) }

                if browser.searching || browser.menu {
                    Color.black.opacity(browser.isHome ? 0.06 : browser.menu ? 0.10 : 0.24).contentShape(.rect)
                        .onTapGesture { dismissTop() }.transition(.opacity).accessibilityAddTraits(.isButton).accessibilityLabel("Close")
                }
                if look.welcomed, !browser.desk, !browser.searching { Bar(pane: pane, safe: safe, full: full).transition(.move(edge: .bottom).combined(with: .opacity)) }

                if let f = browser.fold { FocusView(fold: f, pane: pane, full: full, safe: safe).id(f.id) }
                if let s = browser.shred { ShatterView(shred: s, full: full).id(s.id) }
                toast(pane)
                if browser.isPrivate || (browser.desk && browser.privateDesk), browser.locked, look.lockPrivate { LockView().transition(.opacity) }
                if browser.covered, browser.isPrivate || (browser.desk && browser.privateDesk) { Wall(pane: Pane.find("obsidian")) }
                if !look.welcomed { WelcomeView(safe: safe, full: full).transition(.opacity) }
            }
            .frame(width: full.width, height: full.height)
            .ignoresSafeArea()

            if browser.searching { SearchView(pane: pane).transition(.move(edge: .bottom).combined(with: .opacity)) }
        }
        .task { try? await Task.sleep(for: .seconds(0.2)); measure(full) }
        .modifier(PageTranslator())
        .sheet(item: $browser.panel) { p in PanelView(panel: p).presentationBackground { Wall(pane: look.pane) } }
        .onChange(of: browser.desk) { _, on in if on { arriveAtDesk() } }
        .statusBarHidden(browser.shred != nil)
        .persistentSystemOverlays(browser.collapsed ? .hidden : .automatic)
    }

    /// Taken from the window: measured in here, a page a little too tall would stretch the very thing it's measured by.
    private func measure(_ seen: CGSize) {
        guard let w = Ask.window else { full = seen; return }
        if full != w.bounds.size { full = w.bounds.size }
        if safe != w.safeAreaInsets { safe = w.safeAreaInsets }
    }

    /// What's cast in glass on the home page.
    private var cast: Cast? {
        guard look.welcomed, browser.isHome, !browser.desk else { return nil }
        let at = HomeView.lettering(full, safe)
        return Cast(text: browser.cleared ? "All clear" : browser.isPrivate ? "Private" : Date.now.formatted(.dateTime.weekday(.wide)), pane: browser.pane, middle: at.middle, room: at.room)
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

    private func toast(_ pane: Pane) -> some View {
        VStack {
            if let t = browser.toast {
                HStack(spacing: 10) {
                    Image(systemName: t.icon).foregroundStyle(pane.spot)
                    Text(t.text).lineLimit(1)
                    if let undo = t.undo { Button("Undo") { undo(); withAnimation { browser.toast = nil } }.fontWeight(.semibold).foregroundStyle(pane.spot) }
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
            try? await Task.sleep(for: .seconds(0.06))
            for _ in 0..<12 where cards[t.id] == nil { try? await Task.sleep(for: .seconds(0.02)) }
            guard let to = cards[t.id] else { hero = nil; return }
            withAnimation(.spring(duration: 0.46, bounce: 0.18)) { hero?.rect = to; hero?.corner = 22 }
            try? await Task.sleep(for: .seconds(0.44))
            hero = nil
        }
    }
    private func leaveDesk(_ t: Tab) {
        Sounds.shared.page()
        guard !t.isHome, let from = cards[t.id] else { browser.show(t.id); withAnimation(.easeOut(duration: 0.25)) { browser.desk = false }; return }
        hero = Hero(id: t.id, image: t.snapshot, ground: t.ground, rect: from, corner: 22)
        browser.show(t.id)
        Task {
            try? await Task.sleep(for: .seconds(0.02))
            withAnimation(.spring(duration: 0.42, bounce: 0.12)) { hero?.rect = CGRect(origin: .zero, size: full); hero?.corner = 46 }
            try? await Task.sleep(for: .seconds(0.30))
            withAnimation(.easeOut(duration: 0.18)) { browser.desk = false }
            try? await Task.sleep(for: .seconds(0.16))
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
        let pane = Pane.find("obsidian")
        ZStack {
            Wall(pane: pane)
            VStack(spacing: 18) {
                Image(systemName: "eye.slash").font(.system(size: 40, weight: .light))
                Text("Private tabs are locked").font(.plain(24, .bold))
                Button("Unlock") { Task { await Browser.shared.unlock() } }.buttonStyle(TintedGlass(pane: pane)).padding(.top, 10)
                Button("Go back to normal tabs") { Browser.shared.privateDesk = false; if let t = Browser.shared.tabs(private: false).last { Browser.shared.show(t.id) } else { Browser.shared.newTab() }; Browser.shared.desk = false }
                    .font(.plain(16, .medium)).foregroundStyle(pane.quiet).frame(height: 44)
            }
        }
        .foregroundStyle(pane.words)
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
        case .glass: GlassView().presentationDragIndicator(.visible)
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
