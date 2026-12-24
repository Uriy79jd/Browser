import SwiftUI

/// The short version of a page, shown while the page itself stays folded behind it.
struct SummaryCard: View {
    @Environment(Browser.self) private var browser
    @Environment(\.look) private var look

    var body: some View {
        VStack {
            Spacer()
            if let s = browser.summary {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(s.host).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        Spacer()
                        Button { browser.unfold() } label: { Image(systemName: "xmark").font(.body.weight(.semibold)).frame(width: 44, height: 44).contentShape(.rect) }
                            .buttonStyle(.plain).accessibilityLabel("Close summary").accessibilityIdentifier("close-summary")
                    }
                    .padding(.leading, 22).padding(.trailing, 10).padding(.top, 8)
                    ScrollView {
                        VStack(alignment: .leading, spacing: 14) {
                            switch s.stage {
                            case .reading: Waiting()
                            case .nothing: Text("There isn't enough writing on this page to summarize.")
                            case .writing where s.written.isEmpty: Waiting()
                            default:
                                Text(s.written.lead).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                                ForEach(Array(s.written.points.enumerated()), id: \.offset) { _, p in
                                    VStack(alignment: .leading, spacing: 2) {
                                        if !p.label.isEmpty { Text(p.label).font(.subheadline.weight(.bold)).foregroundStyle(look.accent) }
                                        Text(p.text).font(.body)
                                    }
                                    .fixedSize(horizontal: false, vertical: true)
                                }
                                if s.stage == .done {
                                    Text(s.composed ? "Written on your phone. Check anything important on the page." : "Key sentences from the page.").font(.footnote).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 22).padding(.bottom, 10)
                        .animation(.easeOut(duration: 0.2), value: s.written)
                    }
                    .frame(maxHeight: 340).fixedSize(horizontal: false, vertical: true)
                    if let a = s.article {
                        Button { browser.unfold(); browser.sheet = .article(a) } label: { Text("Read it all, \(a.minutes) min") }.buttonStyle(Solid(wide: true)).padding(14)
                    } else { Color.clear.frame(height: 14) }
                }
                .frame(maxWidth: 560)
                .ternGlass(RoundedRectangle(cornerRadius: 36, style: .continuous))
                .padding(.horizontal, 10).padding(.bottom, -10)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .background {
            if browser.summary != nil { Color.clear.contentShape(.rect).ignoresSafeArea().onTapGesture { browser.unfold() } }
        }
    }
}

/// Holds the summary's place at about its final height, so the card doesn't jump when the words land.
struct Waiting: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            ForEach(Array([0.95, 0.7, 0, 0.9, 1, 0.55, 0, 1, 0.92, 0.4].enumerated()), id: \.offset) { _, part in
                Capsule().fill(.primary.opacity(0.09)).frame(height: part == 0 ? 2 : 13).scaleEffect(x: part, anchor: .leading)
            }
        }
        .padding(.top, 6).padding(.bottom, 20)
        .accessibilityElement().accessibilityLabel("Writing a summary")
    }
}

