import SwiftUI

/// One question and its answer. A tab keeps its conversation until it closes.
struct Turn: Identifiable, Equatable {
    let id = UUID()
    var ask: String
    var reply = ""
    var doing = ""                      // what he is up to while you wait
    var source: Int?                    // the part of the page it came from
    var worlds: [String] = []           // themes he picked out
    var wants: [String] = []            // what you were after, so "darker" makes sense next
    var change: Change?                 // something he changed in the app
    var links: [Mind.Found] = []        // pages he found, on the web or in your history
    var looked = false
    var snap: Snap?                     // a photo of who or what it is about
    var page: URL?                      // the page you were on when you asked
    var done = false
}

struct TurnView: View {
    var turn: Turn
    var show: (Int) -> Void
    var open: (URL) -> Void
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(turn.ask).label(15, .semibold).foregroundStyle(.secondary).lineLimit(3)
            if turn.reply.isEmpty {
                HStack(spacing: 10) { Pondering(); if !turn.doing.isEmpty { Text(turn.doing).label(15).foregroundStyle(.secondary).id(turn.doing).transition(.opacity) } }
            } else {
                if let s = turn.snap { SnapView(snap: s) { open(s.page) }.transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topLeading))) }
                Prose(text: turn.reply)
            }
            if turn.done, !turn.worlds.isEmpty { ThemeChoices(ids: turn.worlds) }
            if turn.done, let c = turn.change { ChangeRow(change: c) }
            if turn.done, !turn.links.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(turn.links.enumerated()), id: \.element.url) { i, f in
                        Button { Sounds.shared.tap(); open(f.url) } label: {
                            HStack(spacing: 11) {
                                SiteIcon(url: f.url, size: 26)
                                VStack(alignment: .leading, spacing: 0) { Text(f.title.isEmpty ? Address.short(f.url) : f.title).label(15, .medium).lineLimit(1); Text(Address.display(f.url)).label(12).foregroundStyle(.secondary).lineLimit(1) }
                                Spacer(minLength: 0); Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .semibold)).opacity(0.45)
                            }.padding(.horizontal, 12).frame(height: 50).contentShape(.rect).overlay(alignment: .bottom) { if i < turn.links.count - 1 { Divider().padding(.leading, 49) } }
                        }.buttonStyle(Press())
                    }
                }.background(Style.shared.ink.opacity(0.07), in: .rect(cornerRadius: 18, style: .continuous)).transition(.opacity.combined(with: .offset(y: 8)))
                if turn.looked { Text("Looked up on the web just now.").label(12).foregroundStyle(.secondary) }
            }
            if turn.done, !turn.reply.isEmpty, turn.worlds.isEmpty, turn.change == nil, turn.links.isEmpty || turn.looked {
                HStack(spacing: 8) {
                    if let i = turn.source { Button { show(i) } label: { Label("Show on page", systemImage: "text.magnifyingglass") } }
                    Button { UIPasteboard.general.string = turn.reply; Sounds.shared.keep(); Browser.shared.toast = Toast("Copied", icon: "doc.on.doc") } label: { Label("Copy", systemImage: "doc.on.doc") }
                }
                .label(14, .medium).buttonStyle(.bordered).buttonBorderShape(.capsule).transition(.opacity)
                Text("\(Style.shared.marvin) can make mistakes. He's not perfect.").label(12).foregroundStyle(.secondary).transition(.opacity).accessibilityIdentifier("mistakes")
            }
        }
    }
}

