import SwiftUI

/// All the themes, laid out like a shop where everything is already yours.
struct ThemesSheet: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ThemeShelves()
                .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
        }
        .themeStage().presentationDragIndicator(.visible)
    }
}

struct ThemeShelves: View {
    enum Aisle: Hashable { case fresh, saved, kind(World.Kind), shade(Bool)
        var title: String { switch self { case .fresh: "New"; case .saved: "Saved"; case .kind(let k): k.rawValue; case .shade(let d): d ? "Dark" : "Light" } }
        @MainActor var worlds: [World] {
            switch self {
            case .fresh: World.all.filter(\.fresh)
            case .saved: Style.shared.saved.compactMap { id in World.all.first { $0.id == id } }
            case .kind(let k): World.all.filter { $0.kind == k }.sorted { $0.fresh && !$1.fresh }
            case .shade(let d): World.all.filter { $0.dark == d }
            }
        }
    }

    @State private var style = Style.shared
    @State private var find = ""
    @State private var place = Place.shared

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 32) {
                if find.trimmingCharacters(in: .whitespaces).isEmpty {
                    using
                    front
                    if !style.saved.isEmpty { shelf(.saved) }
                    shelf(.fresh)
                    ForEach(World.Kind.allCases, id: \.self) { shelf(.kind($0)) }
                    VStack(alignment: .leading, spacing: 13) { PhotosRow(now: style.own.id) { style.wear($0) } }
                    HStack(spacing: 12) { door(false); door(true) }
                } else {
                    let hits = Self.search(find)
                    if hits.isEmpty { ContentUnavailableView.search(text: find).padding(.top, 60) } else { ThemeGrid(worlds: hits) }
                }
            }
            .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 30)
        }
        .navigationTitle("Themes")
        .searchable(text: $find, placement: .navigationBarDrawer(displayMode: .always), prompt: "Blue, calm, night…")
        .navigationDestination(for: Aisle.self) { a in
            ScrollView { ThemeGrid(worlds: a.worlds).padding(20) }.navigationTitle(a.title)
        }
    }

    /// Finds themes by name, by what they are like, or by colour.
    static func search(_ s: String) -> [World] {
        let words = s.lowercased().split(separator: " ").map(String.init)
        return World.all.filter { w in
            let hay = ([w.name, w.line, w.kind.rawValue, w.dark ? "dark" : "light bright", w.fresh ? "new" : ""] + w.hues).joined(separator: " ").lowercased()
            return words.allSatisfy(hay.contains)
        }
    }

    // MARK: What is on now

    private var using: some View {
        let now = style.own
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                WorldPicture(world: now).frame(width: 58, height: 74).clipShape(.rect(cornerRadius: 15, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Using now").label(13, .medium).foregroundStyle(.secondary)
                    Text(now.name).display(23, .semibold).lineLimit(1)
                    Text(style.mode == .one ? now.line : style.mode == .appearance ? "Changes with light and dark mode" : "Follows the time of day").label(14).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                Menu {
                    Picker("When it changes", selection: Binding(get: { style.mode }, set: { m in Sounds.shared.toggle(true); Haptics.shared.tick(); withAnimation(.spring(duration: 0.45)) { style.mode = m }; if m == .day { Place.shared.ask() } })) {
                        ForEach(SkyMode.allCases) { m in Label(m.name, systemImage: m == .one ? "square" : m == .appearance ? "circle.lefthalf.filled" : "sun.horizon").tag(m) }
                    }
                } label: { Image(systemName: style.mode == .one ? "square.stack" : style.mode == .appearance ? "circle.lefthalf.filled" : "sun.horizon").font(.system(size: 18, weight: .medium)).frame(width: 46, height: 46).background(.quaternary, in: .circle) }
                    .accessibilityLabel("When it changes")
            }
            .padding(12).background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 26, style: .continuous))
            if style.hushed { Label("Private tabs are always grey. Your theme is back as soon as you leave.", systemImage: "sunglasses").label(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            if style.mode == .day, place.refused { Text("Without your location, this goes by the clock.").label(14).foregroundStyle(.secondary) }
        }
    }

    // MARK: The window

    /// A few at the front, different every day.
    private var picks: [World] {
        let all = World.latest.map(World.named), day = Calendar.current.ordinality(of: .day, in: .era, for: .now) ?? 0
        return (0..<5).map { all[(day * 5 + $0) % all.count] }.reduce(into: []) { if !$0.contains($1) { $0.append($1) } }
    }
    private var front: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 14) {
                ForEach(picks) { w in
                    ThemeDoor(id: w.id, among: picks.map(\.id), corner: 30) { spot in
                        WorldPicture(world: w, tall: true).frame(width: 300, height: 372).clipped()
                            .overlay(alignment: .bottom) {
                                HStack(alignment: .bottom) {
                                    VStack(alignment: .leading, spacing: 3) { Text("New").label(13, .semibold).opacity(0.85); Text(w.name).display(29, .bold); Text(w.line).label(15).opacity(0.9).lineLimit(2).multilineTextAlignment(.leading) }
                                    Spacer(minLength: 10)
                                    UseButton(world: w)
                                }
                                .foregroundStyle(.white).padding(18).padding(.top, 60).background { LinearGradient(colors: [.clear, .black.opacity(0.62)], startPoint: .top, endPoint: .bottom) }
                            }
                            .clipShape(.rect(cornerRadius: 30, style: .continuous))
                            .whereabouts(spot)
                            .scrollTransition(axis: .horizontal) { v, p in v.scaleEffect(1 - abs(p.value) * 0.07).opacity(1 - abs(p.value) * 0.25) }
                    }.accessibilityLabel("\(w.name). \(w.line)")
                }
            }.scrollTargetLayout().padding(.horizontal, 20)
        }.scrollIndicators(.hidden).scrollTargetBehavior(.viewAligned).padding(.horizontal, -20)
    }

    // MARK: Shelves

    private func shelf(_ a: Aisle) -> some View {
        let list = a.worlds
        return VStack(alignment: .leading, spacing: 13) {
            NavigationLink(value: a) {
                HStack(spacing: 6) { Text(a.title).display(23, .semibold); Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundStyle(.secondary); Spacer(); Text("\(list.count)").label(15, .medium).foregroundStyle(.secondary) }.contentShape(.rect)
            }.buttonStyle(.plain).accessibilityAddTraits(.isHeader)
            ScrollView(.horizontal) {
                LazyHStack(alignment: .top, spacing: 13) { ForEach(list) { w in ThemeCard(world: w, among: list).frame(width: 124) } }.padding(.horizontal, 20)
            }.scrollIndicators(.hidden).padding(.horizontal, -20).frame(height: 212)
        }
    }
    private func door(_ dark: Bool) -> some View {
        let two = World.all.filter { $0.dark == dark && $0.fresh }.prefix(2)
        return NavigationLink(value: Aisle.shade(dark)) {
            HStack(spacing: 0) { ForEach(Array(two)) { WorldPicture(world: $0).frame(maxWidth: .infinity).frame(height: 96).clipped() } }
                .overlay { Color.black.opacity(dark ? 0.32 : 0.16) }
                .overlay { Label(dark ? "Dark" : "Light", systemImage: dark ? "moon.fill" : "sun.max.fill").label(18, .semibold).foregroundStyle(.white).shadow(color: .black.opacity(0.4), radius: 5) }
                .clipShape(.rect(cornerRadius: 24, style: .continuous))
        }.buttonStyle(Press())
    }
}

