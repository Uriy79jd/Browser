import SwiftUI

/// The first time: a dim room, and one thing to do about it.
struct WelcomeView: View {
    var safe: UIEdgeInsets
    var full: CGSize
    @State private var look = Look.shared
    @State private var step = 0
    @State private var hint = false
    @State private var lit = false
    @State private var leaving = false

    var body: some View {
        let pane = look.pane
        ZStack {
            LightView(pane: pane, cast: cast, playful: step < 3, dim: !lit) { p in touched(p) }
                .accessibilityHidden(true)
            Group {
                if step == 0 { first(pane) }
                else if step == 1 { title(pane) }
                else if step == 2 { glasses(pane) }
                else { privacy(pane) }
            }
            .transition(.asymmetric(insertion: .scale(scale: 1.06).combined(with: .opacity), removal: .opacity))
        }
        .frame(width: full.width, height: full.height)
        .foregroundStyle(pane.words)
        .opacity(leaving ? 0 : 1)
        .task { try? await Task.sleep(for: .seconds(0.9)); withAnimation(.easeInOut(duration: 1)) { hint = true } }
    }

    /// The name, then each glass's own name as you try it.
    private var cast: Cast? {
        guard lit, step == 1 || step == 2 else { return nil }
        let w = min(full.width - 56, 520)
        return Cast(text: step == 1 ? "Glint" : look.pane.name, pane: look.pane, middle: CGPoint(x: full.width / 2, y: full.height * (step == 1 ? 0.36 : 0.27)), room: CGSize(width: w, height: step == 1 ? 150 : 104))
    }

    private func touched(_ p: CGPoint) {
        Sounds.shared.drop(p.y / (full.height / full.width), pan: Float(p.x * 2 - 1)); Touch.shared.soft()
        if step == 0 { switchOn() }
    }
    private func switchOn() {
        guard step == 0, !lit else { return }
        withAnimation(.easeOut(duration: 0.5)) { hint = false }
        lit = true
        Sounds.shared.bloom(); Touch.shared.arrive()
        withAnimation(.spring(duration: 0.9, bounce: 0.2).delay(1.5)) { step = 1 }
    }
    private func next() { Sounds.shared.page(); Touch.shared.tick(); withAnimation(.spring(duration: 0.55, bounce: 0.2)) { step += 1 } }

    private func first(_ pane: Pane) -> some View {
        VStack(spacing: 18) {
            Spacer()
            TimelineView(.animation(minimumInterval: 1 / 30)) { tl in
                Canvas { g, s in
                    let t = tl.date.timeIntervalSinceReferenceDate
                    for i in 0..<3 {
                        let k = (t / 3 + Double(i) / 3).truncatingRemainder(dividingBy: 1), r = 10 + k * 54
                        g.stroke(Path(ellipseIn: CGRect(x: s.width / 2 - r, y: s.height / 2 - r, width: r * 2, height: r * 2)),
                                 with: .conicGradient(Gradient(colors: Spectrum.colors + [Spectrum.colors[0]]), center: CGPoint(x: s.width / 2, y: s.height / 2), angle: .radians((t * 0.6).truncatingRemainder(dividingBy: 2 * .pi))), lineWidth: (1 - k) * 5)
                    }
                }
            }
            .frame(width: 140, height: 140)
            Text("Touch to let the light in").font(.plain(20, .semibold))
            Spacer()
        }
        .opacity(hint ? 1 : 0)
        .allowsHitTesting(false)
        .accessibilityElement(children: .ignore).accessibilityLabel("Welcome to Glint").accessibilityHint("Double tap to begin").accessibilityAddTraits(.isButton).accessibilityAction { switchOn() }
        .accessibilityIdentifier("touch")
    }

    private func title(_ pane: Pane) -> some View {
        VStack(spacing: 0) {
            Spacer()
            Text("A private browser,\nmade of light and glass").font(.plain(21, .semibold)).multilineTextAlignment(.center).lineSpacing(3)
                .shadow(color: pane.ground, radius: 8).allowsHitTesting(false)
                .accessibilityLabel("Glint. A private browser, made of light and glass.")
            Button("Begin", action: next).buttonStyle(TintedGlass(pane: pane)).spills("begin").padding(.top, 34).padding(.bottom, safe.bottom + full.height * 0.16)
        }
    }

