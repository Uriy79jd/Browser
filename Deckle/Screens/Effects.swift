import SwiftUI

/// Screws a sheet of paper into a ball.
struct Crumple: ViewModifier, Animatable {
    var t: Double
    var seed: Double
    var animatableData: Double { get { t } set { t = newValue } }
    @Environment(\.accessibilityReduceMotion) private var reduce
    func body(content: Content) -> some View {
        content.layerEffect(ShaderLibrary.crumpleSheet(.boundingRect, .float(t), .float(seed)), maxSampleOffset: CGSize(width: 260, height: 260), isEnabled: t > 0.001 && !reduce)
            .opacity(reduce ? 1 - t : 1)
    }
}

/// Feeds a sheet through the blades.
struct Shredding: ViewModifier, Animatable {
    var t: Double
    var sheet: CGFloat
    var slot: CGFloat
    var animatableData: Double { get { t } set { t = newValue } }
    func body(content: Content) -> some View {
        content.layerEffect(ShaderLibrary.shredSheet(.boundingRect, .float(sheet), .float(slot), .float(t)), maxSampleOffset: CGSize(width: 60, height: 1400))
    }
}

/// Everything you had open goes through the shredder. The shredder is glass, so you can watch.
struct ShredView: View {
    var shred: Browser.Shred
    var paper: Paper
    var full: CGSize
    @State private var small = false
    @State private var t = 0.0
    @State private var stamped = false
    @State private var gone = false

    var body: some View {
        let w = min(full.width * 0.60, 380), h = w * shred.image.size.height / shred.image.size.width, slot = full.height * 0.50
        ZStack {
            Color.black.opacity(small && !gone ? 0.18 : 0)
            if t == 0 {
                Image(uiImage: shred.image).resizable()
                    .frame(width: small ? w : full.width, height: small ? h : full.height)
                    .clipShape(.rect(cornerRadius: small ? 3 : 0))
                    .shadow(color: .black.opacity(0.3), radius: 16, y: 8)
                    .position(x: full.width / 2, y: small ? slot - h / 2 : full.height / 2)
            } else {
                Image(uiImage: shred.image).resizable().frame(width: w, height: h)
                    .frame(width: w, height: full.height + 60, alignment: .top)
                    .modifier(Shredding(t: t, sheet: h, slot: slot))
                    .position(x: full.width / 2, y: (full.height + 60) / 2)
            }
            RoundedRectangle(cornerRadius: 3).fill(.black.opacity(0.45)).frame(width: w + 14, height: 5)
                .frame(width: w + 62, height: 46).glassEffect(.regular, in: .capsule)
                .position(x: full.width / 2, y: slot)
                .scaleEffect(small ? 1 : 0.7).opacity(small && !gone ? 1 : 0)
            if stamped {
                Text("SHREDDED").font(.system(size: 40, weight: .black, design: .serif)).tracking(3).foregroundStyle(paper.spot)
                    .padding(.horizontal, 20).padding(.vertical, 10).overlay { DeckleEdge(seed: 3, rough: 1.2).stroke(paper.spot, lineWidth: 4) }
                    .padding(26).onSheet(paper, seed: 8)
                    .rotationEffect(.degrees(-7)).position(x: full.width / 2, y: full.height * 0.40)
                    .opacity(gone ? 0 : 1)
                    .transition(.scale(scale: 1.9).combined(with: .opacity))
                    .accessibilityLabel("Everything is shredded")
            }
        }
        .frame(width: full.width, height: full.height).clipped().contentShape(.rect)
        .task {
            try? await Task.sleep(for: .seconds(0.05))
            withAnimation(.spring(duration: 0.55, bounce: 0.15)) { small = true }
            Sounds.shared.page()
            try? await Task.sleep(for: .seconds(0.62))
            Sounds.shared.shred(); Touch.shared.shred()
            t = 0.0001
            withAnimation(.linear(duration: 2.1)) { t = 1 }
            try? await Task.sleep(for: .seconds(1.85))
            withAnimation(.spring(duration: 0.26, bounce: 0.35)) { stamped = true }
            Sounds.shared.stamp(); Touch.shared.thud()
            try? await Task.sleep(for: .seconds(1.3))
            withAnimation(.easeOut(duration: 0.35)) { gone = true }
            try? await Task.sleep(for: .seconds(0.4))
            Browser.shared.shred = nil
        }
    }
}

/// Pinch a page and it folds in half; the gist is written on the back.
struct FoldView: View {
    var fold: Browser.Fold
    var paper: Paper
    var full: CGSize
    var safe: UIEdgeInsets
    @State private var lifted = false
    @State private var turn = 0.0
    @State private var card = false
    @State private var text = ""
    @State private var writing = true

