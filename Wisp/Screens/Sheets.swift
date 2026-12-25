import QuickLook
import SwiftUI
import WebKit

/// Everything you can do with this page, and the way to the rest of the app.
struct MenuSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var browser = Browser.shared
    @State private var style = Style.shared
    @State private var library = Library.shared

    var body: some View {
        let t = browser.current, page = t.url != nil
        ScrollView {
            VStack(spacing: 14) {
                if page, let u = t.url {
                    HStack(spacing: 13) {
                        SiteIcon(url: u, size: 46)
                        VStack(alignment: .leading, spacing: 2) { Text(t.name).display(18, .semibold).lineLimit(1); Text(t.host).label(14).foregroundStyle(.secondary).lineLimit(1) }
                        Spacer(minLength: 0)
                        Orb(icon: "arrow.clockwise", label: "Reload", size: 46) { act { t.reload() } }.background(.quaternary, in: .circle)
                    }
                    .padding(.bottom, 2)
                    shield(t)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 10) {
                        tile("Share", "square.and.arrow.up") { dismiss(); later { share([u]) } }
                        tile(library.isFavorite(u) ? "Saved" : "Bookmark", library.isFavorite(u) ? "bookmark.fill" : "bookmark") { let on = library.toggleFavorite(u, title: t.title); Sounds.shared.keep(); Haptics.shared.double(); if on { Marvin.shared.play(.nod) } }
                        tile("Reader", "text.page") { read(t) }
                        tile("Find", "text.magnifyingglass") { dismiss(); later { t.web?.findInteraction?.presentFindNavigator(showingReplace: false) } }
                        tile("Forward", "chevron.right", off: !t.canGoForward) { act { t.forward() } }
                        tile(library.desktop.contains(t.host) ? "Mobile" : "Desktop", library.desktop.contains(t.host) ? "iphone" : "desktopcomputer") { act { if library.desktop.remove(t.host) == nil { library.desktop.insert(t.host) }; t.web?.reloadFromOrigin() } }
                        tile("PDF", "doc.richtext") { pdf(t) }
                        tile("Print", "printer") { dismiss(); later { let p = UIPrintInteractionController.shared; if let f = t.web?.viewPrintFormatter() { p.printFormatter = f; p.present(animated: true) } } }
                    }
                    HStack {
                        Label("Text size", systemImage: "textformat.size").label(17)
                        Spacer()
                        Stepper { Text("\(Int(t.zoom * 100))%").label(17, .medium).monospacedDigit() } onIncrement: { t.zoom = min(3, t.zoom + 0.1); Sounds.shared.pluck(0.6) } onDecrement: { t.zoom = max(0.5, t.zoom - 0.1); Sounds.shared.pluck(0.45) }.fixedSize()
                    }
                    .padding(.horizontal, 16).padding(.vertical, 10).background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 20, style: .continuous))
                }
                VStack(spacing: 0) {
                    line("New tab", "plus") { act { browser.new() } }
                    line("New private tab", "sunglasses") { act { browser.new(private: true) } }
                    line("History, bookmarks and downloads", "books.vertical") { browser.sheet = .library }
                    line("Customize \(style.marvin) and Wisp", "paintpalette") { browser.sheet = .customize }
                    line("Settings", "gearshape", last: true) { browser.sheet = .settings }
                }
                .background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 22, style: .continuous))
            }
            .padding(18).padding(.top, 8)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents(page ? [.fraction(0.78), .large] : [.height(370)]).presentationDragIndicator(.visible)
    }

    private func shield(_ t: WebTab) -> some View {
        let on = style.shields && !library.open.contains(t.host)
        return Button {
            guard style.shields else { style.shields = true; browser.applyShields(); t.reload(); return }
            if library.open.remove(t.host) == nil { library.open.insert(t.host) }
            Sounds.shared.toggle(!library.open.contains(t.host)); Haptics.shared.double(); t.applyRules(for: t.url); t.stopped = 0; t.reload()
        } label: {
            HStack(spacing: 14) {
                Image(systemName: on ? "shield.lefthalf.filled" : "shield.slash").font(.system(size: 24, weight: .medium)).foregroundStyle(on ? style.accent : .secondary).contentTransition(.symbolEffect(.replace)).frame(width: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(on ? "Ads and trackers blocked" : "Blocking is off here").label(17, .semibold)
                    Text(on ? (t.stopped > 0 ? "\(t.stopped) caught on this page. Tap to allow." : "Tap if this site looks broken.") : "Tap to turn it back on.").label(14).foregroundStyle(.secondary).contentTransition(.numericText())
                }
                Spacer(minLength: 0)
            }
            .padding(16).background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 22, style: .continuous)).contentShape(.rect)
        }.buttonStyle(Press())
    }
    private func tile(_ title: String, _ icon: String, off: Bool = false, _ f: @escaping () -> Void) -> some View {
        Button { Sounds.shared.tap(); f() } label: {
            VStack(spacing: 8) { Image(systemName: icon).font(.system(size: 21, weight: .regular)).frame(height: 26).contentTransition(.symbolEffect(.replace)); Text(title).label(13, .medium).lineLimit(1).minimumScaleFactor(0.8) }
                .frame(maxWidth: .infinity).frame(height: 78).background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 20, style: .continuous)).contentShape(.rect)
        }.buttonStyle(Press()).disabled(off).opacity(off ? 0.4 : 1)
    }
    private func line(_ title: String, _ icon: String, last: Bool = false, _ f: @escaping () -> Void) -> some View {
        Button { Sounds.shared.tap(); f() } label: {
            HStack(spacing: 14) { Image(systemName: icon).font(.system(size: 18)).frame(width: 28); Text(title).label(17); Spacer() }
                .padding(.horizontal, 16).frame(minHeight: 52).contentShape(.rect)
                .overlay(alignment: .bottom) { if !last { Divider().padding(.leading, 58) } }
        }.buttonStyle(Press())
    }
    private func act(_ f: () -> Void) { f(); dismiss() }
    private func later(_ f: @escaping () -> Void) { Task { try? await Task.sleep(for: .seconds(0.55)); f() } }
    private func read(_ t: WebTab) {
        Task {
            guard let a = await t.read(), a.readable else { Sounds.shared.lost(); Marvin.shared.play(.shake); dismiss(); browser.toast = Toast("Nothing to read here", icon: "text.page.slash"); return }
            Sounds.shared.open(); browser.sheet = .reader(a)
        }
    }
    private func pdf(_ t: WebTab) {
        Task {
            guard let d = try? await t.web?.pdf(configuration: WKPDFConfiguration()) else { return }
            let clean = String(t.name.map { $0.isLetter || $0.isNumber || $0 == " " ? $0 : "-" }.prefix(60))
            let f = FileManager.default.temporaryDirectory.appending(path: clean + ".pdf")
            try? d.write(to: f); dismiss(); later { share([f]) }
        }
    }
}

