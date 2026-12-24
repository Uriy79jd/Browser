import SwiftUI

/// The one piece of glass. It is a pill while reading, opens into a search panel or a menu,
/// and shrinks out of the way while scrolling, all by reshaping instead of swapping screens.
struct Bottom: View {
    @Environment(Browser.self) private var browser
    @Binding var pull: Double
    let width: CGFloat
    @Namespace private var glass

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            GlassEffectContainer(spacing: 14) {
                switch browser.face {
                case .bar: bar
                case .search: SearchPanel().ternGlass(RoundedRectangle(cornerRadius: 30, style: .continuous)).glassEffectID("main", in: glass)
                case .menu: MenuPanel().ternGlass(RoundedRectangle(cornerRadius: 34, style: .continuous)).glassEffectID("main", in: glass)
                case .tabs: tabsBar
                }
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, browser.face == .menu ? 12 : 16)
            .padding(.bottom, browser.face == .search ? 10 : -8)
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .ignoresSafeArea(.keyboard, edges: browser.face == .search ? [] : .bottom)
        .opacity(browser.summary == nil ? 1 : 0)
        .allowsHitTesting(browser.summary == nil)
    }

    private var bar: some View {
        HStack(spacing: 10) {
            if !browser.tucked {
                Button { browser.openTabs() } label: { TabCount(count: browser.visibleTabs.count) }
                    .buttonStyle(Round()).glassEffectID("tabs", in: glass)
                    .accessibilityLabel("Tabs, \(browser.visibleTabs.count) open").accessibilityIdentifier("tabs")
            }
            Pill(small: browser.tucked)
                .ternGlass(Capsule(), press: true).glassEffectID("main", in: glass)
                .offset(x: pull * 0.12)
                .highPriorityGesture(slide)
            if !browser.tucked {
                Button { browser.startSearch() } label: { Image(systemName: "plus").font(.title3.weight(.semibold)) }
                    .buttonStyle(Round()).glassEffectID("new", in: glass)
                    .accessibilityLabel("New search").accessibilityIdentifier("new")
            }
        }
    }

    /// Sideways moves between tabs, up opens them all.
    private var slide: some Gesture {
        DragGesture(minimumDistance: 12)
            .onChanged { g in
                guard browser.current != nil, abs(g.translation.width) > abs(g.translation.height) || pull != 0 else { return }
                let x = g.translation.width, open = browser.neighbor(x < 0 ? 1 : -1) != nil
                pull = open ? x : x * 0.25
            }
            .onEnded { g in
                if pull == 0, g.translation.height < -30 { browser.openTabs(); return }
                let far = g.predictedEndTranslation.width, step = far < 0 ? 1 : -1
                if abs(far) > width * 0.4, let next = browser.neighbor(step) {
                    Touch.tick()
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.95)) { pull = -Double(step) * (width + 14) } completion: { browser.select(next); pull = 0 }
                } else { withAnimation(.glide) { pull = 0 } }
            }
    }

    private var tabsBar: some View {
        HStack(spacing: 10) {
            Button { browser.togglePrivate() } label: { Image(systemName: browser.isPrivate ? "eye.slash.fill" : "eye.slash").font(.body.weight(.semibold)) }
                .buttonStyle(Round()).glassEffectID("tabs", in: glass)
                .accessibilityLabel(browser.isPrivate ? "Leave private tabs" : "Private tabs").accessibilityIdentifier("private")
            Menu {
                Button("Archive All Tabs", systemImage: "archivebox") { browser.closeAll() }.disabled(browser.visibleTabs.isEmpty)
                Button("Library", systemImage: "books.vertical") { browser.sheet = .library }
                Button("Settings", systemImage: "gearshape") { browser.sheet = .settings }
            } label: {
                HStack(spacing: 8) {
                    Text(browser.isPrivate ? "Private" : browser.visibleTabs.count == 1 ? "1 tab" : "\(browser.visibleTabs.count) tabs").font(.body.weight(.semibold))
                    Image(systemName: "ellipsis").font(.body.weight(.semibold)).opacity(0.6)
                }
                .frame(maxWidth: .infinity, minHeight: 52).contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .ternGlass(Capsule(), press: true).glassEffectID("main", in: glass)
            .accessibilityIdentifier("tabs-more")
            Button { browser.startSearch() } label: { Image(systemName: "plus").font(.title3.weight(.semibold)) }
                .buttonStyle(Round()).glassEffectID("new", in: glass)
                .accessibilityLabel("New search").accessibilityIdentifier("new")
        }
    }
}

