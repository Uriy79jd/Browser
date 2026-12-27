import SwiftUI

/// The first minute: wake Marvin, tell him your name, then choose a theme.
struct WelcomeView: View {
    var full: CGSize
    var safe: UIEdgeInsets
    @Binding var naming: Bool           // the keyboard is up, so Marvin makes room
    @State private var step = 0
    @State private var on = false
    @State private var style = Style.shared
    @State private var name = ""
    @FocusState private var typing: Bool
    static var poked: () -> Void = {}

    var body: some View {
        let room = Room(full: full, safe: safe)
        ZStack {
            if step == 0 { Color.clear.contentShape(.rect).ignoresSafeArea().onTapGesture { wake() }.accessibilityIdentifier("wake").accessibilityLabel("Wake \(style.marvin)").accessibilityAddTraits(.isButton) }
            VStack(spacing: 10) {
                if room.broad { Spacer(minLength: 0) }
                Group {
                    if step == 0 { heading("Someone is asleep here", "Tap to wake him.") }
                    else if step == 1 { heading("This is \(style.marvin)", "He sits in the bar while you browse. Tap him to ask about a page, or tell him what to do.") }
                    else if step == 2 { heading("What should he call you?", "It stays on this phone.") }
                    else { heading(name.isEmpty ? "Choose a theme" : "Choose a theme, \(name)", style.here ? "You can change it whenever you like." : "\(style.marvin) and all AI are off. You can turn him on in Customize.") }
                }
                .padding(.top, 34).transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 14)), removal: .opacity))
                if room.broad { Spacer().frame(height: 26) } else { Spacer() }
                if step == 2 {
                    TextField("Your name", text: $name).display(24, .medium).multilineTextAlignment(.center).textContentType(.givenName).textInputAutocapitalization(.words).autocorrectionDisabled().submitLabel(.done)
                        .focused($typing).onSubmit { next() }.frame(height: 62).padding(.horizontal, 24).glass(.capsule).padding(.horizontal, 28).padding(.bottom, 4).accessibilityIdentifier("name")
                        .onChange(of: name) { a, b in if b.count > 24 { name = String(b.prefix(24)) }; Marvin.shared.keystroke(); Sounds.shared.key() }
                        .transition(.opacity.combined(with: .offset(y: 30)))
                }
                if step == 3 { skies.transition(.opacity.combined(with: .offset(y: 40))) }
                if step > 0 {
                    Button { next() } label: { Text(step == 1 ? "Hello, \(style.marvin)" : step == 2 ? (name.isEmpty ? "Skip" : "That's me") : "Start browsing").contentTransition(.opacity).label(18, .semibold).foregroundStyle(style.onAccent).frame(maxWidth: .infinity).frame(height: 58).contentShape(.capsule) }
                        .buttonStyle(Press()).glass(.capsule, tint: style.accent).padding(.horizontal, 28).padding(.bottom, 14).transition(.opacity.combined(with: .offset(y: 30)))
                    if step == 1 {
                        Button { alone() } label: { Text("Use Wisp without him").label(17, .medium).foregroundStyle(Color(style.world.step)).shadow(color: style.world.step == 0xFFFFFF ? .black.opacity(0.55) : .clear, radius: 4).frame(maxWidth: .infinity).frame(height: 46).contentShape(.rect) }.buttonStyle(Press()).padding(.horizontal, 28).padding(.top, -6).padding(.bottom, 8).accessibilityIdentifier("without")
                            .accessibilityHint("Turns off everything AI").transition(.opacity)
                        Button { Browser.shared.sheet = .backup } label: { Text("Restore a backup").label(16, .medium).foregroundStyle(Color(style.world.step)).shadow(color: style.world.step == 0xFFFFFF ? .black.opacity(0.55) : .clear, radius: 4).frame(maxWidth: .infinity).frame(height: 40).contentShape(.rect) }.buttonStyle(Press()).padding(.horizontal, 28).padding(.top, -10).padding(.bottom, 8).transition(.opacity)
                    }
                }
                if room.broad { Spacer(minLength: 0) }
            }
            .padding(.bottom, room.broad ? 24 : 0).frame(maxWidth: 600).frame(maxWidth: .infinity).padding(.leading, room.broad ? full.width / 2 - safe.left : 0)     // open like a book, he has one half and this has the other
            .multilineTextAlignment(.center).opacity(on ? 1 : 0)
        }
        .foregroundStyle(style.ink)
        .onChange(of: typing) { _, on in naming = on }
        .onAppear {
            Marvin.shared.nap()
            Self.poked = { if step == 0 { wake() } else { Marvin.shared.poke(CGPoint(x: 0, y: 0.2)) } }
            withAnimation(.easeOut(duration: 1.2).delay(0.4)) { on = true }
        }
    }
    private func heading(_ a: String, _ b: String) -> some View {
        VStack(spacing: 10) { Text(a).display(34, .semibold).accessibilityAddTraits(.isHeader); Text(b).label(18).foregroundStyle(style.soft) }.padding(.horizontal, 34).fixedSize(horizontal: false, vertical: true).id(a)
    }
    private var skies: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 12) {
                ForEach(World.all) { w in
                    Button {
                        style.mode = .one; style.worldID = w.id
                        Haptics.shared.double(); Marvin.shared.play([.hop, .spin, .cheer].randomElement()!)
                        Task { await Sounds.shared.prepare(w); Sounds.shared.world() }
                    } label: {
                        VStack(spacing: 8) {
                            WorldPicture(world: w).frame(width: 92, height: 118).clipShape(.rect(cornerRadius: 22, style: .continuous))
                                .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white, lineWidth: style.world.id == w.id ? 4 : 0) }.shadow(color: .black.opacity(0.18), radius: 10, y: 5)
                            Text(w.name).label(15, .semibold).foregroundStyle(Color(style.world.step)).shadow(color: style.world.step == 0xFFFFFF ? .black.opacity(0.55) : .clear, radius: 4)
                        }
                    }.buttonStyle(Press()).accessibilityAddTraits(style.world.id == w.id ? .isSelected : [])
                }
            }.padding(.horizontal, 24).padding(.vertical, 12)
        }.scrollIndicators(.hidden)
    }
    private func wake() {
        guard step == 0 else { return }
        let m = Marvin.shared
        m.rouse(); m.play(.stretch); Sounds.shared.wake(); Haptics.shared.arrive()
        Motes.shared.pop(CGPoint(x: Room(full: full, safe: safe).broad ? Room(full: full, safe: safe).half : Room(full: full, safe: safe).mid, y: full.height * 0.4), 40, force: 190)
        withAnimation(.spring(duration: 0.8, bounce: 0.2)) { step = 1 }
        Task { try? await Task.sleep(for: .seconds(1.7)); m.play(.wave); Sounds.shared.say(.hello); Haptics.shared.double() }
    }
    /// No Marvin, and nothing that thinks, until he is turned back on.
    private func alone() {
        let m = Marvin.shared
        m.play(.wave); Sounds.shared.close(); Haptics.shared.soft()
        Task { try? await Task.sleep(for: .seconds(0.9)); withAnimation(.spring(duration: 0.8, bounce: 0.1)) { style.here = false; step = 3 } }
    }
    private func next() {
        let m = Marvin.shared
        switch step {
        case 1:
            Sounds.shared.open(); Haptics.shared.soft(); m.play(.nod)
            withAnimation(.spring(duration: 0.7, bounce: 0.2)) { step = 2 }
            Task { try? await Task.sleep(for: .seconds(0.7)); if step == 2 { typing = true; m.pondering = true } }
        case 2:
            typing = false; m.pondering = false
            name = name.trimmingCharacters(in: .whitespacesAndNewlines); style.person = name
            Sounds.shared.phrase([5, 9, 12], volume: 0.3); Haptics.shared.double(); m.play(name.isEmpty ? .nod : .cheer); if !name.isEmpty { Sounds.shared.say(.happy) }
            withAnimation(.spring(duration: 0.7, bounce: 0.2)) { step = 3 }
        default: Sounds.shared.wake(); Haptics.shared.arrive(); if style.here { m.play(.spin) }; style.welcomed = true
        }
    }
}
