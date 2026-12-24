import SwiftUI

/// The whole screen, back to front: sky, tab cards, the page, the wing, the glass.
struct Root: View {
    @Environment(Browser.self) private var browser
    @Environment(Prefs.self) private var prefs
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var zoom = 0.0
    /// The cards stay up until the page has finished growing over them.
    @State private var cards = false
    @State private var frames: [UUID: CGRect] = [:]
    @State private var pull = 0.0

    var body: some View {
        @Bindable var browser = browser
        GeometryReader { geo in
            let full = CGSize(width: geo.size.width + geo.safeAreaInsets.leading + geo.safeAreaInsets.trailing,
                              height: geo.size.height + geo.safeAreaInsets.top + geo.safeAreaInsets.bottom)
            ZStack {
                Sky()
                if cards || browser.squeeze < 1 || browser.summary != nil {
                    Wing(bird: prefs.bird, dimmed: night).ignoresSafeArea()
                }
                if cards {
                    TabsGrid(frames: $frames).allowsHitTesting(browser.face == .tabs).transition(.opacity)
                }
                if let tab = browser.current {
                    PageLayer(tab: tab, top: geo.safeAreaInsets.top, size: full, pull: pull)
                        .modifier(Shrink(zoom: zoom, card: frames[tab.id] ?? CGRect(x: full.width * 0.25, y: full.height * 0.3, width: full.width * 0.5, height: full.height * 0.34), size: full, top: geo.safeAreaInsets.top))
                        .ignoresSafeArea()
                        .ignoresSafeArea(.keyboard)
                }
                WingLayer(up: browser.showsWing && browser.face != .tabs)
                Shade()
                SummaryCard()
                Bottom(pull: $pull, width: full.width)
                NoteCapsule()
            }
            .onChange(of: browser.face) { old, new in
                if new == .tabs { openCards() }
                else if old == .tabs {
                    guard browser.current != nil else { cards = false; zoom = 0; return }
                    withAnimation(still ? .easeOut(duration: 0.15) : .glide) { zoom = 0 } completion: { if browser.face != .tabs { cards = false } }
                }
            }
        }
        .modifier(Dressed(bird: prefs.bird))
        .sheet(item: $browser.sheet) { sheet in
            Group {
                switch sheet {
                case .library: LibraryView()
                case .settings: SettingsView()
                case .article(let a): ReaderView(article: a)
                }
            }
            .modifier(Dressed(bird: prefs.bird))
        }
        .overlay { if !prefs.welcomed { Welcome().modifier(Dressed(bird: prefs.bird)).transition(.opacity) } }
    }

    @Environment(\.colorScheme) private var scheme
    private var night: Bool { scheme == .dark }

    private func openCards() {
        cards = true
        guard browser.current != nil, !still else { zoom = 1; return }
        Task {
            // One frame for the cards to say where they are.
            for _ in 0..<6 where browser.currentID.flatMap({ frames[$0] }) == nil { try? await Task.sleep(for: .milliseconds(16)) }
            withAnimation(.glide) { zoom = 1 }
        }
    }
}

/// Carries the page between full screen and its card.
struct Shrink: ViewModifier, Animatable {
    var zoom: Double
    let card: CGRect
    let size: CGSize
    let top: CGFloat
    var animatableData: Double { get { zoom } set { zoom = newValue } }

    func body(content: Content) -> some View {
        let scale = 1 - zoom * (1 - card.width / max(1, size.width))
        let height = size.height - zoom * (size.height - card.height * size.width / max(1, card.width))
        content
            .clipShape(TopCut(from: top * zoom, height: height, radius: 20 * zoom / max(0.1, scale)))
            .scaleEffect(scale, anchor: .topLeading)
            .offset(x: card.minX * zoom, y: (card.minY - top * scale) * zoom)
            .opacity(zoom > 0.985 ? 0 : 1)
            .allowsHitTesting(zoom < 0.01)
    }

    struct TopCut: Shape {
        var from: Double, height: Double, radius: Double
        func path(in rect: CGRect) -> Path { Path(roundedRect: CGRect(x: 0, y: from, width: rect.width, height: max(1, height)), cornerRadius: max(0, radius), style: .continuous) }
    }
}

/// The page itself, with its neighbours on either side while the bar is being swiped.
struct PageLayer: View {
    @Environment(Browser.self) private var browser
    @Environment(\.look) private var look
    let tab: Tab
    let top: CGFloat
    let size: CGSize
    let pull: Double
    @State private var fresh = false

    var body: some View {
        ZStack {
            page
                .clipShape(.rect(cornerRadius: browser.squeeze < 1 ? 34 : 0, style: .continuous))
                .scaleEffect(browser.squeeze, anchor: UnitPoint(x: 0.5, y: 0.12))
                .shadow(color: .black.opacity(browser.squeeze < 1 ? 0.25 : 0), radius: 24, y: 10)
                .offset(x: pull)
            if pull != 0 {
                ForEach([-1, 1], id: \.self) { step in
                    if let next = browser.neighbor(step) {
                        VStack(spacing: 0) { strip(next); TabPicture(tab: next) }.frame(width: size.width, height: size.height).clipShape(.rect(cornerRadius: 34, style: .continuous))
                            .offset(x: pull + Double(step) * (size.width + 14))
                    }
                }
            }
        }
    }

