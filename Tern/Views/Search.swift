import SwiftUI
import UIKit

/// The search panel. The best match sits right above the field, closest to the thumb.
struct SearchPanel: View {
    @Environment(Browser.self) private var browser
    @Environment(Prefs.self) private var prefs
    @Environment(\.look) private var look
    @State private var favorites: [Page] = []
    @State private var hasLink = false

    var body: some View {
        @Bindable var browser = browser
        let typed = browser.draft.trimmingCharacters(in: .whitespacesAndNewlines)
        VStack(spacing: 0) {
            if typed.isEmpty || browser.editing && browser.suggest.list.isEmpty { start } else {
                ForEach(browser.suggest.list.reversed()) { s in
                    Button { browser.choose(s) } label: { SuggestionRow(suggestion: s, best: s.id == browser.suggest.list.first?.id) }
                        .buttonStyle(.plain)
                }
            }
            HStack(spacing: 10) {
                Image(systemName: browser.isPrivate ? "eye.slash" : "magnifyingglass").font(.body.weight(.semibold)).foregroundStyle(.secondary).frame(width: 24)
                SearchField(text: $browser.draft, completion: browser.suggest.completion, selecting: browser.editing, isPrivate: browser.isPrivate, prompt: "Search \(prefs.engine.name) or enter address") { browser.submit($0) }
                    .frame(height: 50)
                if !typed.isEmpty, Address.parse(typed) == nil {
                    Button { browser.brief(typed) } label: {
                        Text("Brief me").font(.subheadline.weight(.bold)).foregroundStyle(look.onAccent)
                            .padding(.horizontal, 14).frame(height: 36).background(look.accent, in: .capsule)
                    }
                    .buttonStyle(.plain).fixedSize().transition(.scale(scale: 0.8).combined(with: .opacity))
                    .accessibilityHint("Reads several pages and answers in one").accessibilityIdentifier("brief")
                }
            }
            .padding(.leading, 14).padding(.trailing, 10)
        }
        .padding(.vertical, 4)
        .animation(.glide, value: browser.suggest.list)
        .animation(.glide, value: typed.isEmpty)
        .task {
            favorites = await browser.library.pages(on: .favorites, limit: 12)
            // Asking the clipboard can be slow, so it waits until the keyboard is up.
            try? await Task.sleep(for: .milliseconds(450))
            hasLink = await Task.detached { UIPasteboard.general.hasURLs }.value
        }
        .onChange(of: browser.draft) { browser.suggest.look(for: browser.draft, browser: browser) }
    }

    @ViewBuilder private var start: some View {
        if !favorites.isEmpty {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(favorites) { page in
                        Button { browser.go(to: page.url) } label: {
                            VStack(spacing: 6) {
                                SiteIcon(host: page.host, side: 48)
                                Text(page.name).font(.caption2.weight(.medium)).lineLimit(1).foregroundStyle(.secondary)
                            }
                            .frame(width: 68).contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .contextMenu { Button("Remove from Favorites", systemImage: "star.slash", role: .destructive) { browser.library.remove(page.url, from: .favorites); favorites.removeAll { $0 == page } } }
                    }
                }
                .padding(.horizontal, 12)
            }
            .scrollIndicators(.hidden).padding(.top, 12).padding(.bottom, 4)
        }
        if hasLink {
            Button { if let u = UIPasteboard.general.url { browser.go(to: u) } } label: {
                HStack(spacing: 10) {
                    Image(systemName: "doc.on.clipboard").frame(width: 24)
                    Text("Open copied link")
                    Spacer()
                }
                .font(.body).foregroundStyle(.secondary).padding(.horizontal, 14).frame(height: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
    }
}

struct SuggestionRow: View {
    @Environment(\.look) private var look
    let suggestion: Suggestion
    let best: Bool

    var body: some View {
        HStack(spacing: 10) {
            Group {
                switch suggestion.kind {
                case .words: Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                case .sum: Image(systemName: "equal").foregroundStyle(look.accent)
                case .tab: Image(systemName: "square.on.square").foregroundStyle(look.accent)
                case .page, .site: SiteIcon(host: Address.shortHost(suggestion.url), side: 24)
                }
            }
            .font(.body.weight(.semibold)).frame(width: 24)
            Text(suggestion.title).font(suggestion.kind == .sum ? .wide(.title3) : .body).lineLimit(1).layoutPriority(1)
            if !suggestion.detail.isEmpty { Text(suggestion.detail).font(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14).frame(height: 46)
        .background { if best, suggestion.kind != .words { Capsule().fill(look.accent.opacity(0.13)).padding(.horizontal, 6).padding(.vertical, 2) } }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

/// A plain text field with two extras: the keyboard is up the moment it appears,
/// and it finishes the name of a site you visit often.
struct SearchField: UIViewRepresentable {
    @Binding var text: String
    var completion: (typed: String, whole: String)?
    let selecting: Bool
    let isPrivate: Bool
    let prompt: String
    let go: (String) -> Void

    final class Field: UITextField {
        override func didMoveToWindow() { super.didMoveToWindow(); if window != nil { becomeFirstResponder() } }
    }

    func makeCoordinator() -> Keeper { Keeper(self) }

    func makeUIView(context: Context) -> Field {
        let f = Field()
        f.delegate = context.coordinator
        f.addTarget(context.coordinator, action: #selector(Keeper.changed), for: .editingChanged)
        f.font = .preferredFont(forTextStyle: .body); f.adjustsFontForContentSizeCategory = true
        f.keyboardType = .webSearch; f.returnKeyType = .go; f.enablesReturnKeyAutomatically = true
        f.autocapitalizationType = .none; f.autocorrectionType = .no; f.spellCheckingType = .no
        f.clearButtonMode = .whileEditing
        f.accessibilityIdentifier = "search"
        f.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        f.setContentHuggingPriority(.defaultLow, for: .horizontal)
        f.text = text; context.coordinator.typed = text
        return f
    }

    func updateUIView(_ f: Field, context: Context) {
        let keeper = context.coordinator
        keeper.view = self
        f.attributedPlaceholder = NSAttributedString(string: prompt, attributes: [.foregroundColor: UIColor.secondaryLabel])
        if #available(iOS 17, *) { f.inlinePredictionType = .no }
        if keeper.typed != text { f.text = text; keeper.typed = text; keeper.growing = false }
        else if keeper.growing, let c = completion, c.typed == text, c.whole.count > text.count, c.whole.hasPrefix(text.lowercased()), f.markedTextRange == nil {
            keeper.growing = false
            f.text = text + c.whole.dropFirst(text.count)
            if let from = f.position(from: f.beginningOfDocument, offset: (text as NSString).length) { f.selectedTextRange = f.textRange(from: from, to: f.endOfDocument) }
        }
    }

    @MainActor final class Keeper: NSObject, UITextFieldDelegate {
        var view: SearchField
        /// What the person typed, without any finishing letters Tern added.
        var typed = ""
        var growing = false
        init(_ view: SearchField) { self.view = view }

        @objc func changed(_ f: UITextField) {
            let now = f.text ?? ""
            growing = now.count > typed.count
            typed = now
            view.text = now
        }
        func textFieldDidBeginEditing(_ f: UITextField) { if view.selecting { DispatchQueue.main.async { f.selectAll(nil) } } }
        func textFieldShouldReturn(_ f: UITextField) -> Bool { view.go(f.text ?? ""); return false }
    }
}
