import SwiftUI

/// Breaks a pane of glass and lets the pieces fall.
struct Shattering: ViewModifier, Animatable {
    var t: Double
    var seed: Double
    var pieces = 4.0
    var hit = UnitPoint(x: 0.5, y: 0.5)
    var reach = CGSize(width: 90, height: 560)
    var animatableData: Double { get { t } set { t = newValue } }
    @Environment(\.accessibilityReduceMotion) private var reduce
    func body(content: Content) -> some View {
        content.layerEffect(ShaderLibrary.shatterPane(.boundingRect, .float2(hit.x - 0.5, hit.y - 0.5), .float(pieces), .float(t), .float(seed)), maxSampleOffset: reach, isEnabled: t > 0.0001 && !reduce)
            .opacity(reduce ? 1 - t : 1)
    }
}

/// Lets a page slip out of focus, colours first.
struct Defocus: ViewModifier, Animatable {
    var t: Double
    var animatableData: Double { get { t } set { t = newValue } }
    func body(content: Content) -> some View { content.blur(radius: 9 * t, opaque: true).layerEffect(ShaderLibrary.focusPane(.boundingRect, .float(t)), maxSampleOffset: CGSize(width: 90, height: 130), isEnabled: t > 0.001) }
}

/// Everything you had open comes down at once. What's left is the wall, and the light on it.
struct ShatterView: View {
    var shred: Browser.Shred
    var full: CGSize
    @State private var t = 0.0

    var body: some View {
        Image(uiImage: shred.image).resizable().frame(width: full.width, height: full.height)
            .modifier(Shattering(t: t, seed: 5, pieces: full.width > 600 ? 11 : 7, hit: UnitPoint(x: 0.56, y: 0.42), reach: CGSize(width: 60, height: full.height)))
            .frame(width: full.width, height: full.height).contentShape(.rect)
            .accessibilityLabel("Everything is cleared")
            .task {
                try? await Task.sleep(for: .seconds(0.12))
                Sounds.shared.shred(); Touch.shared.shred()
                withAnimation(.linear(duration: 2.0)) { t = 1 }
                try? await Task.sleep(for: .seconds(1.9))
                Browser.shared.shred = nil
                // This view is gone by now, so what follows can't belong to it.
                Task.detached { @MainActor in
                    Sounds.shared.clear(); Touch.shared.arrive()
                    UIAccessibility.post(notification: .announcement, argument: "All clear")
                    try? await Task.sleep(for: .seconds(3.4))
                    Browser.shared.cleared = false
                }
            }
    }
}

/// Pinch a page and it slips out of focus; what it says comes into focus instead.
struct FocusView: View {
    var fold: Browser.Fold
    var pane: Pane
    var full: CGSize
    var safe: UIEdgeInsets
    @State private var blur = 0.0
    @State private var card = false
    @State private var text = ""
    @State private var writing = true

    var body: some View {
        ZStack {
            Group { if let i = fold.image { Image(uiImage: i).resizable().scaledToFill().frame(width: full.width, height: full.height, alignment: .top).clipped() } else { pane.ground } }
                .modifier(Defocus(t: blur))
                .overlay(pane.ground.opacity(0.30 * blur))
                .contentShape(.rect).onTapGesture(perform: leave).accessibilityLabel("Close").accessibilityAddTraits(.isButton)
            if card { summary.transition(.asymmetric(insertion: .scale(scale: 1.10).combined(with: .opacity).combined(with: .modifier(active: Soft(r: 14), identity: Soft(r: 0))), removal: .opacity)) }
        }
        .frame(width: full.width, height: full.height)
        .task {
            withAnimation(.easeInOut(duration: 0.55)) { blur = 1 }
            try? await Task.sleep(for: .seconds(0.36))
            withAnimation(.spring(duration: 0.55, bounce: 0.18)) { card = true }
        }
        .task(id: fold.article != nil) {
            guard let a = fold.article else { return }
            guard a.readable else { text = "- There isn't enough writing on this page to sum up."; writing = false; return }
            for await s in Writer.gist(a) { withAnimation(.easeOut(duration: 0.25)) { text = s } }
            writing = false
        }
    }
    private struct Soft: ViewModifier { var r: CGFloat; func body(content: Content) -> some View { content.blur(radius: r) } }

    private func leave() {
        Sounds.shared.page()
        withAnimation(.easeOut(duration: 0.18)) { card = false }
        withAnimation(.easeInOut(duration: 0.34)) { blur = 0 } completion: { Browser.shared.fold = nil }
    }

    private var lines: [String] { text.split(separator: "\n").map { String($0).replacingOccurrences(of: #"^\s*[-•*]\s*"#, with: "", options: .regularExpression).replacingOccurrences(of: "**", with: "") }.filter { !$0.isEmpty } }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 18) {
            VStack(alignment: .leading, spacing: 5) {
                if let a = fold.article {
                    Text(a.title).font(.title(22)).lineLimit(3).fixedSize(horizontal: false, vertical: true)
                    Text(a.readable ? "\(a.site) · \(a.minutes) minute read" : a.site).font(.plain(14.5)).foregroundStyle(pane.quiet)
                }
            }
            if lines.isEmpty { Shimmer(pane: pane).frame(height: 84) }
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { i, l in
                        HStack(alignment: .firstTextBaseline, spacing: 12) {
                            Circle().fill(Spectrum.colors[(i * 2 + 4) % 7]).frame(width: 7, height: 7).offset(y: -2)
                            Text(l).font(.plain(17)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                        }
                        .transition(.opacity)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize).frame(maxHeight: lines.isEmpty ? 0 : max(300, full.height - 420)).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 6) {
                Button("Read it all") { if let a = fold.article { Browser.shared.fold = nil; Sounds.shared.page(); Browser.shared.panel = .reader(a) } }
                    .font(.plain(16.5, .semibold)).foregroundStyle(pane.onSpot).padding(.horizontal, 24).frame(height: 48).background(pane.spot, in: .capsule).buttonStyle(Squeeze()).disabled(fold.article?.readable != true).opacity(fold.article?.readable == true ? 1 : 0.4)
                Spacer()
                Button { UIPasteboard.general.string = lines.map { "• " + $0 }.joined(separator: "\n"); Sounds.shared.stamp(); Browser.shared.toast = Toast(text: "Summary copied", icon: "doc.on.doc") } label: { Image(systemName: "doc.on.doc").font(.system(size: 18, weight: .medium)).foregroundStyle(pane.quiet).frame(width: 48, height: 48).contentShape(.rect) }.accessibilityLabel("Copy summary").disabled(writing)
                Button(action: leave) { Image(systemName: "xmark").font(.system(size: 18, weight: .medium)).foregroundStyle(pane.quiet).frame(width: 48, height: 48).contentShape(.rect) }.accessibilityLabel("Close summary")
            }
        }
        .foregroundStyle(pane.words)
        .padding(24).frame(maxWidth: min(full.width - 28, 480))
        .glassEffect(.regular.tint(pane.ground.opacity(0.58)), in: .rect(cornerRadius: 36, style: .continuous))
        .accessibilityIdentifier("summary")
    }
}
