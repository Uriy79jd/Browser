import QuickLook
import SwiftUI
import UniformTypeIdentifiers

/// The heading every panel shares.
struct PanelTitle: View {
    var text: String
    var note: String? = nil
    var body: some View {
        let pane = Look.shared.pane
        VStack(alignment: .leading, spacing: 3) {
            Text(text).font(.title(34)).foregroundStyle(pane.words).accessibilityAddTraits(.isHeader)
            if let note { Text(note).font(.plain(16)).foregroundStyle(pane.quiet) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A group of settings on one soft pane.
struct Rack<Content: View>: View {
    var title: String?
    var note: String? = nil
    @ViewBuilder var content: Content
    var body: some View {
        let pane = Look.shared.pane
        VStack(alignment: .leading, spacing: 10) {
            if let title { Text(title).font(.plain(20, .bold)).foregroundStyle(pane.words).padding(.leading, 4).accessibilityAddTraits(.isHeader) }
            VStack(spacing: 0) { content }.padding(.top, -1).background(pane.fill).clipShape(.rect(cornerRadius: 26, style: .continuous))
            if let note { Text(note).font(.plain(13)).foregroundStyle(pane.quiet).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4) }
        }
    }
}
struct RackRow<Trailing: View>: View {
    var title: String
    var note: String? = nil
    @ViewBuilder var trailing: Trailing
    var body: some View {
        let pane = Look.shared.pane
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.plain(17)).foregroundStyle(pane.words)
                if let note { Text(note).font(.plain(13)).foregroundStyle(pane.quiet).fixedSize(horizontal: false, vertical: true) }
            }
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 18).padding(.vertical, 11).frame(minHeight: 54).contentShape(.rect)
        .overlay(alignment: .top) { Rectangle().fill(pane.line).frame(height: 1).padding(.leading, 18) }
    }
}
struct Switch: View {
    var title: String
    var note: String? = nil
    @Binding var on: Bool
    var body: some View {
        RackRow(title: title, note: note) { Toggle(title, isOn: $on).labelsHidden().tint(Look.shared.pane.spot) }
            .onChange(of: on) { _, v in Sounds.shared.toggle(v); Touch.shared.tick() }
            .accessibilityElement(children: .combine)
    }
}

// MARK: - This site

struct SiteView: View {
    @State private var browser = Browser.shared
    @State private var library = Library.shared
    @State private var stamped = false
    var body: some View {
        let pane = Look.shared.pane
        ScrollView {
            if let t = browser.current, let u = t.url {
                let host = t.host, names = t.kept.sorted { $0.value > $1.value }
                VStack(alignment: .leading, spacing: 26) {
                    HStack(spacing: 14) {
                        SiteIcon(url: u, size: 46)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Address.siteName(u)).font(.title(25)).lineLimit(1)
                            Label(t.secure ? "Private connection" : "Not encrypted, so others could read it", systemImage: t.secure ? "lock.fill" : "lock.open").font(.plain(14)).foregroundStyle(t.secure ? pane.quiet : pane.spot)
                        }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        if names.isEmpty { Text(library.trusted.contains(host) ? "Blocking is off here" : "Nothing had to be kept off this page").font(.plain(18, .bold)) }
                        else {
                            Text("^[\(t.keptTotal) request](inflect: true) kept off this page").font(.plain(18, .bold))
                            FlowRow(spacing: 8) { ForEach(names, id: \.key) { n in Text(n.value > 1 ? "\(n.key) ×\(n.value)" : n.key).font(.plain(14, .medium)).padding(.horizontal, 12).frame(height: 32).background(pane.fill, in: .capsule).overlay { Capsule().strokeBorder(Spectrum.across, lineWidth: 1).opacity(0.75) } } }
                        }
                    }
                    Rack(title: nil) {
                        Switch(title: "Block ads and trackers", note: "Turn this off if the site doesn't work", on: Binding(get: { !library.trusted.contains(host) }, set: { v in if v { library.trusted.remove(host) } else { library.trusted.insert(host) }; t.reload() }))
                        Switch(title: "Run the site's scripts", note: "Many sites need these", on: Binding(get: { !library.scriptless.contains(host) }, set: { v in if v { library.scriptless.remove(host) } else { library.scriptless.insert(host) }; t.reload() }))
                    }
                    Button { Task { if await Ask.confirm("Forget \(host)?", "This deletes its cookies and data, and every visit to it. You'll be signed out there.", yes: "Forget") { await browser.forget(host); Sounds.shared.tear(); browser.panel = nil; t.reload(); browser.toast = Toast(text: "\(host) is forgotten", icon: "burst") } } } label: { Label("Forget this site", systemImage: "burst") }
                        .buttonStyle(TintedGlass(pane: pane, wide: true))
                }
                .padding(24).padding(.top, 10)
            }
        }
        .foregroundStyle(pane.words)
    }
}

