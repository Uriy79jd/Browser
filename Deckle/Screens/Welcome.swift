import SwiftUI

/// The first time: a clean sheet, and nothing to do but touch it.
struct WelcomeView: View {
    var safe: UIEdgeInsets
    var full: CGSize
    @State private var look = Look.shared
    @State private var step = 0
    @State private var touches = 0
    @State private var hint = false
    @State private var leaving = false

    var body: some View {
        let paper = look.paper
        ZStack {
            MarbleView(paper: paper, playful: step < 2, bare: step == 0) { p in touched(p) }
                .accessibilityHidden(true)
            Group {
                if step == 0 { first(paper) }
                else if step == 1 { title(paper) }
                else if step == 2 { papers(paper) }
                else { privacy(paper) }
            }
            .transition(.asymmetric(insertion: .scale(scale: 1.14).combined(with: .opacity), removal: .offset(y: -40).combined(with: .opacity)))
        }
        .frame(width: full.width, height: full.height)
        .foregroundStyle(paper.words)
        .opacity(leaving ? 0 : 1)
        .task { try? await Task.sleep(for: .seconds(1.2)); withAnimation(.easeInOut(duration: 1)) { hint = true } }
    }

    private func touched(_ p: CGPoint) {
        Sounds.shared.drop(p.y / (full.height / full.width), pan: Float(p.x * 2 - 1)); Touch.shared.soft()
        guard step == 0 else { return }
        touches += 1
        withAnimation(.easeOut(duration: 0.4)) { hint = false }
        if touches == 1 { Task { try? await Task.sleep(for: .seconds(2.2)); pour() } }
    }
    private func pour() {
        guard step == 0 else { return }
        Sounds.shared.bloom()
        withAnimation(.spring(duration: 0.7, bounce: 0.3).delay(1.5)) { step = 1 }
        Task { try? await Task.sleep(for: .seconds(1.6)); Sounds.shared.stamp(); Touch.shared.thud() }
    }
    private func next() { Sounds.shared.page(); Touch.shared.tick(); withAnimation(.spring(duration: 0.55, bounce: 0.25)) { step += 1 } }

