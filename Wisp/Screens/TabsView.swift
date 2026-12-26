import SwiftUI

/// Every open page as a stack of cards. Swipe to move through them, tap one to open it, flick it up to let it go.
struct TabsView: View {
    var full: CGSize
    var safe: UIEdgeInsets
    var deck: Deck
    var choose: (WebTab) -> Void
    var done: () -> Void
    @State private var browser = Browser.shared
    @State private var locked = false
    private var style: Style { .shared }

    var body: some View {
        let list = browser.tabs(private: browser.showsPrivate), shape = DeckShape(full: full, safe: safe), shut = locked && browser.showsPrivate
        ZStack {
          Stage { ZStack(alignment: .topLeading) {
            Color.clear.contentShape(.rect).onTapGesture(perform: done)
            if shut || list.isEmpty {
                VStack(spacing: 14) {
                    if shut {
                        Button { check() } label: { Label("Unlock private tabs", systemImage: "faceid").label(17, .semibold).padding(.horizontal, 24).frame(height: 54).glass(.capsule) }.buttonStyle(Press())
                    } else {
                        Text("Browse without a trace").display(26, .semibold)
                        Text("Private tabs keep no history, and forget cookies when you close them.").label(16).foregroundStyle(style.soft).multilineTextAlignment(.center)
                    }
                }
                .padding(.horizontal, 44).frame(width: full.width, height: shape.card.height).offset(y: shape.top)
            } else {
                if let o = deck.origin { let f = deck.form(0, shape); Neck(from: o, card: f.rect, corner: f.corner, e: deck.enter.x, color: liquid, words: o.width > 100 && browser.current.url != nil ? browser.current.host : nil) }
                ForEach(Array(list.enumerated()), id: \.element.id) { i, t in
                    let d = deck.distance(t.id), up = deck.lift(t.id)
                    if d > -3.6, d < 2.8 {
                        let form = deck.form(d, shape), born = deck.birth(d), out = deck.gone(t.id), sway = deck.sway(t.id)
                        let lean: Double = Double(sway) * 0.055 * min(1, max(0, -Double(up) / 160)), drift: CGFloat = sway * max(0, min(1, -up / 60))
                        let seen: Double = max(0, min(1, (d + 3.6) / 0.8)) * (1 - max(0, out - 0.50) * 2) * (abs(d) < 0.5 ? 1 : min(1, born * 6))
                        TabCard(tab: t, d: d, size: shape.card, now: form.rect.size, corner: form.corner, shown: form.shown, titled: form.titled)
                            // Thrown away, it leans back, shrinks and melts into light.
                            .rotation3DEffect(.degrees(out * 34), axis: (x: 1, y: 0, z: 0), anchor: .bottom, perspective: 0.45)
                            .rotationEffect(.degrees(lean), anchor: .bottom)
                            .scaleEffect(1 - 0.30 * out)
                            .blur(radius: max(0, out - 0.45) * 16)
                            .opacity(seen)
                            .contentShape(.rect)
                            .onTapGesture { choose(t) }
                            .contextMenu { menu(t, shape) }
                            .accessibilityElement(children: .ignore).accessibilityLabel(t.name).accessibilityAddTraits(.isButton).accessibilityIdentifier("card-\(i)")
                            .accessibilityAction { choose(t) }.accessibilityAction(named: "Close") { deck.dismiss(t.id, shape: shape) }
                            .offset(x: form.rect.minX + drift, y: form.rect.minY + up)
                            .zIndex(Double(i))
                    }
                }
            }
          }
          .frame(width: full.width, height: full.height, alignment: .topLeading)
          .gesture(DeckPan { deck.pan($0, shape: shape) })
          .simultaneousGesture(MagnifyGesture().onEnded { g in      // spreading two fingers opens the card in the middle
              let i = Int(deck.pos.x.rounded())
              if g.magnification > 1.18, !shut, list.indices.contains(i) { choose(list[i]) }
          })
          }
          // Laid out just like the main bar, so the buttons stay at the same height when you come and go.
          VStack(spacing: 0) {
            Spacer(minLength: 0)
            controls.padding(.horizontal, 14).padding(.bottom, 2).opacity(deck.buttonsIn).allowsHitTesting(browser.grid)
          }
        }
        .onAppear {
            deck.passed = { i, _ in
                Sounds.shared.pluck(0.35 + Double(i % 6) * 0.08, volume: 0.13); Haptics.shared.tick()
            }
            deck.left = { id in
                guard let t = browser.tabs.first(where: { $0.id == id }) else { return }
                Haptics.shared.soft(); Sounds.shared.pluck(0.3, volume: 0.18)
                let at = CGPoint(x: shape.x(max(-1, min(1, deck.distance(id)))) + shape.card.width / 2 + deck.sway(id), y: max(safe.top + 30, shape.top + shape.card.height / 2 + deck.lift(id)))
                Motes.shared.pop(at, 34, force: 210)
                close(t)
            }
            begin(); check()
        }
        .onDisappear { deck.stop() }
        .onChange(of: list.map(\.id)) { _, ids in if !browser.showsPrivate || !locked { deck.sync(ids) } }
        .onChange(of: browser.showsPrivate) { _, _ in browser.origin = CGRect(x: 14, y: full.height - max(safe.bottom, 12) - 54, width: 52, height: 52); begin() }        // out of the glasses button
    }