    private var page: some View {
        ZStack(alignment: .top) {
            look.paper
            if let brief = tab.brief {
                BriefView(brief: brief, top: top)
            } else {
                VStack(spacing: 0) {
                    strip(tab)
                    ZStack {
                        PageHost(web: tab.web)
                        if !tab.painted && !browser.arriving || fresh { TabPicture(tab: tab).transition(.opacity) }
                    }
                }
                if let failure = tab.failure { FailureView(failure: failure).padding(.top, top) }
            }
        }
        .animation(.easeOut(duration: 0.18), value: tab.painted)
        // A page needs a frame or two to draw after a switch; its picture covers the gap.
        .task(id: tab.id) {
            fresh = tab.painted
            try? await Task.sleep(for: .milliseconds(160))
            withAnimation(.easeOut(duration: 0.12)) { fresh = false }
        }
    }

    /// The band behind the clock, in the page's own colour.
    private func strip(_ tab: Tab) -> some View {
        Color(uiColor: tab.topColor ?? .clear).background(look.paper).frame(height: top)
    }
}

/// Unfolds over the page for home and new searches, and folds away as a page arrives.
struct WingLayer: View {
    @Environment(Prefs.self) private var prefs
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var still
    let up: Bool
    @State private var spread = 0.0
    @State private var mounted = false

    var body: some View {
        ZStack {
            if mounted {
                Sky().opacity(min(1, spread * 1.6))
                Wing(bird: prefs.bird, spread: still ? 1 : spread, dimmed: scheme == .dark).opacity(still ? spread : 1).ignoresSafeArea()
            }
        }
        .ignoresSafeArea(.keyboard)
        .allowsHitTesting(up)
        // Already open on the first frame, so launching never waits for an animation.
        .onAppear { if up { mounted = true; spread = 1 } }
        .onChange(of: up) {
            if up { mounted = true }
            withAnimation(up ? .unfold : .easeIn(duration: 0.26)) { spread = up ? 1 : 0 } completion: {
                // Read what is true now, not when the animation began: the wing may have been called back.
                if spread == 0 { mounted = false }
            }
        }
        .onChange(of: prefs.bird) {
            guard mounted, !still else { return }
            spread = 0.55
            withAnimation(.unfold) { spread = 1 }
        }
    }
}

/// Dims the page behind open glass. A tap on it puts everything back.
struct Shade: View {
    @Environment(Browser.self) private var browser
    var body: some View {
        let on = browser.face == .search || browser.face == .menu
        Color.black.opacity(on && !browser.showsWing ? 0.28 : 0.001)
            .ignoresSafeArea()
            .allowsHitTesting(on)
            .onTapGesture { browser.rest() }
            .accessibilityHidden(!on).accessibilityLabel("Close").accessibilityAddTraits(.isButton)
    }
}

struct NoteCapsule: View {
    @Environment(Browser.self) private var browser
    @Environment(\.look) private var look
    var body: some View {
        VStack {
            if let note = browser.note {
                HStack(spacing: 14) {
                    Text(note.text).font(.subheadline.weight(.medium)).lineLimit(1)
                    if note.undo { Button("Undo") { browser.undoClose() }.font(.subheadline.weight(.bold)).foregroundStyle(look.accent) }
                }
                .padding(.horizontal, 18).frame(minHeight: 44)
                .ternGlass(Capsule())
                .padding(.horizontal, 24).padding(.top, 6)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
            Spacer()
        }
    }
}

struct FailureView: View {
    @Environment(Browser.self) private var browser
    @Environment(\.look) private var look
    let failure: Tab.Failure
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(failure.title).font(.wide(.title)).foregroundStyle(look.ink).fixedSize(horizontal: false, vertical: true)
            Text(failure.detail).font(.body).foregroundStyle(look.faint).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button("Try again") { browser.reload() }.buttonStyle(Solid())
                if let host = failure.url?.host() { Button("Search instead") { browser.submit(host.replacingOccurrences(of: ".", with: " ")) }.buttonStyle(Quiet()) }
            }
            .padding(.top, 6)
        }
        .frame(maxWidth: 520, alignment: .leading)
        .padding(28).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(look.paper)
    }
}

struct Solid: ButtonStyle {
    @Environment(\.look) private var look
    var wide = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.semibold)).foregroundStyle(look.onAccent)
            .padding(.horizontal, 22).frame(maxWidth: wide ? .infinity : nil, minHeight: 50)
            .background(look.accent, in: .capsule).opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct Quiet: ButtonStyle {
    @Environment(\.look) private var look
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.body.weight(.semibold)).foregroundStyle(look.ink)
            .padding(.horizontal, 22).frame(minHeight: 50)
            .background(look.ink.opacity(0.09), in: .capsule).opacity(configuration.isPressed ? 0.7 : 1)
    }
}
