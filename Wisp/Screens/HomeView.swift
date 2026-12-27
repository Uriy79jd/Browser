import SwiftUI

/// A new tab: the sky, Marvin, and the places you like.
struct HomeView: View {
    var full: CGSize
    var safe: UIEdgeInsets
    @Binding var touch: CGPoint?
    @State private var on = false
    @State private var renaming: Favorite?
    @State private var newName = ""
    @State private var greeting = Greeting.next()
    private var style: Style { .shared }
    private var browser: Browser { .shared }

    var body: some View {
        let room = Room(full: full, safe: safe), wide = room.low, broad = room.broad
        // Places in here are counted from the corner of the safe area.
        let own = (broad ? room.half : room.mid) - safe.left, gap = max(24, full.width / 2 - safe.left)
        ZStack {
            Color.clear.contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                    let p = CGPoint(x: g.location.x / max(full.width, 1), y: g.location.y / max(full.height, 1))
                    if touch == nil { Motes.shared.pop(g.location, 9, force: 46); Haptics.shared.tick() }
                    touch = p
                    Sounds.shared.pluck(1 - p.y, volume: 0.20, pan: Float(p.x) * 1.2 - 0.6)
                    guard !browser.isPrivate else { return }
                    let c = CGPoint(x: broad ? room.half : room.mid, y: full.height * (broad ? 0.46 : 0.37))
                    Marvin.shared.interest = CGPoint(x: max(-1, min(1, (g.location.x - c.x) / (full.width * 0.42))), y: max(-1, min(1, (c.y - g.location.y) / (full.height * 0.28))))
                }.onEnded { _ in touch = nil; Marvin.shared.interest = nil })
                .ignoresSafeArea()

            if broad {        // a breath of mist behind the words and behind him, so both can be read over any picture
                let mist: Color = style.world.openDark ? .black : .white
                ForEach(0..<2, id: \.self) { i in
                    Ellipse().fill(RadialGradient(colors: [mist.opacity(i == 0 ? 0.40 : 0.26), mist.opacity(i == 0 ? 0.26 : 0.13), .clear], center: .center, startRadius: 0, endRadius: 200)).frame(width: 400, height: 400)
                        .scaleEffect(x: i == 0 ? 1.35 : 0.9, y: i == 0 ? 1.0 : 0.9).position(x: i == 0 ? gap + (room.area.maxX - safe.left - gap) / 2 : own, y: full.height * (i == 0 ? 0.31 : 0.46))
                }.allowsHitTesting(false)
                if World.shadedOpen.contains(style.world.id) { Ellipse().fill(RadialGradient(colors: [.white.opacity(0.62), .white.opacity(0.34), .clear], center: .center, startRadius: 0, endRadius: 75)).frame(width: 150, height: 150).position(x: full.width - safe.left - 42, y: 42 - safe.top).allowsHitTesting(false) }        // so the clock shows on dark rock
            }
            VStack(spacing: 6) {
                VStack(spacing: 6) {
                Text(browser.isPrivate ? "Private" : greeting).display(wide ? 24 : 34, .semibold).lineLimit(1).minimumScaleFactor(0.6).padding(.horizontal, 24).contentTransition(.opacity).accessibilityAddTraits(.isHeader)
                Text(browser.isPrivate ? "Nothing here is remembered." : Date.now.formatted(.dateTime.weekday(.wide).month(.wide).day())).label(17, .medium).opacity(0.78)
                }.foregroundStyle(broad ? Color(style.world.openInk) : style.ink).shadow(color: (broad ? style.world.openDark : style.world.dark) ? .black.opacity(0.55) : .white.opacity(0.45), radius: 9).allowsHitTesting(false)
                if broad, browser.isPrivate { notes.padding(.top, 24).fixedSize(horizontal: false, vertical: true) }
                if broad, style.showFavorites, !browser.isPrivate { places.padding(.top, 30).frame(maxWidth: 440).allowsHitTesting(true) }
                Spacer(minLength: 0)
            }
            .padding(.leading, broad ? gap : 0)
           .padding(.top, broad ? full.height * 0.13 : wide ? 4 : 18).arrive(0, on).allowsHitTesting(broad)

