import SwiftUI

/// The bar under your thumb. It's glass, and it melts down to the site's name as you read.
struct Bar: View {
    var paper: Paper
    var safe: UIEdgeInsets
    var full: CGSize
    @State private var browser = Browser.shared
    @Namespace private var space

    var body: some View {
        let t = browser.current, home = browser.isHome, small = browser.collapsed && !home && !browser.menu
        VStack(spacing: 10) {
            Spacer(minLength: 0)
            if browser.menu { MenuView(paper: paper).frame(maxWidth: 420).transition(.scale(scale: 0.55, anchor: .bottomTrailing).combined(with: .opacity).combined(with: .offset(y: 26))) }
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 8) {
                    if !small, let t, !home, t.canGoBack || t.parent != nil {
                        Knob(icon: "chevron.left", label: "Back") { browser.back() }
                            .contextMenu { if let w = t.web { ForEach(Array(w.backForwardList.backList.suffix(12).reversed().enumerated()), id: \.offset) { _, i in Button(i.title?.isEmpty == false ? i.title! : Address.full(i.url)) { w.go(to: i) } } } }
                            .modifier(BarGlass(home: home, shape: .circle)).glassEffectID("back", in: space)
                    }
                    address(t, home, small)
                    if !small {
                        Knob(icon: "square.on.square", label: "Tabs, \(browser.siblings.count) open", count: browser.siblings.count) { browser.openDesk() }
                            .contextMenu {
                                Button("New tab", systemImage: "plus") { browser.newTab() }
                                Button("New private tab", systemImage: "eye.slash") { browser.newTab(private: true) }
                                if !browser.closed.isEmpty { Button("Reopen closed tab", systemImage: "arrow.uturn.backward") { browser.reopen() } }
                                if let t, !home { Button("Close this tab", systemImage: "xmark", role: .destructive) { browser.close(t); Sounds.shared.crumple() } }
                            }
                            .modifier(BarGlass(home: home, shape: .circle)).glassEffectID("tabs", in: space)
                        Knob(icon: browser.menu ? "xmark" : "ellipsis", label: "Menu") { Sounds.shared.tap(); withAnimation(.spring(duration: 0.42, bounce: 0.26)) { browser.menu.toggle() } }
                            .modifier(BarGlass(home: home, shape: .circle)).glassEffectID("menu", in: space)
                    }
                }
            }
            .frame(maxWidth: 560)
        }
        .padding(.horizontal, 14).padding(.bottom, small ? max(safe.bottom - 20, 8) : max(safe.bottom - 8, 14))
        .animation(.spring(duration: 0.42, bounce: 0.2), value: small)
        .animation(.spring(duration: 0.4, bounce: 0.2), value: t?.canGoBack)
        .animation(.spring(duration: 0.4, bounce: 0.2), value: home)
    }

    @ViewBuilder private func address(_ t: Tab?, _ home: Bool, _ small: Bool) -> some View {
        HStack(spacing: 8) {
            if home {
                Image(systemName: "magnifyingglass").font(.system(size: 16, weight: .medium)).foregroundStyle(.secondary)
                Text(browser.isPrivate ? "Search privately" : "Search or type a website").font(.plain(16)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            } else if let t {
                if !small {
                    Button { Sounds.shared.tap(); browser.panel = .site } label: { Shield(tab: t, paper: paper) }.buttonStyle(Squeeze())
                }
                Text(Address.query(t.url) ?? t.host).font(.plain(small ? 13 : 16, .medium)).lineLimit(1).truncationMode(.middle).contentTransition(.opacity)
                    .frame(maxWidth: small ? nil : .infinity)
                if !small {
                    Button { Sounds.shared.tap(); t.loading ? t.stop() : t.reload() } label: { Image(systemName: t.loading ? "xmark" : "arrow.clockwise").font(.system(size: 15, weight: .medium)).contentTransition(.symbolEffect(.replace)).frame(width: 34, height: 44).contentShape(.rect) }
                        .buttonStyle(Squeeze()).accessibilityLabel(t.loading ? "Stop" : "Reload")
                }
            }
        }
        .padding(.leading, home ? 17 : small ? 14 : 10).padding(.trailing, home ? 14 : small ? 14 : 8)
        .frame(height: small ? 30 : 50).frame(maxWidth: small ? nil : .infinity)
        .overlay(alignment: .bottomLeading) { if let t, !home, t.loading, browser.veil == nil { InkLine(progress: t.progress, color: paper.spot).animation(.easeOut(duration: 0.35), value: t.progress).frame(height: 3).padding(.horizontal, small ? 12 : 20).padding(.bottom, small ? 1 : 3).transition(.opacity) } }
        .contentShape(.capsule)
        .modifier(BarGlass(home: home, shape: .capsule)).glassEffectID("address", in: space)
        .onTapGesture { if small { withAnimation { browser.collapsed = false } } else { browser.openSearch() } }
        .gesture(swipe)
        .contextMenu {
            if let u = t?.url {
                Button("Copy link", systemImage: "link") { UIPasteboard.general.url = u; browser.toast = Toast(text: "Link copied", icon: "link") }
                Button("Share", systemImage: "square.and.arrow.up") { browser.panel = .share(u) }
            }
            Button("Paste and go", systemImage: "doc.on.clipboard") { if let s = UIPasteboard.general.string, !s.isEmpty { browser.go(s) } }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("address").accessibilityAddTraits(.isButton)
        .accessibilityLabel(home ? "Search or type a website" : t?.host ?? "")
    }

    /// Sideways moves between tabs; up spreads them out.
    private var swipe: some Gesture {
        DragGesture(minimumDistance: 14)
            .onChanged { v in
                guard abs(v.translation.width) > abs(v.translation.height) || browser.drag != 0 else { return }
                let w = v.translation.width, there = browser.neighbour(w < 0 ? 1 : -1) != nil
                browser.drag = there ? w : w * 0.22
            }
            .onEnded { v in
                let w = v.translation.width, fast = v.predictedEndTranslation.width
                if browser.drag == 0 { if v.translation.height < -36 { browser.openDesk() }; return }
                let step = w < 0 ? 1 : -1
                if let n = browser.neighbour(step), abs(w) > full.width * 0.3 || abs(fast) > full.width * 0.75 {
                    Sounds.shared.page(); Touch.shared.tick()
                    withAnimation(.spring(duration: 0.34, bounce: 0.05)) { browser.drag = CGFloat(-step) * (full.width + 16) } completion: { browser.show(n.id); browser.drag = 0 }
                } else { withAnimation(.spring(duration: 0.4, bounce: 0.3)) { browser.drag = 0 } }
            }
    }
}

/// Clear glass over the ink, a little cloudier over pages.
struct BarGlass: ViewModifier {
    enum Form { case circle, capsule }
    var home: Bool
    var shape: Form
    func body(content: Content) -> some View {
        let g: Glass = home ? .regular.interactive() : .regular.tint(Color(uiColor: .systemBackground).opacity(0.32)).interactive()
        switch shape { case .circle: content.glassEffect(g, in: .circle); case .capsule: content.glassEffect(g, in: .capsule) }
    }
}

/// The shield counts what was kept off the page.
struct Shield: View {
    var tab: Tab
    var paper: Paper
    var body: some View {
        let off = Library.shared.trusted.contains(tab.host), n = tab.keptTotal
        HStack(spacing: 3) {
            Image(systemName: tab.failure?.unsafe == true ? "exclamationmark.shield" : off ? "shield.slash" : "shield.lefthalf.filled").font(.system(size: 16, weight: .medium)).foregroundStyle(off ? AnyShapeStyle(.secondary) : AnyShapeStyle(paper.spot))
                .symbolEffect(.bounce, value: n > 0)
            if n > 0, !off { Text(n > 99 ? "99+" : "\(n)").font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit().contentTransition(.numericText(value: Double(n))) }
        }
        .frame(minWidth: 34).frame(height: 44).contentShape(.rect)
        .accessibilityElement(children: .ignore).accessibilityLabel(off ? "Blocking is off for this site" : "Privacy, \(n) kept off this page")
    }
}

/// A pen line drawn along the bar as the next page loads.
struct InkLine: View, Animatable {
    var progress: Double
    var color: Color
    var animatableData: Double { get { progress } set { progress = newValue } }
    var body: some View {
        Canvas { g, s in
            var p = Path(), c = Chance(4)
            let end = s.width * max(0.04, min(1, progress))
            p.move(to: CGPoint(x: 0, y: s.height / 2))
            var x = 0.0
            while x < end { x = min(end, x + 6); p.addLine(to: CGPoint(x: x, y: s.height / 2 + c.next(-0.35, 0.35))) }
            g.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
            g.fill(Path(ellipseIn: CGRect(x: end - 2, y: s.height / 2 - 2, width: 4, height: 4)), with: .color(color))
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