struct LibrarySheet: View {
    enum Part: String, CaseIterable { case history = "History", bookmarks = "Bookmarks", downloads = "Downloads" }
    @Environment(\.dismiss) private var dismiss
    @State private var part = Part.history
    @State private var find = ""
    @State private var library = Library.shared
    @State private var downloads = Downloads.shared
    @State private var look: URL?
    @State private var clearing = false

    var body: some View {
        NavigationStack {
            Group {
                switch part {
                case .history: history
                case .bookmarks: bookmarks
                case .downloads: files
                }
            }
            .buttonStyle(.plain).scrollContentBackground(.hidden)
            .safeAreaInset(edge: .top) { Picker("Show", selection: $part) { ForEach(Part.allCases, id: \.self) { Text($0.rawValue) } }.pickerStyle(.segmented).padding(.horizontal, 18).padding(.bottom, 6) }
            .navigationTitle(part.rawValue).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } }
                if part == .history, !library.visits.isEmpty { ToolbarItem(placement: .primaryAction) { Button("Clear") { clearing = true } } }
            }
        }
        .onChange(of: part) { _, p in Sounds.shared.tap(); Haptics.shared.tick(); find = "" }
        .confirmationDialog("Clear history", isPresented: $clearing, titleVisibility: .visible) {
            Button("Last hour") { clear(.now.addingTimeInterval(-3600)) }
            Button("Today") { clear(Calendar.current.startOfDay(for: .now)) }
            Button("Everything", role: .destructive) { clear(nil) }
        }
        .quickLookPreview($look)
        .presentationDragIndicator(.visible)
    }
    private func clear(_ since: Date?) { Sounds.shared.sweep(); Sounds.shared.close(); withAnimation(.spring) { library.clear(since: since) } }
    private func open(_ u: URL) { dismiss(); let b = Browser.shared; if !b.isHome { b.insert(WebTab(isPrivate: b.isPrivate), after: b.current, show: true) }; b.go(u) }

    private var history: some View {
        let list = library.search(find), days = Dictionary(grouping: list) { Calendar.current.startOfDay(for: $0.date) }
        return List {
            ForEach(days.keys.sorted(by: >), id: \.self) { d in
                Section(day(d)) {
                    ForEach(days[d]!) { v in
                        Button { open(v.url) } label: { entry(v.url, v.title, Address.short(v.url), v.date.formatted(date: .omitted, time: .shortened)) }
                            .swipeActions { Button("Delete", systemImage: "trash", role: .destructive) { withAnimation { library.remove(v) } } }
                            .contextMenu { Button("Copy link", systemImage: "link") { UIPasteboard.general.url = v.url }; Button("Bookmark", systemImage: "bookmark") { library.toggleFavorite(v.url, title: v.title) } }
                    }
                }
            }
        }
        .searchable(text: $find, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search history")
        .overlay { if list.isEmpty { ContentUnavailableView(find.isEmpty ? "No history yet" : "Nothing matches", systemImage: "clock", description: Text(find.isEmpty ? "Pages you visit will be listed here." : "Try fewer words.")) } }
    }
    private var bookmarks: some View {
        List {
            ForEach(library.favorites) { f in
                Button { open(f.url) } label: { entry(f.url, f.title, Address.short(f.url), nil) }
                    .swipeActions(edge: .leading) { Button(f.onHome ? "Hide from new tab" : "Show on new tab", systemImage: f.onHome ? "eye.slash" : "eye") { if let i = library.favorites.firstIndex(of: f) { library.favorites[i].onHome.toggle() } }.tint(Style.shared.accent) }
            }
            .onDelete { library.favorites.remove(atOffsets: $0) }.onMove { library.favorites.move(fromOffsets: $0, toOffset: $1) }
        }
        .toolbar { ToolbarItem(placement: .primaryAction) { EditButton() } }
        .overlay { if library.favorites.isEmpty { ContentUnavailableView("No bookmarks", systemImage: "bookmark", description: Text("Save a page from the menu to keep it here.")) } }
    }
    private var files: some View {
        List {
            ForEach(downloads.items) { i in
                Button { if i.state == .done { look = i.file } } label: {
                    HStack(spacing: 14) {
                        Image(systemName: i.state == .failed ? "exclamationmark.triangle" : i.state == .done ? "doc.fill" : "arrow.down").font(.system(size: 20)).frame(width: 34)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(i.name).label(17).lineLimit(1)
                            if i.state == .running { ProgressView(value: i.progress) } else { Text(i.state == .failed ? "Didn't finish" : i.size.formatted(.byteCount(style: .file))).label(13).foregroundStyle(.secondary) }
                        }
                    }.contentShape(.rect)
                }
                .swipeActions { Button("Delete", systemImage: "trash", role: .destructive) { withAnimation { downloads.remove(i) } }; if let f = i.file, i.state == .done { Button("Share", systemImage: "square.and.arrow.up") { share([f]) }.tint(Style.shared.accent) } }
            }
        }
        .foregroundStyle(.primary)
        .overlay { if downloads.items.isEmpty { ContentUnavailableView("No downloads", systemImage: "arrow.down.circle", description: Text("Files you download are kept here and in the Files app.")) } }
    }
    private func entry(_ u: URL, _ title: String, _ sub: String, _ time: String?) -> some View {
        HStack(spacing: 13) {
            SiteIcon(url: u, size: 34)
            VStack(alignment: .leading, spacing: 2) { Text(title).label(17).lineLimit(1); Text(sub).label(13).foregroundStyle(Color.secondary).lineLimit(1) }
            Spacer(minLength: 0)
            if let time { Text(time).label(13).foregroundStyle(Color.secondary).monospacedDigit() }
        }
        .foregroundStyle(Color.primary).contentShape(.rect)
    }
    private func day(_ d: Date) -> String { Calendar.current.isDateInToday(d) ? "Today" : Calendar.current.isDateInYesterday(d) ? "Yesterday" : d.formatted(.dateTime.weekday(.wide).month(.wide).day()) }
}

