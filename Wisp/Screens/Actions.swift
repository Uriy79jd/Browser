import SwiftUI
import WebKit

/// The buttons in the panel. You choose which ones are there, and in what order.
enum QuickAction: String, CaseIterable, Identifiable {
    case share, save, reader, listen, find, copy, forward, top, desktop, darken, pdf, print, duplicate, close, newTab, privateTab, reopen, tidy, history, themes, customize, settings
    var id: String { rawValue }
    static let standard: [QuickAction] = [.share, .save, .reader, .find, .listen, .desktop, .copy, .close]
    static let most = 12

    var title: String {
        switch self {
        case .share: "Share"; case .save: "Bookmark"; case .reader: "Reader"; case .listen: "Listen"; case .find: "Find"; case .copy: "Copy link"; case .forward: "Forward"; case .top: "To the top"
        case .desktop: "Desktop"; case .darken: "Darken"; case .pdf: "PDF"; case .print: "Print"; case .duplicate: "Duplicate"; case .close: "Close tab"; case .newTab: "New tab"; case .privateTab: "Private"
        case .reopen: "Reopen"; case .tidy: "Tidy tabs"; case .history: "Library"; case .themes: "Themes"; case .customize: "Customize"; case .settings: "Settings"
        }
    }
    var icon: String {
        switch self {
        case .share: "square.and.arrow.up"; case .save: "bookmark"; case .reader: "text.page"; case .listen: "speaker.wave.2"; case .find: "text.magnifyingglass"; case .copy: "link"; case .forward: "chevron.right"; case .top: "arrow.up.to.line"
        case .desktop: "desktopcomputer"; case .darken: "moon"; case .pdf: "doc.richtext"; case .print: "printer"; case .duplicate: "plus.square.on.square"; case .close: "xmark"; case .newTab: "plus"; case .privateTab: "sunglasses"
        case .reopen: "arrow.uturn.backward"; case .tidy: "square.stack.3d.up"; case .history: "books.vertical"; case .themes: "paintpalette"; case .customize: "slider.horizontal.3"; case .settings: "gearshape"
        }
    }
    var line: String {
        switch self {
        case .share: "Send this page to someone"; case .save: "Keep it, or let it go"; case .reader: "Just the words and pictures"; case .listen: "Hear the page read aloud"; case .find: "Look for a word on the page"; case .copy: "Copy the page's address"
        case .forward: "Go forward a page"; case .top: "Jump back to the start"; case .desktop: "Switch between desktop and mobile"; case .darken: "Turn bright websites dark"; case .pdf: "Save the page as a file"; case .print: "Print the page"
        case .duplicate: "Open it again in a new tab"; case .close: "Close this tab"; case .newTab: "Start fresh"; case .privateTab: "Open a private tab"; case .reopen: "Bring back the last tab you closed"; case .tidy: "Close copies and empty tabs"
        case .history: "History, bookmarks and downloads"; case .themes: "Open the theme store"; case .customize: "Marvin, sounds and loading"; case .settings: "Search, blocking and privacy"
        }
    }
    /// Only makes sense with a website open.
    var needsPage: Bool { switch self { case .newTab, .privateTab, .reopen, .tidy, .history, .themes, .customize, .settings, .close: false; default: true } }

    /// Lit up, like a switch that is on.
    @MainActor func lit(_ t: WebTab) -> Bool {
        switch self {
        case .save: t.url.map { Library.shared.isFavorite($0) } ?? false
        case .desktop: Library.shared.desktop.contains(t.host)
        case .darken: Style.shared.darkPages
        case .listen: Voice.page.on
        default: false
        }
    }
    @MainActor func off(_ t: WebTab, _ a: Article?) -> Bool {
        switch self {
        case .reader, .listen: a?.readable != true && !Voice.page.on
        case .forward: !t.canGoForward
        case .reopen: Browser.shared.closed.isEmpty
        case .tidy: Browser.shared.clutter(private: t.isPrivate).isEmpty
        default: false
        }
    }
    @MainActor func face(_ t: WebTab) -> (String, String) {
        switch self {
        case .save where lit(t): ("Saved", "bookmark.fill")
        case .listen where lit(t): ("Stop", "stop.fill")
        case .darken where lit(t): ("Dark", "moon.fill")
        default: (title, icon)
        }
    }
    /// Switches leave the panel open, so you can see them change.
    var stays: Bool { self == .save || self == .darken }