/// A photo of who or what you asked about. It opens the page it came from.
struct SnapView: View {
    var snap: Snap
    var open: () -> Void
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        Button { Sounds.shared.tap(); open() } label: {
            Color.clear.frame(maxWidth: .infinity).frame(height: snap.tall ? 230 : 180)
                .background { ZStack { Color.primary.opacity(0.07); AsyncImage(url: snap.image, transaction: Transaction(animation: .easeOut(duration: 0.35))) { p in if let i = p.image { i.resizable().scaledToFill().frame(maxHeight: .infinity, alignment: .top).transition(.opacity) } } } }
                .clipShape(shape)
                .overlay(alignment: .bottomLeading) {
                    VStack(alignment: .leading, spacing: 1) { Text(snap.name).label(18, .semibold).lineLimit(1); if !snap.line.isEmpty { Text(snap.line.prefix(1).uppercased() + snap.line.dropFirst()).label(13).opacity(0.88).lineLimit(2) }; Text("Photo from Wikipedia").label(11).opacity(0.7) }
                        .foregroundStyle(.white).multilineTextAlignment(.leading).padding(.horizontal, 14).padding(.bottom, 12).padding(.top, 34).frame(maxWidth: .infinity, alignment: .leading)
                        .background(LinearGradient(colors: [.clear, .black.opacity(0.72)], startPoint: .top, endPoint: .bottom)).clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 22, bottomTrailingRadius: 22, style: .continuous))
                }
                .overlay { shape.strokeBorder(Color.primary.opacity(0.08)) }.contentShape(shape)
        }.buttonStyle(Press()).accessibilityElement(children: .ignore).accessibilityLabel("Photo of \(snap.name). \(snap.line)").accessibilityAddTraits([.isImage, .isButton]).accessibilityIdentifier("snap")
    }
}

/// Three lights passing a thought between them.
struct Pondering: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            HStack(spacing: 7) { ForEach(0..<3) { i in let k = 0.5 + 0.5 * sin(t * 4 - Double(i) * 0.9); Circle().fill(Style.shared.accent).frame(width: 9, height: 9).scaleEffect(0.6 + 0.5 * k).opacity(0.35 + 0.65 * k).offset(y: -4 * k) } }
        }
        .frame(height: 24).accessibilityLabel("\(Style.shared.marvin) is thinking")
    }
}

