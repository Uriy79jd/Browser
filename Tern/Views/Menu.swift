import SwiftUI

struct MenuPanel: View {
    @Environment(Browser.self) private var browser
    @Environment(Prefs.self) private var prefs
    @Environment(\.look) private var look

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let tab = browser.current, let url = tab.url, tab.brief == nil { page(tab, url) }
            else if let brief = browser.current?.brief {
                row("Search the web for this", "magnifyingglass") { browser.submit(brief.question) }
                row("Write it again", "arrow.clockwise") { browser.rest(); browser.reload() }
                line
            }
            HStack(spacing: 0) {
                wide("Library", "books.vertical") { browser.rest(); browser.sheet = .library }
                wide("Settings", "gearshape") { browser.rest(); browser.sheet = .settings }
            }
        }
        .padding(.vertical, 10)
        .accessibilityAction(.escape) { browser.rest() }
    }

    @ViewBuilder private func page(_ tab: Tab, _ url: URL) -> some View {
        HStack(spacing: 12) {
            SiteIcon(host: tab.host, side: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text(tab.name).font(.body.weight(.semibold)).lineLimit(1)
                Text(tab.host).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            Button { browser.toggleFavorite() } label: {
                Image(systemName: browser.isFavorite ? "star.fill" : "star").font(.title3.weight(.semibold)).foregroundStyle(browser.isFavorite ? look.accent : .primary)
                    .frame(width: 44, height: 44).contentShape(.circle).contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.plain).accessibilityLabel(browser.isFavorite ? "Remove from favorites" : "Add to favorites").accessibilityIdentifier("favorite")
        }
        .padding(.leading, 18).padding(.trailing, 10).padding(.top, 4).padding(.bottom, 12)

        HStack(spacing: 8) {
            tile("Summary", "text.line.first.and.arrowtriangle.forward") { browser.summarize() }
            tile("Reader", "textformat.size") { browser.openReader() }
            tile("Find", "text.magnifyingglass") { browser.find() }
            ShareLink(item: url) { TileFace(name: "Share", icon: "square.and.arrow.up") }.buttonStyle(.plain)
        }
        .padding(.horizontal, 14).padding(.bottom, 8)

        row("Reload", "arrow.clockwise") { browser.rest(); browser.reload() }
        if tab.canGoForward { row("Forward", "chevron.right") { browser.rest(); tab.web?.goForward() } }
        flag("Block ads and trackers here", "shield.lefthalf.filled", on: !prefs.openSites.contains(tab.host)) { browser.toggleShield() }
        flag("Desktop site", "desktopcomputer", on: prefs.desktop.contains(tab.host)) { browser.toggleDesktop() }
        HStack(spacing: 14) {
            Image(systemName: "textformat").frame(width: 26)
            Text("Text size")
            Spacer()
            Button { browser.setZoom(browser.zoom - 0.1) } label: { Image(systemName: "minus").frame(width: 44, height: 40).contentShape(.rect) }.accessibilityLabel("Smaller text")
            Button { browser.setZoom(1) } label: { Text(browser.zoom, format: .percent.precision(.fractionLength(0))).monospacedDigit().frame(minWidth: 50) }.accessibilityLabel("Reset text size")
            Button { browser.setZoom(browser.zoom + 0.1) } label: { Image(systemName: "plus").frame(width: 44, height: 40).contentShape(.rect) }.accessibilityLabel("Larger text")
        }
        .buttonStyle(.plain).fontWeight(.medium).padding(.leading, 18).padding(.trailing, 8).frame(minHeight: 46)
        line
    }

    private var line: some View { Rectangle().fill(.primary.opacity(0.10)).frame(height: 1).padding(.horizontal, 18).padding(.vertical, 6) }

    private func tile(_ name: String, _ icon: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { TileFace(name: name, icon: icon) }.buttonStyle(.plain).accessibilityIdentifier(name)
    }

    private func row(_ name: String, _ icon: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack(spacing: 14) { Image(systemName: icon).frame(width: 26); Text(name); Spacer() }
                .fontWeight(.medium).padding(.horizontal, 18).frame(minHeight: 46).contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private func flag(_ name: String, _ icon: String, on: Bool, _ act: @escaping () -> Void) -> some View {
        Toggle(isOn: Binding(get: { on }, set: { _ in act() })) {
            HStack(spacing: 14) { Image(systemName: icon).frame(width: 26); Text(name).lineLimit(1) }.fontWeight(.medium)
        }
        .tint(look.accent).padding(.horizontal, 18).frame(minHeight: 46)
    }

    private func wide(_ name: String, _ icon: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Label(name, systemImage: icon).fontWeight(.semibold).frame(maxWidth: .infinity, minHeight: 46).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityIdentifier(name)
    }
}

struct TileFace: View {
    let name: String, icon: String
    var body: some View {
        VStack(spacing: 7) {
            Image(systemName: icon).font(.title3.weight(.medium)).frame(height: 24)
            Text(name).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 70)
        .background(.primary.opacity(0.08), in: .rect(cornerRadius: 20, style: .continuous))
        .contentShape(.rect)
    }
}
