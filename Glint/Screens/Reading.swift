import SwiftUI

/// An article on its own, with nothing else in the light.
struct ReaderView: View {
    var article: Article
    @State private var look = Look.shared
    @State private var voice = Reciter.shared
    @State private var on = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let pane = look.pane, size = look.readerSize, a = article
        ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: size * 0.95) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(a.site).font(.plain(16, .semibold)).foregroundStyle(pane.spot)
                        Text(a.title).font(.title(size * 1.75)).lineSpacing(2).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                        Text([a.by, "\(a.minutes) minute read"].filter { !$0.isEmpty }.joined(separator: " · ")).font(.plain(14)).foregroundStyle(pane.quiet)
                        Rectangle().fill(pane.line).frame(height: 1).padding(.top, 8)
                    }
                    .arrive(0, on)
                    ForEach(Array(a.blocks.enumerated()), id: \.offset) { i, b in
                        block(b, first: i == a.blocks.firstIndex { $0.t == "p" }, size, pane)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background { if voice.at == i { RoundedRectangle(cornerRadius: 14, style: .continuous).fill(pane.spot.opacity(0.13)) } }
                            .padding(.horizontal, -10).padding(.vertical, -6)
                            .id(i)
                    }
                }
                .padding(.horizontal, 26).padding(.top, 38).padding(.bottom, 130).frame(maxWidth: 640).frame(maxWidth: .infinity)
                .textSelection(.enabled)
            }
            .onChange(of: voice.at) { _, i in if let i { withAnimation(.easeInOut(duration: 0.5)) { reader.scrollTo(i, anchor: UnitPoint(x: 0.5, y: 0.35)) } } }
        }
        .foregroundStyle(pane.words)
        .overlay(alignment: .bottom) { tools(pane) }
        .onAppear { on = true }
        .onDisappear { voice.stop() }
        .accessibilityIdentifier("reader")
    }

    @ViewBuilder private func block(_ b: Article.Block, first: Bool, _ size: Double, _ pane: Pane) -> some View {
        let face: Font = look.readerSerif ? .system(size: size, design: .serif) : .system(size: size)
        switch b.t {
        case "h": Text(b.s).font(.title(size * ((b.n ?? 2) < 3 ? 1.32 : 1.14))).padding(.top, size * 0.5).accessibilityAddTraits(.isHeader)
        case "li": HStack(alignment: .firstTextBaseline, spacing: 12) { Circle().fill(pane.spot).frame(width: 6, height: 6).offset(y: -size * 0.16); Text(b.s).font(face).lineSpacing(size * 0.36) }
        case "q": Text(b.s).font(.system(size: size * 1.12, weight: .medium)).lineSpacing(size * 0.32).padding(.leading, 20).overlay(alignment: .leading) { Capsule().fill(Spectrum.down).frame(width: 4) }
        case "pre": ScrollView(.horizontal, showsIndicators: false) { Text(b.s).font(.system(size: size * 0.78, design: .monospaced)).padding(14) }.background(pane.words.opacity(0.06), in: .rect(cornerRadius: 14))
        case "img": if let u = b.u.flatMap(URL.init(string:)) { AsyncImage(url: u, transaction: Transaction(animation: .easeOut(duration: 0.4))) { p in if let i = p.image { i.resizable().scaledToFit().clipShape(.rect(cornerRadius: 20, style: .continuous)) } }.accessibilityLabel(b.s) }
        case "cap": Text(b.s).font(.system(size: size * 0.80)).foregroundStyle(pane.quiet)
        default:
            if first, b.s.count > 140, let c = b.s.first, c.isLetter {
                // The first letter is set large.
                Text("\(Text(String(c)).font(.title(size * 2.5)).foregroundStyle(pane.spot))\(Text(b.s.dropFirst()).font(face))").lineSpacing(size * 0.36)
            } else { Text(b.s).font(face).lineSpacing(size * 0.36) }
        }
    }

    private func tools(_ pane: Pane) -> some View {
        GlassEffectContainer(spacing: 8) {
            HStack(spacing: 10) {
                HStack(spacing: 0) {
                    Knob(icon: "textformat.size.smaller", label: "Smaller text") { withAnimation(.snappy) { look.readerSize = max(14, look.readerSize - 1) }; Sounds.shared.tap() }
                    Knob(icon: "textformat.size.larger", label: "Larger text") { withAnimation(.snappy) { look.readerSize = min(32, look.readerSize + 1) }; Sounds.shared.tap() }
                    Button { withAnimation(.snappy) { look.readerSerif.toggle() }; Sounds.shared.tap() } label: { Text("Aa").font(.system(size: 18, weight: .medium, design: look.readerSerif ? .serif : .default)).frame(width: 50, height: 50).contentShape(.rect) }.buttonStyle(Squeeze()).accessibilityLabel("Change typeface")
                }
                .padding(.horizontal, 4).glassEffect(.regular.interactive(), in: .capsule)
                Knob(icon: voice.at == nil ? "headphones" : voice.going ? "pause.fill" : "play.fill", label: voice.at == nil ? "Listen" : voice.going ? "Pause" : "Carry on") { if voice.at == nil { voice.start(article) } else { voice.toggle() } }.glassEffect(.regular.interactive(), in: .circle)
                Knob(icon: "checkmark", label: "Done") { Sounds.shared.page(); dismiss() }.glassEffect(.regular.interactive(), in: .circle)
            }
            .foregroundStyle(.primary)
        }
        .padding(.bottom, 10).padding(.top, 46).frame(maxWidth: .infinity)
        .background { LinearGradient(stops: [.init(color: pane.ground.opacity(0), location: 0), .init(color: pane.ground.opacity(0.94), location: 0.42), .init(color: pane.ground, location: 1)], startPoint: .top, endPoint: .bottom).ignoresSafeArea().allowsHitTesting(false) }
    }
}

