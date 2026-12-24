import SwiftUI

/// Everything you can do with a page, on one pane of glass.
struct MenuView: View {
    var paper: Paper
    @State private var browser = Browser.shared
    @State private var library = Library.shared
    @State private var size = 1.0

    var body: some View {
        let t = browser.current, home = browser.isHome
        VStack(spacing: 14) {
            if let t, !home, let u = t.url {
                HStack(spacing: 8) {
                    tile("chevron.right", "Forward", on: t.canGoForward) { t.forward(); Sounds.shared.page() }
                    tile(library.marked(u) == nil ? "bookmark" : "bookmark.fill", library.marked(u) == nil ? "Bookmark" : "Bookmarked", lit: library.marked(u) != nil) { mark(u, t) }
                    tile("square.and.arrow.up", "Share") { close(); browser.panel = .share(u) }
                    tile("rectangle.compress.vertical", "Fold up") { close(); browser.foldUp() }
                }
                VStack(spacing: 0) {
                    row("text.alignleft", "Read as an article") { read(t) }
                    row("square.and.arrow.down.on.square", "Save to read later") { save(t) }
                    row(library.stamped(u) == nil ? "seal" : "seal.fill", library.stamped(u) == nil ? "Stamp on home page" : "Take off home page") { stamp(u, t) }
                    row("text.magnifyingglass", "Find on page") { close(); t.web?.findInteraction?.presentFindNavigator(showingReplace: false) }
                    row(t.translated ? "arrow.uturn.backward" : "character.bubble", t.translated ? "Show original" : "Translate") { close(); Translating.shared.toggle(t) }
                    row(library.desktop.contains(t.host) ? "iphone" : "desktopcomputer", library.desktop.contains(t.host) ? "Ask for phone site" : "Ask for desktop site") { desktop(t) }
                    row("printer", "Print or save as PDF") { close(); printOut(t) }
                    HStack(spacing: 0) {
                        Image(systemName: "textformat.size").font(.system(size: 17)).frame(width: 34).foregroundStyle(.secondary)
                        Text("Text size").font(.plain(16.5)).padding(.leading, 10)
                        Spacer()
                        Button { zoom(t, -0.1) } label: { Image(systemName: "minus").frame(width: 44, height: 44).contentShape(.rect) }.accessibilityLabel("Smaller text")
                        Text(size.formatted(.percent.precision(.fractionLength(0)))).font(.plain(15, .medium)).monospacedDigit().contentTransition(.numericText(value: size)).frame(width: 52)
                        Button { zoom(t, 0.1) } label: { Image(systemName: "plus").frame(width: 44, height: 44).contentShape(.rect) }.accessibilityLabel("Larger text")
                    }
                    .padding(.leading, 10).frame(height: 46)
                }
            } else {
                VStack(spacing: 0) {
                    row("plus", "New tab") { close(); browser.newTab(search: true) }
                    row("eye.slash", "New private tab") { close(); browser.newTab(private: true) }
                    if let c = browser.closed.first { row("arrow.uturn.backward", "Reopen \(c.title.isEmpty ? Address.display(c.url) : c.title)") { close(); browser.reopen() } }
                }
            }
            HStack(spacing: 8) {
                tile("books.vertical", "Library", badge: Downloads.shared.active) { close(); browser.panel = .library(0) }
                tile("swatchpalette", "Papers") { close(); browser.panel = .papers }
                tile("gearshape", "Settings") { close(); browser.panel = .settings }
                tile("scissors", "Shred") { close(); Task { if await Ask.confirm("Shred everything?", "This closes every tab and deletes your history, cookies and website data. Bookmarks and saved articles stay.", yes: "Shred") { browser.shredAll() } } }
            }
        }
        .padding(14)
        .glassEffect(.regular.tint(Color(uiColor: .systemBackground).opacity(home ? 0.35 : 0.55)), in: .rect(cornerRadius: 32, style: .continuous))
        .onAppear { size = t?.zoom ?? 1 }
        .accessibilityIdentifier("menu")
    }

