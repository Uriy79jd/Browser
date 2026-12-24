import SwiftUI
import QuickLook

struct LibraryView: View {
    enum Part: String, CaseIterable, Identifiable {
        case favorites = "Favorites", history = "History", archive = "Archive", downloads = "Downloads"
        var id: String { rawValue }
    }
    @Environment(Browser.self) private var browser
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @State private var part = Part.favorites
    @State private var pages: [Page] = []
    @State private var words = ""
    @State private var preview: URL?
    @State private var clearing = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Section", selection: $part) { ForEach(Part.allCases) { Text($0.rawValue).tag($0) } }
                    .pickerStyle(.segmented).padding(.horizontal, 16).padding(.vertical, 8)
                if part == .downloads { files } else { list }
            }
            .background(look.paper)
            .navigationTitle("Library").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Close", systemImage: "xmark") { dismiss() }.accessibilityIdentifier("close-library") }
                if part == .history || part == .archive, !pages.isEmpty {
                    ToolbarItem(placement: .topBarTrailing) { Button("Clear") { clearing = true } }
                }
            }
            .confirmationDialog(part == .history ? "Clear all history?" : "Clear the archive?", isPresented: $clearing, titleVisibility: .visible) {
                Button("Clear", role: .destructive) { browser.library.clear(part == .history ? .history : .archive); pages = [] }
            }
        }
        .quickLookPreview($preview)
    }

    private var shelf: Library.Shelf { switch part { case .history: .history; case .archive: .archive; default: .favorites } }

    private var list: some View {
        List {
            ForEach(days, id: \.0) { day, group in
                Section(day) {
                    ForEach(group) { page in
                        Button { dismiss(); browser.rest(); browser.open(page.url, from: nil) } label: {
                            HStack(spacing: 12) {
                                SiteIcon(host: page.host, side: 34)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(page.name).font(.body.weight(.medium)).foregroundStyle(look.ink).lineLimit(1)
                                    Text(page.host).font(.subheadline).foregroundStyle(look.faint).lineLimit(1)
                                }
                            }
                        }
                        .swipeActions { Button("Delete", systemImage: "trash", role: .destructive) { browser.library.remove(page.url, from: shelf); pages.removeAll { $0 == page } } }
                        .listRowBackground(look.card)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .searchable(text: $words, prompt: "Search \(part.rawValue.lowercased())")
        .overlay { if pages.isEmpty { empty } }
        .task(id: "\(part)\(words)") { pages = await browser.library.pages(on: shelf, matching: words) }
    }

    private var days: [(String, [Page])] {
        guard part != .favorites else { return pages.isEmpty ? [] : [("", pages)] }
        var out: [(String, [Page])] = []
        for p in pages {
            let c = Calendar.current, name = c.isDateInToday(p.date) ? "Today" : c.isDateInYesterday(p.date) ? "Yesterday" : p.date.formatted(.dateTime.weekday(.wide).month().day())
            if out.last?.0 == name { out[out.count - 1].1.append(p) } else { out.append((name, [p])) }
        }
        return out
    }

    private var empty: some View {
        let usual = switch part {
        case .favorites: "Tap the star in a page's menu to keep it here. Favorites also show above the search field."
        case .history: "Pages you visit will be listed here."
        case .archive: "Tabs you close or haven't opened in a while move here."
        case .downloads: "Files you download will be listed here."
        }
        return Text(words.isEmpty ? usual : "Nothing matches \"\(words)\".").font(.body).foregroundStyle(look.faint).multilineTextAlignment(.center).padding(40)
    }

    private var files: some View {
        List {
            ForEach(browser.downloads.items) { item in
                Button { if item.done { preview = item.file } } label: {
                    HStack(spacing: 12) {
                        Image(systemName: item.failed ? "exclamationmark.triangle" : "doc").font(.title3).foregroundStyle(look.accent).frame(width: 34)
                        VStack(alignment: .leading, spacing: 5) {
                            Text(item.name).font(.body.weight(.medium)).foregroundStyle(look.ink).lineLimit(1)
                            if item.failed { Text("Didn't download").font(.subheadline).foregroundStyle(look.faint) }
                            else if !item.done { ProgressView(value: item.progress) }
                        }
                        Spacer()
                        if item.done, let file = item.file { ShareLink(item: file) { Image(systemName: "square.and.arrow.up").frame(width: 44, height: 44) }.buttonStyle(.borderless) }
                    }
                }
                .swipeActions { Button("Delete", systemImage: "trash", role: .destructive) { browser.downloads.remove(item) } }
                .listRowBackground(look.card)
            }
        }
        .scrollContentBackground(.hidden)
        .overlay { if browser.downloads.items.isEmpty { empty } }
        .onAppear { browser.downloads.load() }
    }
}