/// Lays small things out in lines, like words.
struct FlowRow: Layout {
    var spacing: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { place(proposal.width ?? 320, subviews).1 }
    func placeSubviews(in b: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) { for (s, p) in zip(subviews, place(b.width, subviews).0) { s.place(at: CGPoint(x: b.minX + p.x, y: b.minY + p.y), proposal: .unspecified) } }
    private func place(_ w: CGFloat, _ s: Subviews) -> ([CGPoint], CGSize) {
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, out: [CGPoint] = []
        for v in s { let z = v.sizeThatFits(.unspecified); if x + z.width > w, x > 0 { x = 0; y += line + spacing; line = 0 }; out.append(CGPoint(x: x, y: y)); x += z.width + spacing; line = max(line, z.height) }
        return (out, CGSize(width: w, height: y + line))
    }
}

// MARK: - Library

struct LibraryView: View {
    @State private var shelf: Int
    @State private var query = ""
    @State private var library = Library.shared
    @State private var downloads = Downloads.shared
    @State private var preview: URL?
    @State private var bringing = false
    @State private var folder: String?
    @State private var naming: Mark?
    @State private var name = ""
    init(shelf: Int) { self.shelf = shelf }

    var body: some View {
        let pane = Look.shared.pane
        VStack(spacing: 14) {
            PanelTitle(text: ["History", "Bookmarks", "Saved", "Downloads"][shelf]).padding(.horizontal, 24).padding(.top, 30)
            Picker("Shelf", selection: $shelf) { Text("History").tag(0); Text("Bookmarks").tag(1); Text("Saved").tag(2); Text("Files").tag(3) }.pickerStyle(.segmented).padding(.horizontal, 20)
                .onChange(of: shelf) { Sounds.shared.page() }
            if shelf < 3 {
                HStack { Image(systemName: "magnifyingglass").foregroundStyle(pane.quiet); TextField("Search", text: $query).autocorrectionDisabled().textInputAutocapitalization(.never) }
                    .font(.plain(16)).padding(.horizontal, 14).frame(height: 40).background(pane.words.opacity(0.06), in: .capsule).padding(.horizontal, 20)
            }
            List {
                switch shelf { case 0: history(pane); case 1: bookmarks(pane); case 2: saved(pane); default: files(pane) }
            }
            .listStyle(.plain).scrollContentBackground(.hidden).scrollDismissesKeyboard(.immediately)
        }
        .foregroundStyle(pane.words)
        .quickLookPreview($preview)
        .fileImporter(isPresented: $bringing, allowedContentTypes: [.html]) { r in
            guard case .success(let u) = r, u.startAccessingSecurityScopedResource() else { return }
            defer { u.stopAccessingSecurityScopedResource() }
            let n = (try? String(contentsOf: u, encoding: .utf8)).map(library.bring) ?? 0
            if n > 0 { Sounds.shared.stamp() }
            Task { await Ask.tell(n == 0 ? "No new bookmarks" : n == 1 ? "1 bookmark added" : "\(n) bookmarks added", n == 0 ? "Choose the HTML file another browser makes when it exports bookmarks." : "They're in Bookmarks, in the folders they came in.") }
        }
        .alert("Folder", isPresented: Binding(get: { naming != nil }, set: { if !$0 { naming = nil } })) {
            TextField("Folder name", text: $name)
            Button("Move") { if let m = naming, let i = library.marks.firstIndex(where: { $0.id == m.id }) { library.marks[i].folder = name.trimmingCharacters(in: .whitespaces) } }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func go(_ u: URL) { Browser.shared.panel = nil; Browser.shared.go(u) }
    private func fits(_ a: String, _ u: URL?) -> Bool { query.isEmpty || a.localizedCaseInsensitiveContains(query) || (u?.absoluteString.localizedCaseInsensitiveContains(query) ?? false) }
    private func nothing(_ title: String, _ note: String, _ pane: Pane) -> some View {
        VStack(spacing: 8) { Text(title).font(.title(21)); Text(note).font(.plain(15)).foregroundStyle(pane.quiet).multilineTextAlignment(.center) }
            .frame(maxWidth: .infinity).padding(.top, 70).padding(.horizontal, 20).plainRow()
    }
    private func line(_ u: URL?, _ title: String, _ note: String, _ pane: Pane, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack(spacing: 14) {
                SiteIcon(url: u, size: 30)
                VStack(alignment: .leading, spacing: 2) { Text(title).font(.plain(16.5)).lineLimit(1); Text(note).font(.plain(13)).foregroundStyle(pane.quiet).lineLimit(1) }
                Spacer(minLength: 0)
            }.contentShape(.rect)
        }
        .buttonStyle(Squeeze(amount: 0.98)).listRowBackground(Color.clear).listRowSeparatorTint(pane.line).listRowInsets(EdgeInsets(top: 9, leading: 24, bottom: 9, trailing: 24))
    }

    /// Each day opens with its own spectrum: one line of light for every site you went to.
    @ViewBuilder private func history(_ pane: Pane) -> some View {
        let days = Dictionary(grouping: library.visits.lazy.filter { fits($0.title, $0.url) }.prefix(1200)) { Calendar.current.startOfDay(for: $0.date) }.sorted { $0.key > $1.key }
        if days.isEmpty { nothing(query.isEmpty ? "No history yet" : "Nothing matches", query.isEmpty ? "Pages you visit are listed here, on this phone only." : "Try fewer letters.", pane) }
        ForEach(days, id: \.key) { day, list in
            Section {
                ForEach(list) { v in
                    line(v.url, v.title.isEmpty ? Address.full(v.url) : v.title, "\(v.date.formatted(date: .omitted, time: .shortened)) · \(Address.display(v.url))", pane) { go(v.url) }
                        .swipeActions { Button("Forget", role: .destructive) { withAnimation { library.forget([v.id]) }; Sounds.shared.tear() } }
                        .contextMenu {
                            Button("Open in new tab", systemImage: "plus.square.on.square") { Browser.shared.panel = nil; Browser.shared.insert(Tab(url: v.url), after: nil, show: true) }
                            Button("Forget everything from \(Address.display(v.url))", systemImage: "burst", role: .destructive) { withAnimation { library.forget(host: Address.display(v.url)) }; Sounds.shared.tear() }
                        }
                }
            } header: {
                DayStrip(day: day, colors: library.colors(on: day), pane: pane).listRowInsets(EdgeInsets())
            }
            .listSectionSeparator(.hidden)
        }
        if !days.isEmpty, query.isEmpty {
            Menu("Clear history") {
                Button("The last hour") { clear(-3600) }; Button("Today") { clear(Calendar.current.startOfDay(for: .now).timeIntervalSinceNow) }
                Button("The last 7 days") { clear(-7 * 86400) }; Button("All of it", role: .destructive) { clear(-1e10) }
            }
            .font(.plain(16, .medium)).tint(pane.spot).frame(maxWidth: .infinity).padding(.vertical, 18).plainRow()
        }
    }
    private func clear(_ t: Double) { withAnimation { library.forget(since: .now.addingTimeInterval(t)) }; Sounds.shared.tear() }

    @ViewBuilder private func bookmarks(_ pane: Pane) -> some View {
        let list = library.marks.filter { fits($0.title, $0.url) && (query.isEmpty ? $0.folder == (folder ?? "") : true) }
        if let folder, query.isEmpty { Button { withAnimation { self.folder = nil } } label: { Label(folder, systemImage: "chevron.left").font(.plain(18, .bold)) }.padding(.horizontal, 24).padding(.vertical, 8).plainRow() }
        if folder == nil, query.isEmpty { ForEach(library.folders, id: \.self) { f in
            Button { withAnimation { folder = f }; Sounds.shared.page() } label: { HStack(spacing: 14) { Image(systemName: "folder").font(.system(size: 19)).foregroundStyle(pane.spot).frame(width: 30); Text(f).font(.plain(16.5)); Spacer(); Text("\(library.marks.count(where: { $0.folder == f }))").font(.plain(15)).foregroundStyle(pane.quiet); Image(systemName: "chevron.right").font(.system(size: 12, weight: .semibold)).foregroundStyle(pane.quiet) }.contentShape(.rect) }
                .listRowBackground(Color.clear).listRowSeparatorTint(pane.line).listRowInsets(EdgeInsets(top: 12, leading: 24, bottom: 12, trailing: 24))
        } }
        ForEach(list) { m in
            line(m.url, m.title, Address.full(m.url), pane) { go(m.url) }
                .swipeActions { Button("Remove", role: .destructive) { withAnimation { library.marks.removeAll { $0.id == m.id } }; Sounds.shared.tear() } }
                .contextMenu {
                    Button("Move to folder", systemImage: "folder") { name = m.folder; naming = m }
                    Button("Add to home page", systemImage: "plus.app") { if library.stamped(m.url) == nil { library.stamps.insert(Mark(url: m.url, title: Address.siteName(m.url)), at: 0) }; Sounds.shared.stamp() }
                }
        }
        if list.isEmpty, library.folders.isEmpty || !query.isEmpty { nothing(query.isEmpty ? "No bookmarks yet" : "Nothing matches", query.isEmpty ? "Open the menu on any page and tap Bookmark." : "Try fewer letters.", pane) }
        if query.isEmpty, folder == nil {
            HStack(spacing: 26) {
                Button("Bring in bookmarks") { bringing = true }
                if !library.marks.isEmpty { ShareLink("Export", item: export()) }
            }
            .buttonStyle(.borderless).font(.plain(16, .medium)).tint(pane.spot).frame(maxWidth: .infinity).padding(.vertical, 18).plainRow()
        }
    }
    private func export() -> URL { let u = URL.temporaryDirectory.appending(path: "Glint bookmarks.html"); try? library.exported.write(to: u, atomically: true, encoding: .utf8); return u }

    @ViewBuilder private func saved(_ pane: Pane) -> some View {
        let list = library.clippings.filter { fits($0.article.title, $0.url) }
        if list.isEmpty { nothing(query.isEmpty ? "Nothing saved yet" : "Nothing matches", query.isEmpty ? "Save an article from the menu and it's kept here to read without a connection." : "Try fewer letters.", pane) }
        ForEach(list) { c in
            line(c.url, c.article.title, "\(c.article.site) · \(c.article.minutes) min\(c.read ? " · Read" : "")", pane) {
                if let i = library.clippings.firstIndex(where: { $0.id == c.id }) { library.clippings[i].read = true }
                Browser.shared.panel = nil
                Task { try? await Task.sleep(for: .seconds(0.45)); Sounds.shared.page(); Browser.shared.panel = .reader(c.article) }
            }
            .swipeActions { Button("Remove", role: .destructive) { withAnimation { library.clippings.removeAll { $0.id == c.id } }; Sounds.shared.tear() } }
        }
    }

    @ViewBuilder private func files(_ pane: Pane) -> some View {
        if downloads.items.isEmpty { nothing("No downloads yet", "Files you save are kept here, and in the Files app under Glint.", pane) }
        ForEach(downloads.items) { i in
            Button { if i.done, let f = i.file { preview = f } } label: {
                HStack(spacing: 14) {
                    Image(systemName: i.failed ? "exclamationmark.triangle" : "doc").font(.system(size: 21)).foregroundStyle(i.failed ? pane.spot : pane.quiet).frame(width: 30)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(i.name).font(.plain(16.5)).lineLimit(1)
                        if i.done || i.failed { Text(i.failed ? "Didn't finish" : i.bytes.formatted(.byteCount(style: .file))).font(.plain(13)).foregroundStyle(pane.quiet) }
                        else { SpectrumLine(progress: i.progress).frame(height: 10) }
                    }
                    Spacer(minLength: 0)
                    if i.done, let f = i.file { ShareLink(item: f) { Image(systemName: "square.and.arrow.up").frame(width: 40, height: 40) }.buttonStyle(.borderless).tint(pane.quiet).accessibilityLabel("Share \(i.name)") }
                }.contentShape(.rect)
            }
            .buttonStyle(Squeeze(amount: 0.98)).listRowBackground(Color.clear).listRowSeparatorTint(pane.line).listRowInsets(EdgeInsets(top: 9, leading: 24, bottom: 9, trailing: 20))
            .swipeActions { Button("Delete", role: .destructive) { withAnimation { downloads.remove(i) }; Sounds.shared.tear() } }
        }
    }
}