    /// Dark websites, everywhere at once.
    @MainActor static func dim(_ v: Bool) {
        Style.shared.darkPages = v; Sounds.shared.toggle(v); Haptics.shared.tick()
        for x in Browser.shared.tabs { Task { _ = try? await x.web?.evaluateJavaScript(v ? Scripts.dark : Scripts.undark, in: nil, contentWorld: Scripts.world) } }
    }

    @MainActor func run(_ t: WebTab, _ a: Article?) {
        let b = Browser.shared, lib = Library.shared, style = Style.shared
        switch self {
        case .share: if let u = t.url { handOver([u]) }
        case .save: if let u = t.url { let on = lib.toggleFavorite(u, title: t.title); Sounds.shared.keep(); Haptics.shared.double(); if on { Marvin.shared.play(.love) } }
        case .reader: if let a { b.sheet = .reader(a) }
        case .listen: if Voice.page.on { Voice.page.stop() } else if let a { Voice.page.start(a); b.note("Reading aloud", icon: "speaker.wave.2") }
        case .find: t.web?.findInteraction?.presentFindNavigator(showingReplace: false)
        case .copy: if let u = t.url { UIPasteboard.general.url = u; Sounds.shared.keep(); b.note("Link copied", icon: "link") }
        case .forward: t.forward()
        case .top: t.scroll(top: true)
        case .desktop: if lib.desktop.remove(t.host) == nil { lib.desktop.insert(t.host) }; t.web?.reloadFromOrigin()
        case .darken: Self.dim(!style.darkPages)
        case .pdf:
            Task {
                guard let d = try? await t.web?.pdf(configuration: WKPDFConfiguration()) else { return }
                let clean = String(t.name.map { $0.isLetter || $0.isNumber || $0 == " " ? $0 : "-" }.prefix(60)), f = FileManager.default.temporaryDirectory.appending(path: clean + ".pdf")
                try? d.write(to: f); handOver([f])
            }
        case .print: let p = UIPrintInteractionController.shared; if let f = t.web?.viewPrintFormatter() { p.printFormatter = f; p.present(animated: true) }
        case .duplicate: b.duplicate(t)
        case .close: Sounds.shared.close(); b.close(t)
        case .newTab: b.new()
        case .privateTab: b.new(private: true)
        case .reopen: if let c = b.closed.first { b.reopen(c) }
        case .tidy: let extra = b.clutter(private: t.isPrivate); for x in extra { b.close(x) }; Sounds.shared.sweep(); b.note("\(extra.count) closed", icon: "square.stack.3d.up")
        case .history: b.sheet = .library
        case .themes: b.sheet = .themes
        case .customize: b.sheet = .customize
        case .settings: b.sheet = .settings
        }
    }
}