    var body: some View {
        let w = full.width * 0.80, h = full.height * 0.72
        ZStack {
            Rectangle().fill(.ultraThinMaterial).opacity(lifted ? 1 : 0).overlay(Color.black.opacity(lifted ? 0.12 : 0)).contentShape(.rect).onTapGesture(perform: leave).accessibilityLabel("Close").accessibilityAddTraits(.isButton)
            if !card {
                VStack(spacing: 0) {
                    half(.top, w, h)
                    ZStack {
                        if turn < 90 { half(.bottom, w, h) }
                        else { Sheet(color: paper.sheet, dark: paper.dark).frame(width: w, height: h / 2).rotation3DEffect(.degrees(180), axis: (1, 0, 0)) }
                    }
                    .overlay(Color.black.opacity(turn < 90 ? turn / 260 : (180 - turn) / 500))
                    .rotation3DEffect(.degrees(turn), axis: (1, 0, 0), anchor: .top, perspective: 0.55)
                    .zIndex(1)
                }
                .shadow(color: .black.opacity(0.3), radius: 18, y: 12)
                .scaleEffect(lifted ? 1 : full.width / w)
                .offset(y: turn > 90 ? h / 4 * (turn - 90) / 90 : 0)
                .transition(.asymmetric(insertion: .identity, removal: .scale(scale: 0.94).combined(with: .opacity).animation(.easeOut(duration: 0.2).delay(0.12))))
            } else { summary.zIndex(2).transition(.asymmetric(insertion: .scale(scale: 0.84).combined(with: .opacity.animation(.easeOut(duration: 0.12))), removal: .opacity)) }
        }
        .frame(width: full.width, height: full.height)
        .task {
            withAnimation(.spring(duration: 0.45, bounce: 0.15)) { lifted = true }
            try? await Task.sleep(for: .seconds(0.28))
            withAnimation(.easeInOut(duration: 0.55)) { turn = 180 }
            try? await Task.sleep(for: .seconds(0.62))
            withAnimation(.spring(duration: 0.4, bounce: 0.22)) { card = true }
        }
        .task(id: fold.article != nil) {
            guard let a = fold.article else { return }
            guard a.readable else { text = "- There isn't enough writing on this page to sum up."; writing = false; return }
            for await s in Writer.gist(a) { withAnimation(.easeOut(duration: 0.25)) { text = s } }
            writing = false
        }
    }
    private func half(_ side: VerticalAlignment, _ w: CGFloat, _ h: CGFloat) -> some View {
        Color.white.overlay(alignment: side == .top ? .top : .bottom) {
            if let i = fold.image { Image(uiImage: i).resizable().frame(width: w, height: w * i.size.height / i.size.width).frame(width: w, height: h, alignment: .top).clipped() }
        }
        .frame(width: w, height: h / 2).clipped()
    }
    private func leave() { Sounds.shared.page(); withAnimation(.easeOut(duration: 0.25)) { Browser.shared.fold = nil } }

    private var lines: [String] { text.split(separator: "\n").map { String($0).replacingOccurrences(of: #"^\s*[-•*]\s*"#, with: "", options: .regularExpression).replacingOccurrences(of: "**", with: "") }.filter { !$0.isEmpty } }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                if let a = fold.article {
                    Text(a.title).font(.title(23)).lineLimit(3)
                    Text(a.readable ? "\(a.site) · \(a.minutes) minute read" : a.site).font(.slant(15)).foregroundStyle(paper.quiet)
                }
            }
            Rectangle().fill(paper.line).frame(height: 1)
            if lines.isEmpty { Pen(paper: paper).frame(height: 90).transition(.identity) }
            ScrollView {
                VStack(alignment: .leading, spacing: 13) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { _, l in
                        HStack(alignment: .firstTextBaseline, spacing: 11) {
                            Circle().fill(paper.spot).frame(width: 7, height: 7).offset(y: -2)
                            Text(l).font(.body(17)).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                        }
                        .transition(.opacity)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize).frame(maxHeight: lines.isEmpty ? 0 : max(300, full.height - 420)).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 10) {
                Button("Read it all") { if let a = fold.article { Browser.shared.fold = nil; Sounds.shared.page(); Browser.shared.panel = .reader(a) } }.buttonStyle(InkButton(paper: paper)).disabled(fold.article?.readable != true)
                Spacer()
                Button { UIPasteboard.general.string = lines.map { "• " + $0 }.joined(separator: "\n"); Sounds.shared.stamp(); Browser.shared.toast = Toast(text: "Summary copied", icon: "doc.on.doc") } label: { Image(systemName: "doc.on.doc").font(.system(size: 18, weight: .medium)).foregroundStyle(paper.quiet).frame(width: 48, height: 48) }.accessibilityLabel("Copy summary").disabled(writing)
                Button(action: leave) { Image(systemName: "xmark").font(.system(size: 18, weight: .medium)).foregroundStyle(paper.quiet).frame(width: 48, height: 48) }.accessibilityLabel("Close summary")
            }
        }
        .foregroundStyle(paper.words)
        .padding(26).frame(maxWidth: min(full.width - 36, 480))
        .onSheet(paper, seed: 31, rough: 2.8, lift: 20)
        .rotationEffect(.degrees(-0.6))
        .accessibilityIdentifier("summary")
    }
}

/// A pen writing nothing in particular, for when words are on their way.
struct Pen: View {
    var paper: Paper
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 40, paused: reduce)) { tl in
            let t = reduce ? 1.2 : tl.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 2.6)
            Canvas { g, s in
                for row in 0..<3 {
                    let y = s.height * (CGFloat(row) + 0.55) / 3, w = s.width * [0.92, 0.78, 0.5][row]
                    let k = max(0, min(1, (t - Double(row) * 0.6) / 0.7)), fade = max(0, min(1, (2.6 - t) / 0.4))
                    var p = Path(), x = 0.0
                    p.move(to: CGPoint(x: 0, y: y))
                    while x < w * k { x += 2; let a = x * 0.42 + Double(row) * 2; p.addLine(to: CGPoint(x: x + sin(a * 0.9) * 2.4, y: y + sin(a) * 5.2 * (0.55 + 0.45 * sin(x * 0.071 + Double(row))))) }
                    g.stroke(p, with: .color(paper.words.opacity(0.55 * fade)), style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .accessibilityLabel("Writing")
    }
}