struct DayStrip: View {
    var day: Date
    var colors: [UInt32]
    var pane: Pane
    var body: some View {
        let c = Calendar.current, name = c.isDateInToday(day) ? "Today" : c.isDateInYesterday(day) ? "Yesterday" : day.formatted(.dateTime.weekday(.wide).day().month(.wide))
        VStack(alignment: .leading, spacing: 9) {
            Text(name).font(.plain(18, .bold)).foregroundStyle(pane.words)
            Canvas { g, s in
                let shape = Path(roundedRect: CGRect(origin: .zero, size: s), cornerRadius: 9, style: .continuous)
                g.clip(to: shape)
                g.fill(shape, with: .color(pane.dark ? .black : pane.words.opacity(0.92)))
                g.fill(shape, with: .linearGradient(Gradient(colors: Spectrum.colors.map { $0.opacity(0.16) }), startPoint: .zero, endPoint: CGPoint(x: s.width, y: 0)))
                g.blendMode = .plusLighter
                for (i, k) in colors.enumerated() {
                    var r = Chance(Int(k) + i); let x = 10 + (s.width - 20) * min(1, max(0, Spectrum.place(k) + r.next(-0.02, 0.02))), light = Color(hex: k.mixed(with: 0xFFFFFF, 0.30))
                    g.fill(Path(CGRect(x: x - 22, y: 0, width: 44, height: s.height)), with: .linearGradient(Gradient(colors: [light.opacity(0), light.opacity(0.55), light.opacity(0)]), startPoint: CGPoint(x: x - 22, y: 0), endPoint: CGPoint(x: x + 22, y: 0)))
                    g.fill(Path(CGRect(x: x - 1.2, y: 0, width: 2.4, height: s.height)), with: .color(light))
                }
            }
            .frame(height: 26)
        }
        .padding(.horizontal, 24).padding(.top, 20).padding(.bottom, 8)
        .frame(maxWidth: .infinity, alignment: .leading).background(pane.ground)
        .textCase(nil)
        .accessibilityElement(children: .combine)
    }
}
extension View { func plainRow() -> some View { listRowBackground(Color.clear).listRowSeparator(.hidden).listRowInsets(EdgeInsets()) } }