/// Choosing what is in the panel: the buttons and their order, and whether Marvin is there to ask.
struct PanelEditor: View {
    @State private var style = Style.shared
    var body: some View {
        let chosen = style.quick, rest = QuickAction.allCases.filter { !chosen.contains($0) }
        List {
            Section {
                PanelPreview(actions: chosen).listRowBackground(Color.clear).listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            }
            Section {
                if style.here { Toggle(isOn: $style.hubAsk) { Label("Ask \(style.marvin)", systemImage: "bubble.left.and.text.bubble.right") } }
                Toggle(isOn: $style.hubShield) { Label("Ad blocking", systemImage: "shield.lefthalf.filled") }
                Toggle(isOn: $style.hubText) { Label("Text size", systemImage: "textformat.size") }
            } footer: { Text("With \(style.marvin) off, the panel is only buttons.") }
            Section {
                ForEach(chosen) { a in
                    HStack(spacing: 14) {
                        Button { withAnimation(.spring(duration: 0.35)) { style.quick.removeAll { $0 == a } }; Sounds.shared.tap(); Haptics.shared.tick() } label: { Image(systemName: "minus.circle.fill").font(.system(size: 22)).symbolRenderingMode(.palette).foregroundStyle(.white, .red) }.buttonStyle(.plain).accessibilityLabel("Remove \(a.title)")
                        row(a)
                    }
                }
                .onMove { style.quick.move(fromOffsets: $0, toOffset: $1); Haptics.shared.tick() }
            } header: { Text("In the panel") } footer: { Text(chosen.count >= QuickAction.most ? "That's as many as fit. Remove one to add another." : "Drag to change the order.") }
            Section("Add more") {
                ForEach(rest) { a in
                    Button { withAnimation(.spring(duration: 0.35)) { style.quick.append(a) }; Sounds.shared.keep(); Haptics.shared.tick() } label: {
                        HStack(spacing: 14) { Image(systemName: "plus.circle.fill").font(.system(size: 22)).symbolRenderingMode(.palette).foregroundStyle(.white, .green); row(a) }.contentShape(.rect)
                    }.buttonStyle(.plain).disabled(chosen.count >= QuickAction.most).accessibilityLabel("Add \(a.title)")
                }
            }
            Section { Button("Put back the usual ones") { withAnimation(.spring) { style.quick = QuickAction.standard; style.hubAsk = true; style.hubShield = true; style.hubText = true }; Sounds.shared.sweep() } }
        }
        .environment(\.editMode, .constant(.active))
        .tint(style.accent)
        .navigationTitle("Panel").navigationBarTitleDisplayMode(.inline)
    }
    private func row(_ a: QuickAction) -> some View {
        HStack(spacing: 14) { Image(systemName: a.icon).font(.system(size: 17)).frame(width: 26); VStack(alignment: .leading, spacing: 1) { Text(a.title).label(17); Text(a.line).label(13).foregroundStyle(.secondary) }; Spacer(minLength: 0) }
    }
}

/// The panel in miniature, changing as you change it.
private struct PanelPreview: View {
    var actions: [QuickAction]
    private var style: Style { .shared }
    var body: some View {
        VStack(spacing: 8) {
            if style.hubAsk, style.here { HStack { Text("Ask \(style.marvin)").label(13).opacity(0.55); Spacer(); Circle().fill(style.accent).frame(width: 22, height: 22) }.padding(.leading, 14).padding(.trailing, 5).frame(height: 32).background(.primary.opacity(0.08), in: .capsule) }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 7), count: 4), spacing: 7) {
                ForEach(actions) { a in Image(systemName: a.icon).font(.system(size: 15)).frame(maxWidth: .infinity).frame(height: 38).background(.primary.opacity(0.08), in: .rect(cornerRadius: 12, style: .continuous)).transition(.scale(scale: 0.6).combined(with: .opacity)) }
            }
            if style.hubShield || style.hubText {
                HStack(spacing: 7) {
                    if style.hubShield { Image(systemName: "shield.lefthalf.filled").foregroundStyle(style.accent).frame(maxWidth: .infinity).frame(height: 32).background(.primary.opacity(0.08), in: .rect(cornerRadius: 11, style: .continuous)) }
                    if style.hubText { Image(systemName: "textformat.size").frame(maxWidth: .infinity).frame(height: 32).background(.primary.opacity(0.08), in: .rect(cornerRadius: 11, style: .continuous)) }
                }.font(.system(size: 14))
            }
        }
        .padding(13).background { ZStack { Color.clear.overlay { WorldPicture(world: style.own) }.clipped(); Rectangle().fill(.regularMaterial) } }
        .clipShape(.rect(cornerRadius: 24, style: .continuous))
        .frame(maxWidth: 300).frame(maxWidth: .infinity).accessibilityHidden(true)
    }
}

/// The share sheet, under a name that doesn't clash with the `share` button.
@MainActor private func handOver(_ items: [Any]) { share(items) }