            if browser.isPrivate {
                VStack(spacing: 26) {
                    PrivateMark()
                    if !wide, !broad { notes }
                }.position(x: own, y: full.height * 0.42 - (broad ? safe.top : 0)).arrive(2, on).allowsHitTesting(false)
            }
            if !style.here, !browser.isPrivate { Clock().position(x: own, y: full.height * (wide || broad ? 0.46 : RootView.perch)).arrive(1, on).allowsHitTesting(false) }
            if style.showFavorites, !browser.isPrivate, !wide, !broad {
                VStack { Spacer(); places.frame(maxWidth: 520) }.padding(.bottom, 88).arrive(3, on)
            }
        }
        .onAppear { on = true; resume() }
        .onChange(of: browser.currentID) { _, _ in withAnimation(.easeInOut(duration: 0.4)) { greeting = Greeting.next() }; resume() }
        .onChange(of: style.person) { _, _ in greeting = Greeting.next() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in withAnimation(.easeInOut(duration: 0.4)) { greeting = Greeting.next() } }
        .alert("Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $newName)
            Button("Save") { if let r = renaming, let i = Library.shared.favorites.firstIndex(where: { $0.id == r.id }), !newName.isEmpty { Library.shared.favorites[i].title = newName } }
            Button("Cancel", role: .cancel) {}
        }
    }

    /// Marvin remembers where you were, and offers the way back.
    private func resume() {
        Task {
            try? await Task.sleep(for: .seconds(1.6))
            guard style.here, browser.isHome, !browser.turning, !browser.searching, !browser.grid, style.welcomed, Marvin.shared.thought == nil, style.marvinOffers else { return }
            if let a = browser.current.ahead { Marvin.shared.think(.init(site: a, label: "Go back to it"), for: 7) { browser.toPage() }; return }
            guard !browser.isPrivate, let v = Library.shared.visits.first(where: { v in !browser.tabs.contains { $0.url == v.url } && v.url.path().count > 1 }), -v.date.timeIntervalSinceNow < 3 * 86400 else { return }
            Marvin.shared.think(.init(site: v.url, label: Address.clean(v.title, v.url)), for: 9) { Marvin.shared.forget(); browser.go(v.url) }
        }
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline, spacing: 10) { Image(systemName: "clock.badge.xmark").frame(width: 24); Text("Your history and searches aren't saved") }
            HStack(alignment: .firstTextBaseline, spacing: 10) { Image(systemName: "trash").frame(width: 24); Text("Cookies go when you close your private tabs") }
            HStack(alignment: .firstTextBaseline, spacing: 10) { Image(systemName: "eye").frame(width: 24); Text("Your network and the sites you visit can still see you") }
        }.label(15, .medium).foregroundStyle(style.soft).padding(.horizontal, 34)
    }
    /// Your bookmarks, straight on the picture, in the look you picked.
    @ViewBuilder private var places: some View {
        let all = Library.shared.favorites.filter(\.onHome), gone = browser.asking, broad = Room(full: full, safe: safe).broad
        Group {
            switch style.marks {
            case .icons:
                let list = Array(all.prefix(8))
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: max(1, min(4, list.count))), spacing: 20) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { i, f in place(f, i) { SiteDisc(url: f.url, size: 64).frame(maxWidth: .infinity) } }
                }.padding(.horizontal, 16)
            case .dock: MarkDock(marks: all, room: min(broad ? 440 : full.width, 520) - 32) { f, i, d in place(f, i) { SiteDisc(url: f.url, size: d) } }.frame(maxWidth: .infinity)
            case .pictures:
                ScrollView(.horizontal) {
                    HStack(spacing: 11) { ForEach(Array(all.enumerated()), id: \.element.id) { i, f in place(f, i) { MarkPicture(mark: f).frame(width: 126, height: 178) } } }.padding(.horizontal, 16).padding(.vertical, 20).scrollTargetLayout()
                }.scrollTargetBehavior(.viewAligned).scrollIndicators(.hidden).padding(.vertical, -20)
            case .tiles:
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 11), GridItem(.flexible())], spacing: 11) { ForEach(Array(all.prefix(6).enumerated()), id: \.element.id) { i, f in place(f, i) { MarkTile(mark: f) } } }.padding(.horizontal, 16)
            }
        }
        .opacity(gone ? 0 : 1).animation(.easeOut(duration: 0.22), value: gone).animation(.spring(duration: 0.45), value: style.marks)        // out of the way, so its colors do not show through the panel
    }
    private func place<V: View>(_ f: Favorite, _ i: Int, @ViewBuilder _ look: () -> V) -> some View {
        Button { Sounds.shared.pluck(0.4 + Double(i) * 0.07); browser.go(f.url) } label: { look().contentShape(.rect) }
            .buttonStyle(Press()).accessibilityLabel(f.title)
            .contextMenu {
                Button("Open in new tab", systemImage: "plus.square.on.square") { browser.insert(WebTab(url: f.url, title: f.title), after: nil, show: true) }
                Button("Rename", systemImage: "pencil") { newName = f.title; renaming = f }
                Button("Move to front", systemImage: "arrow.left.to.line") { withAnimation(.spring) { Library.shared.favorites.removeAll { $0.id == f.id }; Library.shared.favorites.insert(f, at: 0) } }
                Picker("Look", systemImage: "square.grid.2x2", selection: Binding(get: { style.marks }, set: { style.marks = $0 })) { ForEach(MarkLook.allCases) { Text($0.name).tag($0) } }.pickerStyle(.menu)
                Button("Remove", systemImage: "trash", role: .destructive) { withAnimation(.spring) { Library.shared.favorites.removeAll { $0.id == f.id } } }
            }
    }
}

/// What stands where Marvin would, in a private tab. He is not there.
struct PrivateMark: View {
    var body: some View { Image(systemName: "sunglasses").font(.system(size: 64, weight: .light)).foregroundStyle(Style.shared.ink).accessibilityHidden(true) }
}

/// The time, large, when Marvin has the day off.
struct Clock: View {
    var body: some View { TimelineView(.everyMinute) { t in Text(t.date.formatted(.dateTime.hour(.defaultDigits(amPM: .omitted)).minute())).display(104, .semibold).monospacedDigit().foregroundStyle(Style.shared.ink).shadow(color: Style.shared.world.dark ? .black.opacity(0.35) : .white.opacity(0.5), radius: 14) } }
}