    private func glasses(_ pane: Pane) -> some View {
        VStack(spacing: 0) {
            Spacer().allowsHitTesting(false)
            VStack(spacing: 5) {
                Text("Choose your glass").font(.plain(24, .bold))
                Text(pane.note).font(.plain(16, .medium)).foregroundStyle(pane.quiet).contentTransition(.opacity)
            }
            .shadow(color: pane.ground, radius: 8).allowsHitTesting(false)
            ScrollView(.horizontal) {
                HStack(spacing: 14) {
                    ForEach(Pane.all) { p in
                        let on = look.light == p.id
                        Button { look.light = p.id; Touch.shared.arrive(); Task { try? await Task.sleep(for: .seconds(0.12)); Sounds.shared.change() } } label: {
                            Group { if let i = Shine.picture(p, size: CGSize(width: 84, height: 112)) { Image(uiImage: i).resizable().scaledToFill() } else { p.ground } }
                                .frame(width: 84, height: 112).clipShape(.rect(cornerRadius: 26, style: .continuous))
                                .overlay { RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.9), lineWidth: on ? 4 : 1.4) }
                                .overlay { if on { RoundedRectangle(cornerRadius: 29, style: .continuous).inset(by: -3).stroke(pane.spot, lineWidth: 2) } }
                                .shadow(color: .black.opacity(0.22), radius: 9, y: 6)
                                .scaleEffect(on ? 1.06 : 0.96).animation(.spring(duration: 0.4, bounce: 0.4), value: on)
                        }.buttonStyle(Squeeze()).accessibilityLabel(p.name).accessibilityHint(p.note).accessibilityAddTraits(on ? .isSelected : [])
                    }
                }.padding(.horizontal, 26).padding(.vertical, 22)
            }
            .scrollIndicators(.hidden)
            Button("Use this one", action: next).buttonStyle(TintedGlass(pane: pane)).spills("use").padding(.top, 8).padding(.bottom, safe.bottom + 30)
        }
    }

    private func privacy(_ pane: Pane) -> some View {
        VStack(spacing: 22) {
            VStack(alignment: .leading, spacing: 18) {
                Text("Yours alone").font(.title(28))
                VStack(alignment: .leading, spacing: 13) {
                    point("shield.lefthalf.filled", "Ads, trackers and cookie notices are kept off pages", pane)
                    point("burst", "One button shatters everything you've done", pane)
                    point("iphone", "There's no account, and nothing about you is collected", pane)
                }
                Rectangle().fill(pane.line).frame(height: 1)
                Text("Search with").font(.plain(18, .bold))
                VStack(spacing: 0) {
                    ForEach([Engine.duckduckgo, .brave, .startpage, .google]) { e in
                        Button { look.engine = e; Sounds.shared.tap(); Touch.shared.tick() } label: {
                            HStack { VStack(alignment: .leading, spacing: 1) { Text(e.name).font(.plain(16.5, .medium)); Text(e.note).font(.plain(12.5)).foregroundStyle(pane.quiet) }; Spacer(); if look.engine == e { Image(systemName: "checkmark").font(.system(size: 16, weight: .bold)).foregroundStyle(pane.spot) } }.frame(height: 50).contentShape(.rect)
                        }.buttonStyle(.plain).accessibilityAddTraits(look.engine == e ? .isSelected : [])
                    }
                }
            }
            .padding(26).frame(maxWidth: min(full.width - 32, 440)).slab(pane, corner: 36).spills("privacy", corner: 36, strength: 0.5)
            Button("Start browsing") {
                Sounds.shared.arrive(); Touch.shared.arrive()
                withAnimation(.easeInOut(duration: 0.5)) { leaving = true } completion: { look.welcomed = true }
            }.buttonStyle(TintedGlass(pane: pane)).spills("start")
        }
    }
    private func point(_ icon: String, _ text: String, _ pane: Pane) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 13) { Image(systemName: icon).font(.system(size: 17, weight: .medium)).foregroundStyle(pane.spot).frame(width: 24); Text(text).font(.plain(16.5)).fixedSize(horizontal: false, vertical: true) }
    }
}