struct BriefView: View {
    @Environment(Browser.self) private var browser
    @Environment(Prefs.self) private var prefs
    @Environment(\.look) private var look
    let brief: Brief
    let top: CGFloat

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                ZStack(alignment: .bottomLeading) {
                    Color.clear.frame(height: 250)
                        .overlay(alignment: .top) { Plumage(bird: prefs.bird, night: look.night).frame(height: 680) }.clipped()
                        .overlay { LinearGradient(colors: [.clear, look.paper], startPoint: .init(x: 0.5, y: 0.55), endPoint: .bottom) }
                }
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 22) {
                    Text(brief.question.prefix(1).uppercased() + brief.question.dropFirst()).font(.wide(.largeTitle)).foregroundStyle(look.ink).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                    if !brief.sources.isEmpty { SourceStrip(brief: brief) }
                    switch brief.stage {
                    case .finding: progress("Finding pages")
                    case .reading: progress("Reading \(brief.sources.count) pages")
                    case .failed(let why):
                        Text(why).foregroundStyle(look.faint)
                        HStack { Button("Try again") { brief.start() }.buttonStyle(Solid()); search }
                    case .writing where brief.written.isEmpty: progress("Writing it up")
                    default: answer
                    }
                }
                .padding(.horizontal, 22).padding(.top, -8)
            }
            .frame(maxWidth: 680).frame(maxWidth: .infinity)
            .padding(.bottom, 130)
        }
        .scrollIndicators(.hidden)
        .animation(.glide, value: brief.stage)
        .environment(\.openURL, OpenURLAction { browser.open($0, from: browser.current); return .handled })
    }

    @ViewBuilder private var answer: some View {
        Text(brief.written.lead).font(.title3.weight(.medium)).lineSpacing(3).foregroundStyle(look.ink).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        let photos = brief.sources.compactMap { s in s.image.map { (s, $0) } }.prefix(4)
        if photos.count > 1 {
            ScrollView(.horizontal) {
                HStack(spacing: 10) {
                    ForEach(photos, id: \.0.id) { source, image in
                        Button { browser.open(source.url, from: browser.current) } label: {
                            WebPhoto(url: image, side: 260).frame(width: 220, height: 146).clipShape(.rect(cornerRadius: 20, style: .continuous))
                        }
                        .buttonStyle(.plain).accessibilityLabel("Photo from \(source.host)")
                    }
                }
                .padding(.horizontal, 22)
            }
            .scrollIndicators(.hidden).padding(.horizontal, -22)
        }
        ForEach(Array(brief.written.points.enumerated()), id: \.offset) { _, point in
            VStack(alignment: .leading, spacing: 6) {
                Text(point.label).font(.wide(.headline)).foregroundStyle(look.ink).fixedSize(horizontal: false, vertical: true)
                Text(point.text).font(.body).lineSpacing(3).foregroundStyle(look.ink).fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
                if let n = point.source, brief.sources.indices.contains(n) {
                    let s = brief.sources[n]
                    Button { browser.open(s.url, from: browser.current) } label: {
                        HStack(spacing: 6) { SiteIcon(host: s.host, side: 18); Text(s.host).font(.subheadline.weight(.semibold)) }.foregroundStyle(look.accent).frame(minHeight: 36).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        if brief.stage == .done {
            VStack(alignment: .leading, spacing: 14) {
                Text(brief.composed ? "Written on your phone from the pages above. It can get things wrong, so check what matters." : "These are passages from the pages above, in their own words.")
                    .font(.footnote).foregroundStyle(look.faint)
                search
            }
        }
    }

    private var search: some View { Button("Search \(prefs.engine.name)") { browser.submit(brief.question) }.buttonStyle(Quiet()) }
    private func progress(_ words: String) -> some View {
        HStack(spacing: 10) { ProgressView(); Text(words).foregroundStyle(look.faint) }.frame(minHeight: 44).accessibilityElement(children: .combine)
    }
}

/// The pages behind a brief. Each lights up once it has been read.
struct SourceStrip: View {
    @Environment(Browser.self) private var browser
    @Environment(\.look) private var look
    let brief: Brief
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(brief.sources) { s in
                    Button { browser.open(s.url, from: browser.current) } label: {
                        HStack(spacing: 7) { SiteIcon(host: s.host, side: 20); Text(s.host).font(.subheadline.weight(.medium)).lineLimit(1) }
                            .foregroundStyle(look.ink).padding(.leading, 9).padding(.trailing, 14).frame(height: 40)
                            .background(look.ink.opacity(0.07), in: .capsule)
                            .opacity(s.read || brief.stage == .done ? 1 : 0.45)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 22)
        }
        .scrollIndicators(.hidden).padding(.horizontal, -22)
        .animation(.easeOut(duration: 0.2), value: brief.sources)
    }
}

/// A page with everything but the writing taken away.
struct ReaderView: View {
    @Environment(Browser.self) private var browser
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @AppStorage("readerSerif") private var serif = true
    @AppStorage("readerSize") private var size = 19.0
    let article: Article

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(article.title).font(.wide(.title)).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
                        Text([article.byline, article.site, "\(article.minutes) min"].compactMap { $0 }.joined(separator: "  ·  ")).font(.subheadline).foregroundStyle(look.faint)
                    }
                    .padding(.bottom, 8)
                    ForEach(Array(article.blocks.enumerated()), id: \.offset) { _, block in show(block) }
                }
                .foregroundStyle(look.ink).frame(maxWidth: 660).padding(.horizontal, 24).padding(.top, 8).padding(.bottom, 60).frame(maxWidth: .infinity)
            }
            .background(look.paper)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Close", systemImage: "xmark") { dismiss() }.accessibilityIdentifier("close-reader") }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu("Text", systemImage: "textformat.size") {
                        ControlGroup {
                            Button("Smaller", systemImage: "textformat.size.smaller") { size = max(15, size - 2) }
                            Button("Larger", systemImage: "textformat.size.larger") { size = min(31, size + 2) }
                        }
                        Toggle("Serif", isOn: $serif)
                    }
                }
            }
        }
        .environment(\.openURL, OpenURLAction { url in dismiss(); browser.open(url, from: browser.current); return .handled })
    }

    private var letter: Font { .system(size: size, design: serif ? .serif : .default) }

    @ViewBuilder private func show(_ b: Article.Block) -> some View {
        let words = Text(b.runs.styled(accent: look.accent))
        switch b.kind {
        case .text: words.font(letter).lineSpacing(size * 0.36).textSelection(.enabled)
        case .heading: words.font(.system(size: size * (b.level == 1 ? 1.28 : 1.12), weight: .bold).width(.expanded)).padding(.top, 14).accessibilityAddTraits(.isHeader)
        case .quote: words.font(letter.italic()).lineSpacing(size * 0.36).padding(.leading, 18).overlay(alignment: .leading) { Capsule().fill(look.accent).frame(width: 3) }
        case .item:
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(b.level.map { "\($0)." } ?? "•").font(letter).foregroundStyle(look.accent).monospacedDigit()
                words.font(letter).lineSpacing(size * 0.3)
            }
        case .code:
            ScrollView(.horizontal) { words.font(.system(size: size * 0.78, design: .monospaced)).padding(16) }
                .background(look.ink.opacity(0.06), in: .rect(cornerRadius: 14, style: .continuous))
        case .caption: words.font(.footnote).foregroundStyle(look.faint)
        case .image:
            if let src = b.src {
                WebPhoto(url: src, side: 660).aspectRatio(min(2.4, max(0.6, b.ratio ?? 1.6)), contentMode: .fit).clipShape(.rect(cornerRadius: 18, style: .continuous))
                    .accessibilityLabel(b.plain.isEmpty ? "Picture" : b.plain)
            }
        }
    }
}
