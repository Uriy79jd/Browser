import SwiftUI

/// A site's icon as a round button. Small icons sit in the middle of a white disc instead of being blown up.
struct SiteDisc: View {
    var url: URL?
    var size: CGFloat = 62
    var body: some View {
        let icon = Icons.shared.icon(url)
        ZStack {
            if let i = icon, i.size.width * i.scale >= 100 { Color.white; Image(uiImage: i).resizable().interpolation(.high).scaledToFill() }
            else if let i = icon { Color.white; Image(uiImage: i).resizable().interpolation(.high).scaledToFit().frame(width: size * 0.5, height: size * 0.5) }
            else { SiteIcon(url: url, size: size) }
        }
        .frame(width: size, height: size).clipShape(.circle)
        .overlay { Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.1), .black.opacity(0.08)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8) }
        .shadow(color: .black.opacity(0.26), radius: size * 0.13, y: size * 0.07)
        .animation(.easeOut(duration: 0.3), value: icon != nil).accessibilityHidden(true)
    }
}

/// Your bookmarks: round icons and their names, nothing else.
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
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 80), spacing: 8)], spacing: 22) {
                ForEach(list) { f in
                    card(f).transition(.scale(scale: 0.85).combined(with: .opacity))
                        .draggable(f.id.uuidString) { SiteDisc(url: f.url) }
                        .dropDestination(for: String.self) { ids, _ in
                            guard let id = ids.first.flatMap(UUID.init), id != f.id, let a = library.favorites.firstIndex(where: { $0.id == id }), let b = library.favorites.firstIndex(where: { $0.id == f.id }) else { return false }
                            withAnimation(.spring(duration: 0.4, bounce: 0.2)) { let x = library.favorites.remove(at: a); library.favorites.insert(x, at: b) }; Haptics.shared.soft(); return true
                        } isTargeted: { on in withAnimation(.easeOut(duration: 0.15)) { if on { over = f.id } else if over == f.id { over = nil } } }
                }
            }.padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 30).animation(.spring(duration: 0.4, bounce: 0.2), value: list.map(\.id))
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
        Button { if editing { rename(f) } else { Sounds.shared.tap(); open(f.url) } } label: {
            VStack(spacing: 9) {
                SiteDisc(url: f.url, size: 66).overlay { Circle().strokeBorder(style.accent, lineWidth: over == f.id ? 3 : 0).padding(-5) }
                Text(f.title).label(13, .medium).lineLimit(1).foregroundStyle(Color.primary)
            }.frame(maxWidth: .infinity).contentShape(.rect)
        }
        .buttonStyle(Press())
        .overlay(alignment: .top) {
            if editing { Button { remove(f) } label: { Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.white).frame(width: 25, height: 25).background(Color(white: 0.35), in: .circle).overlay { Circle().strokeBorder(Color(uiColor: .systemBackground), lineWidth: 2) }.padding(9).contentShape(.rect) }.buttonStyle(Press()).offset(x: 27, y: -13).accessibilityLabel("Remove \(f.title)").transition(.scale.combined(with: .opacity)) }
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