/// The page with everything but its words and pictures taken away.
struct ReaderSheet: View {
    var article: Article
    @Environment(\.dismiss) private var dismiss
    @AppStorage("readerSize") private var size = 19.0
    @State private var voice = Voice()
    private var style: Style { .shared }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 10) {
                        if !article.site.isEmpty { Text(article.site).label(15, .medium).foregroundStyle(style.accent) }
                        Text(article.title).display(32, .bold)
                        Text([article.by, "\(max(1, article.words / 230)) min read"].filter { !$0.isEmpty && !$0.hasPrefix("http") }.joined(separator: ", ")).label(15).foregroundStyle(.secondary)
                    }.padding(.bottom, 6)
                    ForEach(article.blocks) { b in block(b).background { if voice.now == b.i { RoundedRectangle(cornerRadius: 12).fill(style.accent.opacity(0.14)).padding(-8) } }.animation(.easeInOut, value: voice.now) }
                }
                .padding(.horizontal, 24).padding(.vertical, 12).frame(maxWidth: 680).frame(maxWidth: .infinity)
            }
            .textSelection(.enabled)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } }
                ToolbarItemGroup(placement: .primaryAction) {
                    Button(voice.on ? "Stop reading aloud" : "Read aloud", systemImage: voice.on ? "stop.fill" : "speaker.wave.2") { voice.on ? voice.stop() : voice.start(article) }
                    Menu("Text", systemImage: "textformat.size") {
                        Button("Larger", systemImage: "plus") { size = min(30, size + 2); Sounds.shared.pluck(0.6) }
                        Button("Smaller", systemImage: "minus") { size = max(14, size - 2); Sounds.shared.pluck(0.45) }
                        Picker("Lettering", selection: Binding(get: { style.lettering }, set: { style.lettering = $0 })) { ForEach(Lettering.allCases) { Text($0.name).tag($0) } }
                    }
                }
            }
        }
        .onDisappear { voice.stop() }
        .presentationDragIndicator(.visible)
    }
    @ViewBuilder private func block(_ b: Article.Block) -> some View {
        switch b.t {
        case "h": Text(b.s).display(size * ((b.n ?? 2) <= 2 ? 1.35 : 1.15), .semibold).padding(.top, 10).accessibilityAddTraits(.isHeader)
        case "q": Text(b.s).font(.system(size: size, design: style.lettering.design)).italic().lineSpacing(size * 0.35).padding(.leading, 18).overlay(alignment: .leading) { Capsule().fill(style.accent).frame(width: 3) }
        case "c": ScrollView(.horizontal) { Text(b.s).font(.system(size: size * 0.78, design: .monospaced)).padding(14) }.background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 14))
        case "li": HStack(alignment: .firstTextBaseline, spacing: 12) { Circle().fill(style.accent).frame(width: 6, height: 6).offset(y: -3); Text(b.s).font(.system(size: size, design: style.lettering.design)).lineSpacing(size * 0.32) }
        case "img":
            if let u = b.u.flatMap(URL.init) {
                VStack(alignment: .leading, spacing: 8) {
                    AsyncImage(url: u, transaction: Transaction(animation: .easeOut)) { p in if let i = p.image { i.resizable().scaledToFit().clipShape(.rect(cornerRadius: 16, style: .continuous)) } else if p.error == nil { RoundedRectangle(cornerRadius: 16).fill(.quaternary).frame(height: 180) } }
                    if !b.s.isEmpty { Text(b.s).label(14).foregroundStyle(.secondary) }
                }
            }
        default: Text(b.s).font(.system(size: size, design: style.lettering.design)).lineSpacing(size * 0.38)
        }
    }
}