// MARK: - Settings

struct SettingsView: View {
    @State private var look = Look.shared
    @State private var blocker = Blocker.shared
    var body: some View {
        let pane = look.pane
        ScrollView {
            VStack(spacing: 34) {
                PanelTitle(text: "Settings")
                Rack(title: "Privacy", note: "Nothing about you or what you read is collected. There's no account and no server.") {
                    Switch(title: "Block ads", on: $look.blockAds)
                    Switch(title: "Block trackers", on: $look.blockTrackers)
                    Switch(title: "Hide cookie notices", on: $look.hideCookies)
                    Switch(title: "Clean tracking out of links", on: $look.cleanLinks)
                    Switch(title: "Use secure connections first", on: $look.secureFirst)
                    Switch(title: "Tell sites not to sell my data", note: "Sends the Global Privacy Control signal", on: $look.signal)
                }
                Rack(title: "Block lists", note: "EasyList, EasyPrivacy and Fanboy's Cookie List, made by volunteers at easylist.to.") {
                    RackRow(title: blocker.busy ? "Reading the lists" : "\(blocker.total.formatted()) rules", note: blocker.trouble ? "The last update didn't arrive. The rules you have still work." : blocker.updated.map { "Updated \($0.formatted(.relative(presentation: .named)))" } ?? "Built into the app") {
                        if blocker.busy { ProgressView() } else { Button("Update") { Sounds.shared.tap(); Task { await blocker.build(fresh: true) } }.font(.plain(16, .semibold)).foregroundStyle(pane.spot).frame(height: 44) }
                    }
                }
                Rack(title: "What's kept") {
                    Switch(title: "Keep history", on: $look.keepHistory)
                    Switch(title: "Lock private tabs", note: "With Face ID or your passcode", on: $look.lockPrivate)
                    Switch(title: "Shatter when I leave", note: "Clears history, cookies and website data each time you leave the app. You'll be signed out everywhere.", on: $look.shredOnLeave)
                    RackRow(title: "Put away old tabs", note: "Pinned tabs always stay") {
                        Picker("Put away old tabs", selection: $look.archiveDays) { Text("Never").tag(0); Text("After a day").tag(1); Text("After a week").tag(7); Text("After a month").tag(30) }.labelsHidden().tint(pane.spot)
                    }
                    RackRow(title: "Shatter everything", note: "Tabs, history, cookies and website data") {
                        Button("Shatter") { Task { if await Ask.confirm("Shatter everything?", "This closes every tab and deletes your history, cookies and website data. Bookmarks and saved articles stay.", yes: "Shatter") { Browser.shared.panel = nil; try? await Task.sleep(for: .seconds(0.5)); Browser.shared.shredAll() } } }.font(.plain(16, .semibold)).foregroundStyle(pane.spot).frame(height: 44)
                    }
                }
                Rack(title: "Search") {
                    ForEach(Engine.allCases) { e in
                        Button { look.engine = e; Sounds.shared.tap(); Touch.shared.tick() } label: { RackRow(title: e.name, note: e.note) { if look.engine == e { Image(systemName: "checkmark").font(.system(size: 17, weight: .bold)).foregroundStyle(pane.spot) } } }.buttonStyle(.plain).accessibilityAddTraits(look.engine == e ? .isSelected : [])
                    }
                    if look.engine == .custom { TextField("https://example.com/search?q=%s", text: $look.customEngine).font(.plain(16)).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled().padding(.horizontal, 18).padding(.vertical, 14) }
                    Switch(title: "Suggestions as you type", note: "What you type goes to your search engine. Never in private tabs.", on: $look.suggestions)
                    Switch(title: "Start new tabs with the keyboard up", on: $look.keyboardFirst)
                }
                Rack(title: "Pages") {
                    Switch(title: "Darken bright pages", note: "With dark glass", on: $look.darkPages)
                    Switch(title: "Let sites you visit tint the light", on: $look.visits)
                }
                Rack(title: "Sound and touch", note: "Sounds follow your silent switch.") {
                    Switch(title: "Sounds", on: $look.sounds)
                    if look.sounds {
                        RackRow(title: "Volume") { Slider(value: $look.volume, in: 0.1...1) { on in if !on { Sounds.shared.step() } }.frame(width: 170).tint(pane.spot).accessibilityLabel("Volume") }
                        Switch(title: "Taps while typing", on: $look.typing)
                    }
                    Switch(title: "Haptics", on: $look.haptics)
                }
                Remark(title: "Summaries", text: Writer.about)
                Remark(title: "Default browser", text: "Apple decides which apps can be the default browser, and Glint would need its approval first.")
            }
            .padding(.horizontal, 24).padding(.top, 30).padding(.bottom, 60).frame(maxWidth: 640).frame(maxWidth: .infinity)
        }
        .foregroundStyle(pane.words)
        .animation(.snappy, value: look.sounds).animation(.snappy, value: look.engine)
    }
}

