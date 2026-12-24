import SwiftUI

/// Where you write where to go. Answers rise on a pane of glass above the keyboard.
struct SearchView: View {
    var pane: Pane
    enum Row: Identifiable, Equatable {
        case sum(String), go(URL), ask(String), tab(UUID, String, URL?), past(Mark), words(String), paste
        var id: String {
            switch self { case .sum(let s): "sum" + s; case .go(let u): "go" + u.absoluteString; case .ask: "ask"; case .tab(let i, _, _): i.uuidString; case .past(let m): m.url.absoluteString; case .words(let s): "w" + s; case .paste: "paste" }
        }
    }
    @State private var browser = Browser.shared
    @State private var text = ""
    @State private var rows: [Row] = []
    @State private var height: CGFloat = 0
    @FocusState private var focus: Bool

    private var untouched: Bool { text == browser.prefill }

    var body: some View {
        VStack(spacing: 14) {
            Spacer(minLength: 0).layoutPriority(-1)
            if !rows.isEmpty {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(rows.enumerated()), id: \.element.id) { i, r in
                            row(r)
                            if i < rows.count - 1 { Rectangle().fill(pane.line).frame(height: 0.7).padding(.leading, 58) }
                        }
                    }
                    .padding(.vertical, 8)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
                }
                .scrollBounceBehavior(.basedOnSize).scrollIndicators(.hidden)
                .frame(maxHeight: height > 0 ? height : 300)
                .glassEffect(.regular.tint(pane.ground.opacity(pane.dark ? 0.45 : 0.55)), in: .rect(cornerRadius: 30, style: .continuous))
                .clipShape(.rect(cornerRadius: 30, style: .continuous))
                .padding(.horizontal, 14)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            field
        }
        .frame(maxWidth: 600)
        .padding(.bottom, 10)
        .animation(.spring(duration: 0.36, bounce: 0.16), value: rows)
        .onAppear { text = browser.prefill; focus = true; rows = fresh(); if Demo.on, let w = UserDefaults.standard.string(forKey: "words") { text = w } }
        .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { n in
            guard let f = n.object as? UITextField, !browser.prefill.isEmpty else { return }
            DispatchQueue.main.async { f.selectAll(nil) }
        }
        .onChange(of: text) { old, new in if focus, new != browser.prefill, !old.isEmpty || new.count == 1 { Sounds.shared.key() }; rows = fresh() }
        .task(id: text) { await suggest() }
        .foregroundStyle(pane.words)
    }

    private var field: some View {
        HStack(spacing: 10) {
            Image(systemName: Address.parse(text) != nil && !text.isEmpty ? "globe" : "magnifyingglass").font(.system(size: 17, weight: .medium)).foregroundStyle(.secondary).contentTransition(.symbolEffect(.replace)).frame(width: 22)
            TextField("", text: $text, prompt: Text(browser.isPrivate ? "Search privately" : "Search or type a website"))
                .font(.plain(17, .medium)).foregroundStyle(.primary)
                .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.webSearch).submitLabel(.go)
                .focused($focus).onSubmit { submit() }
                .accessibilityIdentifier("search")
            if !text.isEmpty { Button { text = ""; Sounds.shared.tap() } label: { Image(systemName: "xmark.circle.fill").font(.system(size: 18)).foregroundStyle(.tertiary).frame(width: 34, height: 44).contentShape(.rect) }.accessibilityLabel("Clear") }
        }
        .padding(.leading, 17).padding(.trailing, text.isEmpty ? 17 : 7).frame(height: 54)
        .glassEffect(.regular.interactive(), in: .capsule)
        .padding(.horizontal, 14)
    }

    private func submit() {
        let s = text.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return }
        focus = false
        browser.go(s)
    }
    private func leave(_ then: () -> Void) { focus = false; then(); withAnimation(.spring(duration: 0.35)) { browser.searching = false } }

    @ViewBuilder private func row(_ r: Row) -> some View {
        switch r {
        case .sum(let s):
            line("equal", s, "Tap to copy", big: true) { UIPasteboard.general.string = s; browser.toast = Toast(text: "Copied", icon: "equal"); Sounds.shared.stamp() }
        case .go(let u):
            line("arrow.up.forward", Address.full(u), "Open") { focus = false; browser.go(u) }
        case .ask(let q):
            Button { leave { browser.panel = .page(q) } } label: {
                HStack(spacing: 14) {
                    Image(systemName: "text.magnifyingglass").font(.system(size: 15, weight: .bold)).foregroundStyle(.white).shadow(color: .black.opacity(0.35), radius: 2).frame(width: 34, height: 34).background(AngularGradient(colors: Spectrum.colors + [Spectrum.colors[0]], center: .center), in: .circle)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Read the web for me").font(.plain(16.5, .semibold))
                        Text("Reads several sites, gives you one page").font(.plain(13)).foregroundStyle(pane.quiet)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12).frame(height: 60).contentShape(.rect)
            }.buttonStyle(Squeeze(amount: 0.98)).accessibilityIdentifier("onepager")
        case .tab(let id, let name, let u):
            site(u, name, "Open tab") { leave { Sounds.shared.page(); browser.show(id) } }
        case .past(let m):
            site(m.url, m.title.isEmpty ? Address.siteName(m.url) : m.title, Address.full(m.url)) { focus = false; browser.go(m.url) }
        case .words(let s):
            HStack(spacing: 0) {
                line("magnifyingglass", s, nil) { focus = false; browser.go(Look.shared.engine.url(s, custom: Look.shared.customEngine)) }
                Button { text = s + " "; Sounds.shared.tap() } label: { Image(systemName: "arrow.up.left").font(.system(size: 14, weight: .medium)).foregroundStyle(pane.quiet).frame(width: 46, height: 46).contentShape(.rect) }.accessibilityLabel("Edit \(s)")
            }
        case .paste:
            line("doc.on.clipboard", "Paste and go", nil) { if let s = UIPasteboard.general.string, !s.isEmpty { focus = false; browser.go(s) } }
        }
    }
    private func line(_ icon: String, _ title: String, _ note: String?, big: Bool = false, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack(spacing: 14) {
                Image(systemName: icon).font(.system(size: 16, weight: .medium)).foregroundStyle(pane.quiet).frame(width: 34)
                Text(typed(title)).font(big ? .plain(24, .bold) : .plain(16.5)).lineLimit(1)
                Spacer(minLength: 0)
                if let note { Text(note).font(.plain(13)).foregroundStyle(pane.quiet) }
            }
            .padding(.leading, 12).padding(.trailing, 16).frame(height: big ? 58 : 47).contentShape(.rect)
        }.buttonStyle(Squeeze(amount: 0.98))
    }
    private func site(_ u: URL?, _ title: String, _ note: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack(spacing: 14) {
                SiteIcon(url: u, size: 28).frame(width: 34)
                VStack(alignment: .leading, spacing: 1) { Text(typed(title)).font(.plain(16.5)).lineLimit(1); Text(note).font(.plain(12.5)).foregroundStyle(pane.quiet).lineLimit(1) }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).frame(height: 54).contentShape(.rect)
        }.buttonStyle(Squeeze(amount: 0.98))
    }
    /// What you typed is bright; what's offered is lighter.
    private func typed(_ s: String) -> AttributedString {
        var a = AttributedString(s)
        guard !untouched, let r = a.range(of: text.trimmingCharacters(in: .whitespaces), options: .caseInsensitive) else { return a }
        a.foregroundColor = pane.quiet
        a[r].foregroundColor = pane.words
        return a
    }

    // MARK: Finding things to offer

    /// What's known at once, without asking anyone.
    private func fresh() -> [Row] {
        let s = text.trimmingCharacters(in: .whitespaces), library = Library.shared
        if s.isEmpty || untouched {
            var out: [Row] = UIPasteboard.general.hasStrings || UIPasteboard.general.hasURLs ? [.paste] : []
            guard !browser.isPrivate else { return out }
            var seen: Set<String> = [browser.current?.host ?? ""]
            for v in library.visits.prefix(300) where out.count < 5 { if Address.query(v.url) == nil, seen.insert(Address.display(v.url)).inserted { out.append(.past(Mark(url: v.url, title: v.title))) } }
            return out
        }
        var out: [Row] = []
        if let a = Sums.answer(s) { out.append(.sum(a)) }
        if let u = Address.parse(s) { out.append(.go(u)) }
        let low = s.lowercased()
        for t in browser.tabs(private: browser.isPrivate) where t.id != browser.currentID && !t.isHome && s.count > 1 { if t.title.lowercased().contains(low) || t.host.contains(low) { out.append(.tab(t.id, t.name, t.url)); break } }
        if !browser.isPrivate { out += library.matches(s, limit: 3).map(Row.past) }
        if Address.parse(s) == nil, s.count > 2 { out.append(.ask(s)) }
        // Keep the last suggestions while new ones are on their way, so the glass doesn't jump.
        let old = rows.compactMap { r -> Row? in if case .words(let w) = r, w.lowercased().hasPrefix(low) { return r }; return nil }
        return out + (old.isEmpty && Address.parse(s) == nil ? [.words(s)] : old)
    }
    private func suggest() async {
        let s = text.trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty, !untouched, Address.parse(s) == nil, Look.shared.suggestions, !browser.isPrivate, !Demo.on else { return }
        try? await Task.sleep(for: .seconds(0.12))
        guard !Task.isCancelled else { return }
        let more = await Suggest.more(s, Look.shared.engine)
        guard !Task.isCancelled, !more.isEmpty else { return }
        rows = rows.filter { if case .words = $0 { return false }; return true } + ([s] + more.filter { $0.lowercased() != s.lowercased() }).prefix(5).map(Row.words)
    }
}