struct ThemeGrid: View {
    var worlds: [World]
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 13)], spacing: 20) { ForEach(worlds) { ThemeCard(world: $0, among: worlds) } }
    }
}

/// One theme on a shelf.
struct ThemeCard: View {
    var world: World
    var among: [World]
    private var style: Style { .shared }
    var body: some View {
        let on = style.own.id == world.id, shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        ThemeDoor(id: world.id, among: among.map(\.id), corner: 22) { spot in
            VStack(alignment: .leading, spacing: 0) {
                Color.clear.aspectRatio(0.80, contentMode: .fit).overlay { WorldPicture(world: world) }.clipShape(shape)
                    .overlay { shape.strokeBorder(style.accent, lineWidth: on ? 3.5 : 0) }
                    .overlay(alignment: .topTrailing) {
                        if on { Image(systemName: "checkmark").font(.system(size: 12, weight: .heavy)).foregroundStyle(style.onAccent).frame(width: 26, height: 26).background(style.accent, in: .circle).padding(9) }
                        else if style.saved.contains(world.id) { Image(systemName: "heart.fill").font(.system(size: 13)).foregroundStyle(.white).shadow(color: .black.opacity(0.4), radius: 3).padding(12) }
                    }
                    .whereabouts(spot)
                Text(world.name).label(16, .semibold).lineLimit(1).padding(.top, 9)
                Text(world.dark ? "Dark" : "Light").label(13).foregroundStyle(.secondary)
            }
        }
        .accessibilityLabel("\(world.name). \(world.line)").accessibilityAddTraits(on ? .isSelected : [])
        .contextMenu {
            Button("Use", systemImage: "checkmark") { style.wear(world.id) }
            Button(style.saved.contains(world.id) ? "Unsave" : "Save", systemImage: "heart") { style.keep(world.id) }
        }
    }
}

