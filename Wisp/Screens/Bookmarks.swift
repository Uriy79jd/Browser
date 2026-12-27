import SwiftUI

/// A site's icon, large and filled to the edge like an app's. Small icons sit in the middle of a tile instead of being blown up.
struct SiteTile: View {
    var url: URL?
    var size: CGFloat = 56
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.27, style: .continuous), icon = Icons.shared.icon(url)
        ZStack {
            if let i = icon, i.size.width * i.scale >= 100 { Image(uiImage: i).resizable().interpolation(.high).scaledToFill().background(.white) }
            else if let i = icon { Color.white; Image(uiImage: i).resizable().interpolation(.high).scaledToFit().frame(width: size * 0.52, height: size * 0.52) }
            else { SiteIcon(url: url, size: size) }
        }
        .frame(width: size, height: size).clipShape(shape)
        .overlay { shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0.08), .black.opacity(0.06)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8) }
        .shadow(color: .black.opacity(0.20), radius: size * 0.10, y: size * 0.05)
        .animation(.easeOut(duration: 0.3), value: icon != nil).accessibilityHidden(true)
    }
}

/// A site's own color: its icon, enormous and out of focus, over a little of the theme's. White and grey icons still come out warm that way.
struct SiteWash: View {
    var url: URL?
    var strength = 0.42
    var body: some View {
        let a = Style.shared.accent
        ZStack {
            Rectangle().fill(Color(uiColor: .secondarySystemBackground))
            LinearGradient(colors: [a.opacity(0.26), a.opacity(0.07)], startPoint: .topLeading, endPoint: .bottomTrailing)
            GeometryReader { g in if let i = Icons.shared.icon(url) { let d = max(g.size.width, g.size.height) * 1.1; Image(uiImage: i).resizable().scaledToFill().frame(width: d, height: d).blur(radius: d * 0.18).saturation(1.5).opacity(strength).position(x: g.size.width * 0.62, y: g.size.height * 0.3) } }
        }.clipped().allowsHitTesting(false).accessibilityHidden(true)
    }
}

/// Your bookmarks as cards, each washed in its own site's colors.
struct Bookmarks: View {
    var find: String
    var open: (URL) -> Void
    @Binding var editing: Bool
    @State private var library = Library.shared
    @State private var renaming: Favorite?
    @State private var name = ""
    @State private var over: UUID?
    private var style: Style { .shared }

    var body: some View {
        let words = find.lowercased().split(separator: " "), list = library.favorites.filter { f in words.allSatisfy { (f.title + " " + f.url.absoluteString).lowercased().contains($0) } }
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 152), spacing: 12)], spacing: 12) {
                ForEach(list) { f in
                    card(f).transition(.scale(scale: 0.85).combined(with: .opacity))
                        .draggable(f.id.uuidString) { SiteTile(url: f.url, size: 64) }
                        .dropDestination(for: String.self) { ids, _ in
                            guard let id = ids.first.flatMap(UUID.init), id != f.id, let a = library.favorites.firstIndex(where: { $0.id == id }), let b = library.favorites.firstIndex(where: { $0.id == f.id }) else { return false }
                            withAnimation(.spring(duration: 0.4, bounce: 0.2)) { let x = library.favorites.remove(at: a); library.favorites.insert(x, at: b) }; Haptics.shared.soft(); return true
                        } isTargeted: { on in withAnimation(.easeOut(duration: 0.15)) { if on { over = f.id } else if over == f.id { over = nil } } }
                }
            }.padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 30).animation(.spring(duration: 0.4, bounce: 0.2), value: list.map(\.id))
        }
        .overlay {
            if library.favorites.isEmpty { ContentUnavailableView("No bookmarks yet", systemImage: "bookmark", description: Text("Open a page you like, tap the panel button, then Bookmark. It'll be kept here.")) }
            else if list.isEmpty { ContentUnavailableView("Nothing matches", systemImage: "magnifyingglass", description: Text("Try fewer words.")) }
        }
        .alert("Rename", isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField("Name", text: $name)
            Button("Save") { if let r = renaming, let i = library.favorites.firstIndex(where: { $0.id == r.id }), !name.isEmpty { library.favorites[i].title = name } }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func card(_ f: Favorite) -> some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        return Button { if editing { rename(f) } else { Sounds.shared.tap(); open(f.url) } } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top) { SiteTile(url: f.url, size: 50); Spacer(minLength: 0) }
                Spacer(minLength: 12)
                Text(f.title).label(17, .semibold).lineLimit(1).foregroundStyle(Color.primary)
                Text(Address.display(f.url)).label(13).lineLimit(1).foregroundStyle(Color.primary.opacity(0.62)).padding(.top, 1)
            }
            .padding(15).frame(maxWidth: .infinity, alignment: .leading).frame(height: 142)
            .background { SiteWash(url: f.url) }.clipShape(shape)
            .overlay { shape.strokeBorder(over == f.id ? AnyShapeStyle(style.accent) : AnyShapeStyle(Color.primary.opacity(0.07)), lineWidth: over == f.id ? 3 : 1) }
            .contentShape(shape)
        }
        .buttonStyle(Press())
        .overlay(alignment: .topTrailing) {
            if editing {
                Button { remove(f) } label: { Image(systemName: "xmark").font(.system(size: 13, weight: .bold)).foregroundStyle(.white).frame(width: 30, height: 30).background(.black.opacity(0.55), in: .circle).padding(7).contentShape(.rect) }.buttonStyle(Press()).accessibilityLabel("Remove \(f.title)").transition(.scale.combined(with: .opacity))
            } else if f.onHome { Image(systemName: "house.fill").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.primary.opacity(0.4)).padding(17).allowsHitTesting(false).accessibilityHidden(true) }
        }
        .contextMenu {
            Button("Open in new tab", systemImage: "plus.square.on.square") { Browser.shared.insert(WebTab(url: f.url, title: f.title), after: nil, show: true); Browser.shared.sheet = nil }
            Button("Rename", systemImage: "pencil") { rename(f) }
            Button(f.onHome ? "Hide from new tab" : "Show on new tab", systemImage: f.onHome ? "eye.slash" : "house") { if let i = library.favorites.firstIndex(where: { $0.id == f.id }) { library.favorites[i].onHome.toggle() }; Haptics.shared.tick() }
            Button("Copy link", systemImage: "link") { UIPasteboard.general.url = f.url }
            Button("Remove", systemImage: "trash", role: .destructive) { remove(f) }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("bookmark-card")
    }
    private func rename(_ f: Favorite) { name = f.title; renaming = f }
    private func remove(_ f: Favorite) { Sounds.shared.close(); Haptics.shared.tick(); withAnimation(.spring(duration: 0.4)) { library.favorites.removeAll { $0.id == f.id } } }
}