struct Round: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.foregroundStyle(.primary).frame(width: 52, height: 52).contentShape(.circle).ternGlass(Circle(), press: true)
    }
}

struct TabCount: View {
    let count: Int
    var body: some View {
        Text(count > 99 ? "99" : "\(count)").font(.system(size: count > 9 ? 11 : 13, weight: .bold).width(.expanded)).monospacedDigit()
            .contentTransition(.numericText())
            .frame(width: 24, height: 24)
            .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(lineWidth: 2))
    }
}

struct Pill: View {
    @Environment(Browser.self) private var browser
    @Environment(\.look) private var look
    let small: Bool

    var body: some View {
        let tab = browser.current
        HStack(spacing: 0) {
            if !small, browser.canGoBack {
                Button { browser.back() } label: { Image(systemName: "chevron.left").font(.body.weight(.semibold)).frame(width: 46, height: 52).contentShape(.rect) }
                    .accessibilityLabel("Back").accessibilityIdentifier("back")
            } else if !small { Color.clear.frame(width: 46, height: 1) }
            Button { small ? browser.tuck(false) : browser.startSearch(editing: true) } label: {
                HStack(spacing: 6) {
                    if let tab, tab.brief == nil, !tab.secure, !tab.isLoading, tab.failure == nil { Image(systemName: "lock.open.fill").font(.caption).foregroundStyle(look.accent).accessibilityLabel("Not secure") }
                    if tab?.isPrivate == true { Image(systemName: "eye.slash.fill").font(.caption).opacity(0.7).accessibilityLabel("Private") }
                    Text(tab?.label ?? "Search or enter address").font(small ? .footnote.weight(.semibold) : .body.weight(.semibold)).lineLimit(1)
                        .foregroundStyle(tab == nil ? .secondary : .primary)
                }
                .frame(maxWidth: small ? nil : .infinity, minHeight: small ? 34 : 52)
                .padding(.horizontal, small ? 18 : 0)
                .contentShape(.rect)
            }
            .accessibilityHint(small ? "Shows the bar" : "Edits the address").accessibilityIdentifier("address")
            if !small {
                Button { browser.openMenu() } label: { Image(systemName: "ellipsis").font(.body.weight(.semibold)).frame(width: 46, height: 52).contentShape(.rect) }
                    .accessibilityLabel("Page menu").accessibilityIdentifier("menu")
            }
        }
        .buttonStyle(.plain)
        .overlay { if let tab { Edge(tab: tab) } }
        .contextMenu {
            if let url = tab?.url, tab?.brief == nil {
                Button("Copy Address", systemImage: "doc.on.doc") { UIPasteboard.general.url = url; browser.say("Address copied") }
                ShareLink(item: url)
                Button("Reload", systemImage: "arrow.clockwise") { browser.reload() }
            }
        }
    }

    /// Loading runs up both edges of the pill at once and meets at the top.
    struct Edge: View {
        @Environment(\.look) private var look
        let tab: Tab
        var body: some View {
            let working = tab.isLoading || (tab.brief.map { $0.stage != .done } ?? false)
            let part = tab.brief.map { b in switch b.stage { case .finding: 0.2; case .reading: 0.55; case .writing: 0.85; default: 1.0 } } ?? tab.progress
            ZStack {
                HalfCapsule().trim(from: 0, to: part).stroke(look.accent, style: .init(lineWidth: 2.5, lineCap: .round))
                HalfCapsule().trim(from: 0, to: part).stroke(look.accent, style: .init(lineWidth: 2.5, lineCap: .round)).scaleEffect(x: -1)
            }
            .padding(1.25).opacity(working ? 1 : 0)
            .animation(.easeOut(duration: 0.3), value: part).animation(.easeOut(duration: 0.35).delay(working ? 0 : 0.15), value: working)
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    struct HalfCapsule: Shape {
        func path(in r: CGRect) -> Path {
            Path { p in
                let c = r.height / 2
                p.move(to: CGPoint(x: r.midX, y: r.maxY))
                p.addLine(to: CGPoint(x: r.maxX - c, y: r.maxY))
                p.addArc(center: CGPoint(x: r.maxX - c, y: r.midY), radius: c, startAngle: .degrees(90), endAngle: .degrees(-90), clockwise: true)
                p.addLine(to: CGPoint(x: r.midX, y: r.minY))
            }
        }
    }
}