    /// The colour the first card is made of before its picture appears. It matches the bar.
    private var liquid: Color {
        let t = browser.current
        if t.url == nil { let s = Color(style.world.sky[1]); return style.world.dark ? s.mix(with: .white, by: 0.20) : s.mix(with: .white, by: 0.62) }
        return t.light ? Color(white: 0.985) : Color(white: 0.15)
    }

    /// Closes a tab. When there are none left, a new one opens by itself.
    private func close(_ t: WebTab) {
        let last = browser.tabs(private: t.isPrivate).count == 1
        browser.close(t)
        if last { refill(t.isPrivate) }
    }
    private func refill(_ wasPrivate: Bool) {
        if wasPrivate, browser.tabs(private: false).contains(where: { $0.url != nil }) {
            withAnimation(.spring(duration: 0.45)) { browser.showsPrivate = false }; Marvin.shared.hiding = false
        } else { browser.new(); withAnimation(.spring(duration: 0.5)) { browser.grid = false } }
    }

    private func begin() {
        let list = browser.tabs(private: browser.showsPrivate)
        deck.open(list.map(\.id), at: list.firstIndex { $0.id == browser.currentID } ?? max(list.count - 1, 0), from: browser.origin, held: browser.rising)
    }
    /// Sends several cards off one after another. The ones out of sight just close.
    private func tidy(_ extra: [WebTab]) {
        let shape = DeckShape(full: full, safe: safe)
        Haptics.shared.arrive(); Sounds.shared.phrase([9, 7, 5], volume: 0.2, gap: 0.07)
        let seen = extra.filter { let d = deck.distance($0.id); return d > -3.6 && d < 2.8 }
        for t in extra where !seen.contains(where: { $0.id == t.id }) { browser.close(t) }
        for (i, t) in seen.reversed().enumerated() { Task { try? await Task.sleep(for: .seconds(Double(i) * 0.07)); deck.dismiss(t.id, shape: shape) } }
    }

    @ViewBuilder private func menu(_ t: WebTab, _ shape: DeckShape) -> some View {
        Button("Duplicate", systemImage: "plus.square.on.square") { browser.insert(WebTab(url: t.url, title: t.title, isPrivate: t.isPrivate), after: t, show: false) }
        if let u = t.url {
            Button(Library.shared.isFavorite(u) ? "Remove bookmark" : "Bookmark", systemImage: "bookmark") { Library.shared.toggleFavorite(u, title: t.title); Sounds.shared.keep() }
            Button("Copy link", systemImage: "link") { UIPasteboard.general.url = u }
        }
        Button("Close other tabs", systemImage: "rectangle.stack.badge.minus") { browser.closeOthers(than: t) }
        Button("Close", systemImage: "xmark", role: .destructive) { deck.dismiss(t.id, shape: shape) }
    }