    private func close() { withAnimation(.spring(duration: 0.32, bounce: 0.1)) { browser.menu = false } }

    private func tile(_ icon: String, _ name: String, on: Bool = true, lit: Bool = false, badge: Int = 0, _ act: @escaping () -> Void) -> some View {
        Button { Sounds.shared.tap(); act() } label: {
            VStack(spacing: 6) {
                Image(systemName: icon).font(.system(size: 19, weight: .medium)).foregroundStyle(lit ? AnyShapeStyle(paper.spot) : AnyShapeStyle(.primary)).contentTransition(.symbolEffect(.replace)).frame(height: 24)
                    .overlay(alignment: .topTrailing) { if badge > 0 { Circle().fill(paper.spot).frame(width: 8, height: 8).offset(x: 5) } }
                Text(name).font(.plain(12, .medium)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity).frame(height: 66)
            .background(.primary.opacity(0.07), in: .rect(cornerRadius: 19, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(Squeeze()).disabled(!on).opacity(on ? 1 : 0.35)
    }
    private func row(_ icon: String, _ name: String, _ act: @escaping () -> Void) -> some View {
        Button { Sounds.shared.tap(); act() } label: {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.system(size: 17)).frame(width: 34).foregroundStyle(.secondary)
                Text(name).font(.plain(16.5)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10).frame(height: 44).contentShape(.rect)
        }
        .buttonStyle(Squeeze(amount: 0.98))
    }

    private func mark(_ u: URL, _ t: Tab) {
        let on = library.toggle(u, t.name)
        if on { Sounds.shared.stamp(); Touch.shared.thud() }
        browser.toast = Toast(text: on ? "Bookmarked" : "Bookmark removed", icon: on ? "bookmark.fill" : "bookmark")
    }
    private func stamp(_ u: URL, _ t: Tab) {
        close()
        if let s = library.stamped(u) { library.stamps.removeAll { $0.id == s.id }; Sounds.shared.tear(); return }
        library.stamps.insert(Mark(url: u, title: Address.siteName(u)), at: 0)
        Sounds.shared.stamp(); Touch.shared.thud()
        browser.toast = Toast(text: "Stamped on your home page", icon: "seal.fill")
    }
    private func read(_ t: Tab) {
        close()
        Task { if let a = await t.read(), a.readable { Sounds.shared.page(); browser.panel = .reader(a) } else { browser.toast = Toast(text: "There's no article on this page", icon: "text.alignleft") } }
    }
    private func save(_ t: Tab) {
        close()
        Task {
            guard let a = await t.read(), a.readable else { browser.toast = Toast(text: "There's no article to save here", icon: "text.alignleft"); return }
            library.clippings.removeAll { $0.url == t.url }
            library.clippings.insert(Clipping(url: t.url, article: a), at: 0)
            Sounds.shared.tear(); Touch.shared.soft()
            browser.toast = Toast(text: "Saved to read offline", icon: "checkmark.circle")
        }
    }
    private func desktop(_ t: Tab) {
        close()
        if library.desktop.contains(t.host) { library.desktop.remove(t.host) } else { library.desktop.insert(t.host) }
        t.reload()
    }
    private func zoom(_ t: Tab, _ by: Double) { let n = min(2, max(0.5, ((t.zoom + by) * 10).rounded() / 10)); withAnimation(.snappy) { size = n }; t.zoom = n; Sounds.shared.tap() }
    private func printOut(_ t: Tab) {
        guard let w = t.web else { return }
        let p = UIPrintInteractionController.shared, i = UIPrintInfo(dictionary: nil)
        i.jobName = t.name; i.outputType = .general
        p.printInfo = i; p.printFormatter = w.viewPrintFormatter()
        p.present(animated: true)
    }
}