    private func first(_ paper: Paper) -> some View {
        VStack(spacing: 22) {
            Spacer()
            TimelineView(.animation(minimumInterval: 1 / 30)) { tl in
                Canvas { g, s in
                    for i in 0..<3 {
                        let k = (tl.date.timeIntervalSinceReferenceDate / 2.7 + Double(i) / 3).truncatingRemainder(dividingBy: 1), r = 8 + k * 52
                        g.stroke(Path(ellipseIn: CGRect(x: s.width / 2 - r, y: s.height / 2 - r, width: r * 2, height: r * 2)), with: .color(paper.words.opacity((1 - k) * 0.5)), lineWidth: 1.6)
                    }
                }
            }
            .frame(width: 130, height: 130)
            Text("Touch the paper").font(.slant(24))
            Spacer()
        }
        .opacity(hint ? 1 : 0)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore).accessibilityLabel("Welcome to Deckle").accessibilityHint("Double tap to begin").accessibilityAddTraits(.isButton).accessibilityAction { pour() }
        .accessibilityIdentifier("touch")
    }

    private func title(_ paper: Paper) -> some View {
        VStack(spacing: 30) {
            VStack(spacing: 10) {
                Text("Deckle").font(.title(58)).tracking(paper.face.tight * 2)
                Text("A private browser,\nmade of paper and ink").font(.slant(20)).foregroundStyle(paper.quiet).multilineTextAlignment(.center)
            }
            .padding(.horizontal, 44).padding(.vertical, 38).onSheet(paper, seed: 11, rough: 3.2, lift: 18).rotationEffect(.degrees(-1.3))
            .allowsHitTesting(false)
            Button("Begin", action: next).buttonStyle(InkButton(paper: paper))
        }
    }

    private func papers(_ paper: Paper) -> some View {
        VStack(spacing: 24) {
            Spacer()
            VStack(spacing: 4) { Text("Choose your paper").font(.title(30)); Text("Each one plays its own tune").font(.slant(17)).foregroundStyle(paper.quiet) }
                .padding(.horizontal, 30).padding(.vertical, 20).onSheet(paper, seed: 14, rough: 2.6)
            ScrollView(.horizontal) {
                LazyHStack(spacing: 18) {
                    ForEach(Array(Paper.all.enumerated()), id: \.element.id) { i, p in
                        Button { look.light = p.id; Touch.shared.arrive(); Task { try? await Task.sleep(for: .seconds(0.12)); Sounds.shared.change() } } label: {
                            VStack(spacing: 8) {
                                Group { if let img = Marble.picture(p, size: CGSize(width: 118, height: 160), zoom: 0.8) { Image(uiImage: img).resizable().scaledToFill() } else { p.sheet } }
                                    .frame(width: 118, height: 160).clipShape(DeckleEdge(seed: i + 2, rough: 1.6))
                                    .overlay { DeckleEdge(seed: i + 2, rough: 1.6).stroke(.white.opacity(0.9), lineWidth: look.light == p.id ? 5 : 1) }
                                    .shadow(color: .black.opacity(0.35), radius: 10, y: 7)
                                    .rotationEffect(.degrees(look.light == p.id ? 0 : Double(i % 2) * 3 - 1.5)).scaleEffect(look.light == p.id ? 1.06 : 0.96)
                                Text(p.name).font(.custom(p.face.title, size: 15)).padding(.horizontal, 10).padding(.vertical, 4).onSheet(paper, seed: i, rough: 1, lift: 3)
                            }
                            .animation(.spring(duration: 0.4, bounce: 0.4), value: look.light)
                        }.buttonStyle(Squeeze()).accessibilityLabel(p.name).accessibilityAddTraits(look.light == p.id ? .isSelected : [])
                    }
                }.padding(.horizontal, 28).padding(.vertical, 18)
            }
            .scrollIndicators(.hidden).frame(height: 240)
            Button("Use this one", action: next).buttonStyle(InkButton(paper: paper)).padding(.bottom, safe.bottom + 26)
        }
    }

    private func privacy(_ paper: Paper) -> some View {
        VStack(spacing: 22) {
            VStack(alignment: .leading, spacing: 18) {
                Text("Yours alone").font(.title(32))
                VStack(alignment: .leading, spacing: 13) {
                    point("shield.lefthalf.filled", "Ads, trackers and cookie notices are kept off pages", paper)
                    point("scissors", "One button shreds everything you've done", paper)
                    point("iphone", "There's no account, and nothing about you is collected", paper)
                }
                Rectangle().fill(paper.line).frame(height: 1)
                Text("Search with").font(.title(19))
                VStack(spacing: 0) {
                    ForEach([Engine.duckduckgo, .brave, .startpage, .google]) { e in
                        Button { look.engine = e; Sounds.shared.tap(); Touch.shared.tick() } label: {
                            HStack { VStack(alignment: .leading, spacing: 1) { Text(e.name).font(.plain(16.5, .medium)); Text(e.note).font(.plain(12.5)).foregroundStyle(paper.quiet) }; Spacer(); if look.engine == e { Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)).foregroundStyle(paper.spot) } }.frame(height: 50).contentShape(.rect)
                        }.buttonStyle(.plain).accessibilityAddTraits(look.engine == e ? .isSelected : [])
                    }
                }
            }
            .padding(28).frame(maxWidth: min(full.width - 36, 440)).onSheet(paper, seed: 19, rough: 2.8, lift: 18)
            Button("Start browsing") {
                Sounds.shared.arrive(); Touch.shared.arrive()
                withAnimation(.easeInOut(duration: 0.5)) { leaving = true } completion: { look.welcomed = true }
            }.buttonStyle(InkButton(paper: paper))
        }
    }
    private func point(_ icon: String, _ text: String, _ paper: Paper) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 13) { Image(systemName: icon).font(.system(size: 17, weight: .medium)).foregroundStyle(paper.spot).frame(width: 24); Text(text).font(.body(16.5)).fixedSize(horizontal: false, vertical: true) }
    }
}