struct Remark: View {
    var title: String
    var text: String
    var body: some View {
        let pane = Look.shared.pane
        VStack(alignment: .leading, spacing: 6) { Text(title).font(.plain(20, .bold)).accessibilityAddTraits(.isHeader); Text(text).font(.plain(15)).foregroundStyle(pane.quiet).fixedSize(horizontal: false, vertical: true) }
            .foregroundStyle(pane.words).padding(.horizontal, 4).frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Glass

struct GlassView: View {
    @State private var look = Look.shared
    @State private var icon = UIApplication.shared.alternateIconName
    @State private var editing = false       // which of the two is being chosen, when there are two
    var body: some View {
        let pane = look.pane, chosen = look.mode == .match && editing ? look.dark : look.light
        ScrollView {
            VStack(spacing: 34) {
                PanelTitle(text: "Glass", note: "Each has its own light, lettering and tune")
                VStack(spacing: 12) {
                    Picker("When", selection: $look.mode) { Text("One glass").tag(Look.Mode.one); Text("Light and dark").tag(Look.Mode.match) }.pickerStyle(.segmented)
                    if look.mode == .match { Picker("Choosing", selection: $editing) { Text("In light mode").tag(false); Text("In dark mode").tag(true) }.pickerStyle(.segmented) }
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 18)], spacing: 26) {
                    ForEach(Pane.all) { p in
                        Button { choose(p) } label: { Swatch(pane: p, on: chosen == p.id, words: pane) }.buttonStyle(Squeeze(amount: 0.96)).accessibilityLabel("\(p.name). \(p.note)").accessibilityAddTraits(chosen == p.id ? .isSelected : []).accessibilityIdentifier("glass-\(p.id)")
                    }
                }
                VStack(alignment: .leading, spacing: 14) {
                    Text("How pages arrive").font(.plain(20, .bold)).frame(maxWidth: .infinity, alignment: .leading)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 98), spacing: 14)], spacing: 16) {
                        ForEach(Opening.allCases) { o in
                            let on = look.opening == o, shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
                            Button { look.opening = o; Sounds.shared.depart(); Touch.shared.tick() } label: {
                                VStack(spacing: 8) {
                                    ZStack {
                                        Color.white.overlay { VStack(spacing: 7) { ForEach(0..<7, id: \.self) { i in Capsule().fill(.black.opacity(0.12)).frame(width: i % 3 == 2 ? 44 : 66, height: 5).frame(maxWidth: .infinity, alignment: .leading) } }.padding(14) }
                                        if o != .none { VeilView(pane: pane, opening: o, seed: UInt32(Opening.allCases.firstIndex(of: o)! + 3), loops: true) }
                                    }
                                    .frame(height: 142).clipShape(shape).overlay { shape.strokeBorder(on ? pane.spot : pane.line, lineWidth: on ? 3 : 1) }
                                    Text(o.name).font(.plain(14, on ? .semibold : .regular))
                                }
                            }.buttonStyle(Squeeze(amount: 0.96)).accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 14) {
                    Text("App icon").font(.plain(20, .bold)).frame(maxWidth: .infinity, alignment: .leading)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 66), spacing: 16)], spacing: 16) {
                        ForEach(Pane.all) { p in
                            let n = p.id == "prism" ? nil : "Icon-\(p.id)", on = icon == n
                            Button { UIApplication.shared.setAlternateIconName(n); icon = n; Sounds.shared.stamp() } label: {
                                Image("icon-\(p.id)").resizable().scaledToFit().frame(width: 66, height: 66).clipShape(.rect(cornerRadius: 16, style: .continuous)).padding(4).overlay { if on { RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(pane.spot, lineWidth: 3) } }
                            }.buttonStyle(Squeeze()).accessibilityLabel("\(p.name) icon").accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }
                }
            }
            .padding(.horizontal, 24).padding(.top, 30).padding(.bottom, 60).frame(maxWidth: 680).frame(maxWidth: .infinity)
        }
        .foregroundStyle(pane.words)
    }
    private func choose(_ p: Pane) {
        if look.mode == .match, editing { look.dark = p.id } else { look.light = p.id }
        Sounds.shared.tune(to: p)
        Touch.shared.arrive()
        Task { try? await Task.sleep(for: .seconds(0.15)); Sounds.shared.change() }
    }
}

struct Swatch: View {
    var pane: Pane
    var on: Bool
    var words: Pane
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        VStack(alignment: .leading, spacing: 10) {
            Group { if let i = Shine.picture(pane, size: CGSize(width: 170, height: 196), word: "Aa") { Image(uiImage: i).resizable().scaledToFill() } else { pane.ground } }
                .frame(height: 196).frame(maxWidth: .infinity).clipShape(shape)
                .overlay { shape.strokeBorder(on ? words.spot : .white.opacity(0.5), lineWidth: on ? 3.5 : 1) }
                .shadow(color: .black.opacity(0.18), radius: on ? 14 : 8, y: on ? 8 : 4).scaleEffect(on ? 1.02 : 1)
            VStack(alignment: .leading, spacing: 1) { Text(pane.name).font(Font(pane.face.font(18) as CTFont)).foregroundStyle(words.words); Text(pane.note).font(.plain(13)).foregroundStyle(words.quiet).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading) }.padding(.horizontal, 4)
        }
        .animation(.spring(duration: 0.45, bounce: 0.35), value: on)
    }
}