/// A question answered on one page.
struct OnePagerView: View {
    var question: String
    @State private var page: OnePager
    @State private var on = false
    @Environment(\.dismiss) private var dismiss
    init(question: String) { self.question = question; page = Demo.on ? Demo.onePager(question) : OnePager(question) }

    var body: some View {
        let pane = Look.shared.pane, lines = page.text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(spacing: 8) {
                    HStack { Text("Read for you").font(.plain(15, .bold)); Spacer(); Text(Date.now.formatted(date: .long, time: .omitted)).font(.plain(14)).foregroundStyle(pane.quiet) }
                    Capsule().fill(Spectrum.across).frame(height: 3)
                }
                Text(question).font(.plain(17, .medium)).foregroundStyle(pane.quiet)
                if page.phase == .failed {
                    Text("Nothing to read").font(.title(30))
                    Text("No readable pages came back for this. Check your connection, or search instead.").font(.plain(17)).foregroundStyle(pane.quiet)
                    Button("Search instead") { dismiss(); Browser.shared.go(Look.shared.engine.url(question, custom: Look.shared.customEngine)) }.buttonStyle(TintedGlass(pane: pane)).padding(.top, 8)
                } else if lines.isEmpty { working(pane) }
                else {
                    Text(clean(lines[0])).font(.title(29)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    if let u = page.image { AsyncImage(url: u, transaction: Transaction(animation: .easeOut(duration: 0.5))) { p in if let i = p.image { i.resizable().scaledToFill().frame(height: 190).frame(maxWidth: .infinity).clipShape(.rect(cornerRadius: 24, style: .continuous)) } }.accessibilityHidden(true) }
                    ForEach(Array(lines.dropFirst().enumerated()), id: \.offset) { i, l in piece(l, lead: i == 0, pane) }
                }
                if !page.sources.isEmpty, page.phase != .failed { sources(pane) }
                if page.phase == .done { Text(Writer.clever ? "Written on this phone from the sources above. It can get things wrong, so check anything that matters." : "Lines picked from the sources above, word for word.").font(.plain(13)).foregroundStyle(pane.quiet) }
            }
            .padding(.horizontal, 26).padding(.top, 34).padding(.bottom, 60).frame(maxWidth: 640).frame(maxWidth: .infinity)
            .textSelection(.enabled)
        }
        .foregroundStyle(pane.words)
        .animation(.spring(duration: 0.5), value: page.phase)
        .onAppear { on = true; if !Demo.on { page.start() } }
        .onDisappear { page.stop() }
        .environment(\.openURL, OpenURLAction { u in dismiss(); Browser.shared.insert(Tab(url: u), after: Browser.shared.current, show: true); return .handled })
        .accessibilityIdentifier("onepage")
    }

    private func working(_ pane: Pane) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(page.phase == .looking ? "Finding pages" : page.phase == .reading ? "Reading \(page.sources.count(where: { $0.read })) of \(page.sources.count)" : "Writing it up").font(.title(28)).contentTransition(.numericText())
            Shimmer(pane: pane).frame(height: 120)
        }
    }
    @ViewBuilder private func piece(_ l: String, lead: Bool, _ pane: Pane) -> some View {
        if l.hasPrefix("#") { Text(clean(l)).font(.title(21)).padding(.top, 8).accessibilityAddTraits(.isHeader) }
        else if l.hasPrefix("- ") || l.hasPrefix("* ") || l.hasPrefix("• ") { HStack(alignment: .firstTextBaseline, spacing: 11) { Circle().fill(pane.spot).frame(width: 6, height: 6).offset(y: -2); Text(cited(String(l.dropFirst(2)), pane)).font(.plain(17)).lineSpacing(4) } }
        else { Text(cited(l, pane)).font(lead ? .plain(20, .medium) : .plain(17)).lineSpacing(lead ? 4 : 5) }
    }
    private func clean(_ s: String) -> String { s.replacingOccurrences(of: #"^#+\s*"#, with: "", options: .regularExpression).replacingOccurrences(of: "**", with: "") }
    /// Turns [2] into a small raised number that opens the source.
    private func cited(_ raw: String, _ pane: Pane) -> AttributedString {
        let s = clean(raw); var out = AttributedString(), rest = Substring(s)
        while let m = rest.firstMatch(of: #/\s?\[(\d+)\]/#) {
            out += AttributedString(String(rest[..<m.range.lowerBound]))
            if let n = Int(m.output.1), let src = page.sources.first(where: { $0.id == n }) { var a = AttributedString(" \(n)"); a.font = .system(size: 12, weight: .bold); a.baselineOffset = 6; a.foregroundColor = pane.spot; a.link = src.url; out += a }
            rest = rest[m.range.upperBound...]
        }
        return out + AttributedString(String(rest))
    }
    private func sources(_ pane: Pane) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Sources").font(.plain(18, .bold)).padding(.top, 14)
            ForEach(page.sources) { s in
                Button { dismiss(); Browser.shared.insert(Tab(url: s.url), after: Browser.shared.current, show: true); Sounds.shared.page() } label: {
                    HStack(spacing: 12) {
                        if page.phase == .done || page.phase == .writing { Text("\(s.id)").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(pane.spot).frame(width: 16) }
                        SiteIcon(url: s.url, size: 26)
                        VStack(alignment: .leading, spacing: 1) { Text(s.title).font(.plain(15, .medium)).lineLimit(1); Text(Address.display(s.url)).font(.plain(12.5)).foregroundStyle(pane.quiet) }
                        Spacer(minLength: 0)
                        if page.phase == .reading { Image(systemName: s.read ? "checkmark" : "ellipsis").font(.system(size: 13, weight: .bold)).foregroundStyle(pane.quiet).contentTransition(.symbolEffect(.replace)) }
                    }
                    .padding(.vertical, 10).contentShape(.rect).overlay(alignment: .bottom) { Rectangle().fill(pane.line).frame(height: 0.8) }
                }.buttonStyle(Squeeze(amount: 0.98))
            }
        }
    }
}