    private var controls: some View {
        let extra = browser.clutter(private: browser.showsPrivate)
        return GlassEffectContainer(spacing: 4) {
            HStack(spacing: 10) {
                Orb(icon: browser.showsPrivate ? "sunglasses.fill" : "sunglasses", label: browser.showsPrivate ? "Show normal tabs" : "Show private tabs", size: 52) {
                    Sounds.shared.toggle(!browser.showsPrivate); Haptics.shared.soft()
                    withAnimation(.spring(duration: 0.45)) { browser.showsPrivate.toggle() }
                    Marvin.shared.hiding = browser.showsPrivate; check()
                }.glass(.circle, tint: browser.showsPrivate ? style.accent.opacity(0.35) : nil)
                Button { browser.new(private: browser.showsPrivate); withAnimation(.spring(duration: 0.5)) { browser.grid = false } } label: {
                    Label("New tab", systemImage: "plus").label(17, .semibold).foregroundStyle(style.onAccent).frame(maxWidth: .infinity).frame(height: 52).contentShape(.capsule)
                }.buttonStyle(Press()).glass(.capsule, tint: style.accent)
                Menu {
                    if !extra.isEmpty { Button("Close \(extra.count) duplicate\(extra.count == 1 ? "" : "s")", systemImage: "square.stack.3d.up") { tidy(extra) } }
                    Button("Close all", systemImage: "xmark", role: .destructive) { Sounds.shared.close(); tidy(browser.tabs(private: browser.showsPrivate)) }
                    if !browser.closed.isEmpty { Section("Closed recently") { ForEach(browser.closed.prefix(6)) { c in Button(c.title) { browser.reopen(c); withAnimation { browser.grid = false } } } } }
                } label: { Image(systemName: "ellipsis").font(.system(size: 19, weight: .medium)).frame(width: 52, height: 52).contentShape(.circle) }
                .foregroundStyle(style.ink).glass(.circle).accessibilityLabel("More")
            }
        }
    }
    private func check() {
        locked = style.lockPrivate && !browser.unlocked && !browser.tabs(private: true).isEmpty
        if locked, browser.showsPrivate { Task { let ok = await browser.unlock(); withAnimation { locked = !ok }; if ok { begin() } } }
    }
}

struct TabCard: View {
    var tab: WebTab
    var d: Double
    var size: CGSize            // when it is settled
    var now: CGSize             // at this moment, while it grows out of a control
    var corner: CGFloat = 27
    var shown = 1.0             // how much of its picture has come through the glass
    var titled = 1.0
    private var style: Style { .shared }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous), k = max(now.width / max(size.width, 1), now.height / max(size.height, 1))
        picture
            .frame(width: size.width, height: size.height, alignment: .top).clipped().scaleEffect(k, anchor: .top)
            .frame(width: now.width, height: now.height, alignment: .top).opacity(shown).clipShape(shape)
            .overlay { shape.fill(.black.opacity(min(0.16, max(0, -d) * 0.07))) }
            .overlay { shape.strokeBorder(.white.opacity(style.world.dark ? 0.16 : 0.45), lineWidth: 0.7) }
            .shadow(color: .black.opacity(0.20 * shown), radius: 22, x: -3, y: 12)
            .overlay(alignment: .topLeading) {
                HStack(spacing: 9) {
                    Group { if tab.url == nil { Face(size: 25) } else { SiteIcon(url: tab.url, size: 21) } }.opacity(max(0, min(1, 1.9 + d * 1.05))).blur(radius: max(0, -d - 0.6) * 2.4)
                    Text(tab.url == nil ? tab.name : Address.clean(tab.name, tab.url)).label(17, .semibold).lineLimit(1).fixedSize()
                        .frame(width: size.width * 0.60, alignment: .leading)
                        .mask { LinearGradient(stops: [.init(color: .black, location: 0.80), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing) }
                        .opacity(max(0, min(1, 1 + d * 1.7)))
                }
                .foregroundStyle(style.ink).shadow(color: style.world.dark ? .black.opacity(0.35) : .clear, radius: 5).opacity(titled)
                .offset(x: 20, y: -36)
            }
    }
    @ViewBuilder private var picture: some View {
        if tab.url == nil {
            WorldPicture(world: style.world, tall: true).frame(width: size.width, height: size.height).clipped().overlay(alignment: .top) {      // Marvin as he looks today
                MarvinStill(look: Look(shades: tab.isPrivate ? 1 : 0)).foregroundStyle(style.chosen ?? Color(style.world.ink)).frame(width: size.width * 0.92, height: size.width * 0.92).offset(y: size.width * (2.173 * RootView.perch - 0.15 - 0.46))
            }
        }
        else if let i = tab.snapshot { Image(uiImage: i).resizable().scaledToFill() }
        else {
            ZStack {
                (tab.tint.map { Color($0) } ?? Color(uiColor: .systemBackground))
                VStack(spacing: 14) { SiteIcon(url: tab.url, size: 64); Text(tab.host).label(15, .medium).foregroundStyle(.secondary) }.padding(20)
            }
        }
    }
}