/// Puts a theme on without leaving the shelf.
struct UseButton: View {
    var world: World
    private var style: Style { .shared }
    var body: some View {
        let on = style.own.id == world.id
        Button { style.wear(world.id) } label: { Text(on ? "On" : "Use").label(15, .bold).foregroundStyle(on ? .white : .black).padding(.horizontal, 20).frame(height: 36).background(on ? AnyShapeStyle(.white.opacity(0.26)) : AnyShapeStyle(.white), in: .capsule).contentShape(.capsule) }
            .buttonStyle(Press()).accessibilityLabel(on ? "\(world.name) is on" : "Use \(world.name)")
    }
}

/// A theme, full size and moving, with Marvin in it. Swipe for the next one.
struct ThemePage: View {
    var start: String
    var among: [String]
    @Binding var at: String
    var safe = EdgeInsets()
    var close: () -> Void
    @State private var style = Style.shared
    @State private var twin = { let m = Marvin(); m.dozes = false; return m }()
    @State private var live = false        // moving, once the page is in place
    @State private var here = false        // the words and buttons, which come in over the picture

    var body: some View {
        let w = World.named(at), saved = style.saved.contains(w.id)
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(among, id: \.self) { id in
                    GeometryReader { g in
                        WorldPicture(world: .named(id), tall: true, wide: g.size.width > g.size.height * 1.15).frame(width: g.size.width, height: g.size.height).clipped()
                        if live, id == at { SkyCanvasView(world: .named(id)).transition(.opacity) }
                    }
                    .containerRelativeFrame([.horizontal, .vertical]).clipped()
                }
            }.scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging).scrollPosition(id: Binding(get: { at }, set: { if let v = $0 { at = v } })).scrollIndicators(.hidden).ignoresSafeArea()
        .overlay(alignment: .top) {
            MarvinView(brain: twin, color: style.chosen ?? Color(w.ink)).frame(width: 300, height: 300).shadow(color: w.dark ? .black.opacity(0.38) : .white.opacity(0.55), radius: 12)
                .contentShape(.circle).onTapGesture { p in twin.poke(CGPoint(x: p.x / 150 - 1, y: 1 - p.y / 150)) }.accessibilityLabel(style.marvin).padding(.top, 70).padding(.trailing, safe.trailing).opacity(style.alone || !here ? 0 : 1).allowsHitTesting(!style.alone)
        }
        .overlay(alignment: .bottom) { card(w, saved).frame(maxWidth: 560).padding(.bottom, max(safe.bottom - 8, 0)).padding(.leading, safe.leading).padding(.trailing, safe.trailing).opacity(here ? 1 : 0).offset(y: here ? 0 : 26) }
        .overlay(alignment: .top) {
            HStack {
                Button { close() } label: { Image(systemName: "xmark").font(.system(size: 17, weight: .semibold)).frame(width: 48, height: 48).contentShape(.circle) }.buttonStyle(Press()).glass(.circle).accessibilityLabel("Close").accessibilityIdentifier("theme-close")
                Spacer()
                Button { style.keep(w.id); if !saved { twin.play(.love) } } label: { Image(systemName: saved ? "heart.fill" : "heart").font(.system(size: 18, weight: .semibold)).contentTransition(.symbolEffect(.replace)).frame(width: 48, height: 48).contentShape(.circle) }
                    .buttonStyle(Press()).glass(.circle).accessibilityLabel(saved ? "Unsave" : "Save")
            }
            .foregroundStyle(Color(w.ink)).environment(\.colorScheme, w.dark ? .dark : .light).padding(.leading, 16 + safe.leading).padding(.trailing, 16 + safe.trailing).padding(.top, 16).opacity(here ? 1 : 0)
        }
        .task {
            withAnimation(.easeOut(duration: 0.28)) { here = true }
            try? await Task.sleep(for: .seconds(0.45)); withAnimation(.easeOut(duration: 0.4)) { live = true }
        }
        .onChange(of: at) { _, _ in Haptics.shared.tick(); twin.play(.peek) }
    }

    private func card(_ w: World, _ saved: Bool) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(w.name).display(30, .bold)
                Text(w.line).label(16).opacity(0.85).fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 8) {
                tag(w.kind.rawValue, "square.grid.2x2"); tag(w.dark ? "Dark" : "Light", w.dark ? "moon" : "sun.max")
                Spacer(minLength: 0)
                HStack(spacing: -7) { ForEach([0, 1, 2, 6, 3], id: \.self) { i in Circle().fill(Color(w.sky[i])).frame(width: 21, height: 21).overlay { Circle().strokeBorder(.white.opacity(0.6), lineWidth: 1) } } }.accessibilityHidden(true)
            }
            if style.mode == .appearance {
                HStack(spacing: 10) {
                    use("In light mode", style.lightID == w.id, w) { style.lightID = w.id }
                    use("In dark mode", style.darkID == w.id, w) { style.darkID = w.id }
                }
            } else { use(style.own.id == w.id && style.mode == .one ? "Using it" : "Use this theme", style.own.id == w.id && style.mode == .one, w) { style.mode = .one; style.worldID = w.id } }
        }
        .foregroundStyle(Color(w.ink))
        .padding(20).glassEffect(.regular.tint((w.dark ? Color.black : .white).opacity(0.28)), in: .rect(cornerRadius: 34, style: .continuous))
        .environment(\.colorScheme, w.dark ? .dark : .light)
        .padding(.horizontal, 14).padding(.bottom, 8)
        .animation(.easeInOut(duration: 0.3), value: w)
    }
    private func tag(_ s: String, _ icon: String) -> some View { Label(s, systemImage: icon).labelStyle(.titleAndIcon).label(13, .medium).lineLimit(1).fixedSize().padding(.horizontal, 11).frame(height: 29).background(.primary.opacity(0.10), in: .capsule) }
    private func use(_ title: String, _ on: Bool, _ w: World, _ f: @escaping () -> Void) -> some View {
        Button { f(); style.worn(w); twin.play(.cheer) } label: {
            Label(title, systemImage: on ? "checkmark" : "paintbrush").labelStyle(.titleAndIcon).label(17, .semibold).foregroundStyle(on ? Color(w.ink) : Color(w.onAccent)).frame(maxWidth: .infinity).frame(height: 52)
                .background(on ? AnyShapeStyle(.primary.opacity(0.12)) : AnyShapeStyle(Color(w.accent)), in: .capsule).contentShape(.capsule).contentTransition(.opacity)
        }.buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
    }
}
