import SwiftUI

/// Choosing what Marvin thinks with, and connecting it.
struct BrainView: View {
    @State private var style = Style.shared
    @State private var open: Brain?             // the one being connected
    @State private var key = ""
    @State private var busy = false
    @State private var trouble = ""
    @State private var kept: Set<Brain> = Set(Brain.allCases.filter { $0 == .phone || $0.key != nil })
    @FocusState private var typing: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Connect an AI service and \(style.marvin) can talk about anything, write, plan, and look things up when he needs to.").label(16).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.bottom, 4)
                ForEach(Brain.allCases) { card($0) }
                VStack(spacing: 2) {
                    Toggle(isOn: $style.brainReads) { VStack(alignment: .leading, spacing: 2) { Text("Can read the page you're on").label(17); Text("So you can ask about it.").label(14).foregroundStyle(.secondary) }.padding(.vertical, 8) }.tint(style.accent)
                }.padding(.horizontal, 16).padding(.vertical, 4).background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 22, style: .continuous)).padding(.top, 6)
                Text("With a connected service, what you ask \(style.marvin) goes to that company, along with the page if you allow it above. On Gemini's free plan, Google may use it to improve its products. Nothing is ever sent from private tabs, and your key stays in this phone's keychain.").label(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }.padding(.horizontal, 20).padding(.vertical, 12)
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle("\(style.marvin)'s brain").navigationBarTitleDisplayMode(.inline)
    }

    private func card(_ b: Brain) -> some View {
        let on = style.brain == b && kept.contains(b), shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        return VStack(alignment: .leading, spacing: 14) {
            Button { tap(b) } label: {
                HStack(spacing: 14) {
                    Image(systemName: b.icon).font(.system(size: 20, weight: .semibold)).foregroundStyle(on ? style.onAccent : style.accent).frame(width: 46, height: 46).background(on ? AnyShapeStyle(style.accent) : AnyShapeStyle(style.accent.opacity(0.14)), in: .rect(cornerRadius: 14, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) { Text(b.name).label(18, .semibold); Text(b.line).label(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).multilineTextAlignment(.leading) }
                    Spacer(minLength: 0)
                    if on { Image(systemName: "checkmark").font(.system(size: 15, weight: .bold)).foregroundStyle(style.accent).transition(.scale.combined(with: .opacity)) }
                }.contentShape(.rect)
            }.buttonStyle(Press()).accessibilityIdentifier("brain-" + b.rawValue).accessibilityAddTraits(on ? .isSelected : [])
            if open == b { connect(b).transition(.opacity.combined(with: .offset(y: -8))) }
            else if b != .phone, kept.contains(b) {
                Button("Disconnect") { b.keep(nil); withAnimation(.spring(duration: 0.35)) { kept.remove(b); if style.brain == b { style.brain = .phone } }; Sounds.shared.close(); Haptics.shared.tick() }.label(15, .medium).foregroundStyle(.secondary).padding(.leading, 60).frame(minHeight: 30)
            }
        }
        .padding(15).background(.quaternary.opacity(0.6), in: shape).overlay { shape.strokeBorder(style.accent, lineWidth: on ? 2.5 : 0) }
    }
    private func connect(_ b: Brain) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Button { if let u = b.keyPage { Browser.shared.sheet = nil; Browser.shared.asking = false; Browser.shared.insert(WebTab(), after: nil, show: true); Browser.shared.go(u); Browser.shared.note("Copy the key, then come back to \(style.marvin)'s brain", icon: "key") } } label: {
                step(1, "Get a key from \(b.maker)", "arrow.up.right")
            }.buttonStyle(Press())
            VStack(alignment: .leading, spacing: 9) {
                step(2, "Paste it here", nil)
                HStack(spacing: 8) {
                    SecureField("Your \(b.name) key", text: $key).label(16).focused($typing).textContentType(.none).autocorrectionDisabled().textInputAutocapitalization(.never).submitLabel(.done).onSubmit { join(b) }.padding(.horizontal, 15).frame(height: 46).background(.quaternary, in: .rect(cornerRadius: 15, style: .continuous)).accessibilityIdentifier("key")
                    PasteButton(payloadType: String.self) { s in if let s = s.first { Task { @MainActor in key = s.trimmingCharacters(in: .whitespacesAndNewlines); trouble = "" } } }.labelStyle(.iconOnly).buttonBorderShape(.capsule).tint(style.accent)
                }
            }
            if !trouble.isEmpty { Text(trouble).label(14).foregroundStyle(.red).fixedSize(horizontal: false, vertical: true).transition(.opacity) }
            Button { join(b) } label: {
                HStack(spacing: 10) { if busy { ProgressView().tint(style.onAccent) }; Text(busy ? "Trying it…" : "Connect").label(17, .semibold) }.foregroundStyle(style.onAccent).frame(maxWidth: .infinity).frame(height: 48).background(style.accent.opacity(key.isEmpty ? 0.4 : 1), in: .capsule).contentShape(.capsule)
            }.buttonStyle(Press()).disabled(key.isEmpty || busy).accessibilityIdentifier("connect")
        }
    }
    private func step(_ n: Int, _ s: String, _ icon: String?) -> some View {
        HStack(spacing: 11) { Text("\(n)").label(14, .bold).foregroundStyle(style.accent).frame(width: 26, height: 26).background(style.accent.opacity(0.14), in: .circle); Text(s).label(16, .medium); if let icon { Image(systemName: icon).font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary) }; Spacer(minLength: 0) }.contentShape(.rect)
    }
    private func tap(_ b: Brain) {
        key = ""; trouble = ""; Haptics.shared.tick()
        if kept.contains(b) { withAnimation(.spring(duration: 0.35)) { style.brain = b; open = nil }; Sounds.shared.keep() }
        else { withAnimation(.spring(duration: 0.4)) { open = open == b ? nil : b }; Sounds.shared.tap() }
    }
    private func join(_ b: Brain) {
        let k = key.trimmingCharacters(in: .whitespacesAndNewlines); guard !k.isEmpty, !busy else { return }
        typing = false; busy = true; trouble = ""
        Task {
            let t = await b.trouble(with: k); busy = false
            if let t, t != .busy { withAnimation { trouble = t == .key ? "\(b.maker) didn't accept that key. Check that you copied all of it." : t == .credit ? "The key works, but there's no credit on that \(b.maker) account yet." : t.words(b) }; Haptics.shared.soft(); return }
            guard b.keep(k) else { withAnimation { trouble = "The key works, but this phone wouldn't store it." }; return }
            withAnimation(.spring(duration: 0.45)) { kept.insert(b); style.brain = b; open = nil }; key = ""
            Sounds.shared.arrive(); Haptics.shared.arrive(); Marvin.shared.play(.cheer)
        }
    }
}