/// Simple formatted text: headings, bullets, bold, and tappable source numbers.
struct Prose: View {
    var text: String
    var size: CGFloat = 17
    var cite: ((Int) -> Void)? = nil
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            ForEach(Array(Self.lines(text).enumerated()), id: \.offset) { _, line in
                let l = line.trimmingCharacters(in: .whitespaces)
                if line.hasPrefix("```") {
                    ScrollView(.horizontal) { Text(String(line.dropFirst(3))).font(.system(size: size * 0.82, design: .monospaced)).padding(13) }.scrollIndicators(.hidden).background(Color.primary.opacity(0.07), in: .rect(cornerRadius: 15, style: .continuous))
                } else if l.count > 2, l.allSatisfy({ $0 == "-" || $0 == "*" || $0 == "_" }) { Divider().padding(.vertical, 3) }
                else if l.hasPrefix("#") { Text(inline(l.trimmingCharacters(in: CharacterSet(charactersIn: "# ")))).display(size * 1.25, .semibold).padding(.top, 8).accessibilityAddTraits(.isHeader) }
                else if l.hasPrefix("- ") || l.hasPrefix("* ") || l.hasPrefix("• ") {
                    HStack(alignment: .firstTextBaseline, spacing: 11) { Circle().fill(Style.shared.accent).frame(width: 6, height: 6).offset(y: -3); Text(inline(String(l.dropFirst(2)))).label(size).lineSpacing(3) }
                } else if !l.isEmpty { Text(inline(l)).label(size).lineSpacing(4) }
            }
        }
        .fixedSize(horizontal: false, vertical: true).textSelection(.enabled)
        .environment(\.openURL, OpenURLAction { u in if u.scheme == "wispsource", let n = Int(u.host() ?? "") { cite?(n); return .handled }; Browser.shared.briefing = nil; Browser.shared.go(u); return .handled })
    }
    /// One line at a time, with a whole block of code kept together as a single one.
    static func lines(_ s: String) -> [String] {
        var out: [String] = [], code: [String]?
        for l in s.components(separatedBy: "\n") {
            if l.trimmingCharacters(in: .whitespaces).hasPrefix("```") { if let c = code { out.append("```" + c.joined(separator: "\n")); code = nil } else { code = [] } }
            else if code != nil { code!.append(l) } else if !l.isEmpty { out.append(l) }
        }
        if let c = code, !c.isEmpty { out.append("```" + c.joined(separator: "\n")) }
        return out
    }
    private func inline(_ s: String) -> AttributedString {
        let linked = cite == nil ? s : s.replacing(/\[(\d)\]/) { m in "[\u{2009}\(m.1)\u{2009}](wispsource://\(m.1))" }
        return (try? AttributedString(markdown: linked, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
    }
}

/// Browse for Me: Marvin reads several sites and writes one page.
struct BriefView: View {
    var brief: Brief
    var safe: UIEdgeInsets
    private var style: Style { .shared }
    private var browser: Browser { .shared }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(brief.question).display(33, .semibold).fixedSize(horizontal: false, vertical: true).padding(.trailing, 92).accessibilityAddTraits(.isHeader)
                if brief.stage != .done, brief.stage != .failed {
                    HStack(spacing: 12) { Pondering(); Text(status).label(17, .medium).contentTransition(.opacity).id(status).transition(.opacity) }
                }
                if !brief.sources.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 10) {
                            ForEach(Array(brief.sources.enumerated()), id: \.element.url) { i, f in
                                Button { open(f.url) } label: {
                                    VStack(alignment: .leading, spacing: 8) {
                                        HStack(spacing: 8) { SiteIcon(url: f.url, size: 24); Text(Address.display(f.url)).label(13, .medium).lineLimit(1); Spacer(minLength: 0); Text("\(i + 1)").label(12, .semibold).foregroundStyle(.secondary) }
                                        Text(f.title).label(14).lineLimit(2, reservesSpace: true).multilineTextAlignment(.leading)
                                    }
                                    .padding(13).frame(width: 190, alignment: .leading).glass(.rect(cornerRadius: 20, style: .continuous))
                                    .opacity(brief.stage == .reading && !brief.read.contains(f.url) ? 0.55 : 1).scaleEffect(brief.stage == .reading && !brief.read.contains(f.url) ? 0.95 : 1)
                                }.buttonStyle(Press())
                            }
                        }.padding(.horizontal, 22)
                    }.scrollIndicators(.hidden).padding(.horizontal, -22)
                }
                if !brief.text.isEmpty {
                    Prose(text: brief.text, size: 18) { n in if brief.sources.indices.contains(n - 1) { open(brief.sources[n - 1].url) } }
                        .padding(20).frame(maxWidth: .infinity, alignment: .leading).glassEffect(.regular, in: .rect(cornerRadius: 28, style: .continuous))
                        .transition(.opacity.combined(with: .offset(y: 20)))
                }
                if brief.stage == .failed {
                    Text("I couldn't find a good answer just now. A normal search may do better.").label(18).fixedSize(horizontal: false, vertical: true)
                }
                if brief.stage == .done { Text(Mind.clever ? "\(style.marvin) wrote this on your phone from the pages above. He can get things wrong, so check anything important." : Mind.why).label(13).foregroundStyle(style.soft).fixedSize(horizontal: false, vertical: true) }
            }
            .padding(.horizontal, 22).padding(.top, 18).padding(.bottom, 110)
        }
        .scrollIndicators(.hidden)
        .background { Rectangle().fill(.ultraThinMaterial).ignoresSafeArea() }
        .overlay(alignment: .bottom) {
            GlassEffectContainer(spacing: 4) {
                HStack(spacing: 10) {
                    Orb(icon: "xmark", label: "Close", size: 54) { leave() }.pageGlass(.circle, 0.6)
                    Button { let q = brief.question; leave(); browser.submit(q) } label: { Label("Search the web", systemImage: "magnifyingglass").label(17, .semibold).frame(maxWidth: .infinity).frame(height: 54).contentShape(.capsule) }.buttonStyle(Press()).pageGlass(.capsule, 0.6)
                    if brief.stage == .done { Orb(icon: "square.and.arrow.up", label: "Share", size: 54) { share([brief.question + "\n\n" + brief.text]) }.pageGlass(.circle, 0.6).transition(.scale.combined(with: .opacity)) }
                }
            }
            .padding(.horizontal, 16).padding(.bottom, 2)
        }
        .onAppear { brief.start() }
        .animation(.spring(duration: 0.5), value: brief.stage)
    }
    private var status: String {
        switch brief.stage { case .searching: "Looking around…"; case .reading: "Reading \(brief.sources.count) pages…"; case .writing: "Writing it up…"; default: "" }
    }
    private func leave() { brief.stop(); Sounds.shared.close(); browser.briefing = nil }
    private func open(_ u: URL) { brief.stop(); browser.briefing = nil; browser.go(u) }
}

/// Themes Marvin picked out, to try on right there.
struct ThemeChoices: View {
    var ids: [String]
    private var style: Style { .shared }
    var body: some View {
        ScrollView(.horizontal) {
            HStack(alignment: .top, spacing: 11) {
                ForEach(ids, id: \.self) { id in
                    let w = World.named(id), on = style.own.id == id, shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
                    Button { style.wear(id) } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Color.clear.frame(width: 112, height: 148).overlay { WorldPicture(world: w, tall: true) }.clipShape(shape)
                                .overlay { shape.strokeBorder(style.accent, lineWidth: on ? 3.5 : 0) }
                                .overlay(alignment: .topTrailing) { if on { Image(systemName: "checkmark").font(.system(size: 11, weight: .heavy)).foregroundStyle(style.onAccent).frame(width: 24, height: 24).background(style.accent, in: .circle).padding(8).transition(.scale.combined(with: .opacity)) } }
                            Text(w.name).label(15, .semibold).lineLimit(1)
                        }.frame(width: 112)
                    }.buttonStyle(Press()).accessibilityLabel("\(w.name). \(w.line)").accessibilityAddTraits(on ? .isSelected : []).accessibilityIdentifier("choice-\(id)")
                }
                Button { Browser.shared.asking = false; Browser.shared.sheet = .themes } label: { VStack(spacing: 8) { Image(systemName: "paintpalette").font(.system(size: 22, weight: .medium)); Text("All themes").label(14, .medium) }.frame(width: 112, height: 148).background(style.ink.opacity(0.08), in: .rect(cornerRadius: 20, style: .continuous)) }.buttonStyle(Press())
            }.padding(.horizontal, 16).animation(.spring(duration: 0.35), value: style.own.id)
        }.scrollIndicators(.hidden).padding(.horizontal, -16).transition(.opacity.combined(with: .offset(y: 10)))
    }
}

/// What he changed, with a way back.
struct ChangeRow: View {
    var change: Change
    @State private var undone = false
    private var style: Style { .shared }
    var body: some View {
        HStack(spacing: 11) {
            Image(systemName: undone ? "arrow.uturn.backward" : change.icon).font(.system(size: 16, weight: .semibold)).foregroundStyle(undone ? style.ink.opacity(0.6) : style.onAccent).frame(width: 34, height: 34).background(undone ? style.ink.opacity(0.1) : style.accent, in: .circle).contentTransition(.symbolEffect(.replace))
            Text(undone ? "Put back" : change.title).label(15, .semibold).lineLimit(2)
            Spacer(minLength: 6)
            if !undone { Button { withAnimation(.spring(duration: 0.3)) { undone = true }; change.back(); Sounds.shared.close(); Haptics.shared.tick(); Marvin.shared.play(.nod) } label: { Text("Undo").label(15, .semibold).padding(.horizontal, 14).frame(height: 34).background(style.ink.opacity(0.1), in: .capsule).contentShape(.capsule) }.buttonStyle(Press()) }
        }.padding(10).background(style.ink.opacity(0.07), in: .rect(cornerRadius: 20, style: .continuous)).transition(.opacity.combined(with: .offset(y: 8)))
    }
}
