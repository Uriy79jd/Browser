import SwiftUI

/// A new tab: a label pasted onto marbled paper, and your favourite sites as stamps.
struct HomeView: View {
    var paper: Paper
    var safe: UIEdgeInsets
    var isPrivate: Bool
    @State private var library = Library.shared
    @State private var on = false
    @Environment(\.verticalSizeClass) private var tall

    var body: some View {
        let flat = tall == .compact, lay = flat ? AnyLayout(HStackLayout(alignment: .center, spacing: 26)) : AnyLayout(VStackLayout(spacing: 34))
        lay {
            label.arrive(0, on)
            if !isPrivate, !library.stamps.isEmpty { stamps }
            if !flat { Spacer(minLength: 0) }
        }
        .padding(.top, flat ? 14 : safe.top + 36).padding(.bottom, flat ? 70 : 0).frame(maxWidth: flat ? 760 : 440)
        .onAppear { on = true }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var label: some View {
        VStack(spacing: 7) {
            if isPrivate {
                Text("Private").font(.title(40)).tracking(paper.face.tight)
                Rectangle().fill(paper.line).frame(width: 64, height: 1).padding(.vertical, 5)
                Text("Nothing on this sheet is kept.\nCookies and history go when you close it.").font(.body(15)).foregroundStyle(paper.quiet).multilineTextAlignment(.center)
            } else {
                Text(Date.now.formatted(.dateTime.weekday(.wide))).font(.title(40)).tracking(paper.face.tight)
                Text(Date.now.formatted(.dateTime.day().month(.wide))).font(.slant(18)).foregroundStyle(paper.quiet)
                if library.stopped > 0 {
                    Rectangle().fill(paper.line).frame(width: 64, height: 1).padding(.vertical, 5)
                    Text("^[\(library.stopped) tracker](inflect: true) and adverts kept away").font(.body(14)).foregroundStyle(paper.quiet)
                }
            }
        }
        .multilineTextAlignment(.center)
        .foregroundStyle(paper.words)
        .padding(.horizontal, 34).padding(.vertical, 26)
        .frame(minWidth: 250)
        .onSheet(paper, seed: 11, rough: 2.8, lift: 14)
        .rotationEffect(.degrees(-1.1))
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }

    private var stamps: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 16) {
            ForEach(Array(library.stamps.prefix(8).enumerated()), id: \.element.id) { i, m in
                Button { Browser.shared.go(m.url) } label: { StampView(mark: m, paper: paper, seed: i) }
                    .buttonStyle(Squeeze(amount: 0.90))
                    .arrive(i + 1, on)
                    .contextMenu {
                        Button("Open in new tab", systemImage: "plus.square.on.square") { Browser.shared.insert(Tab(url: m.url), after: nil, show: true) }
                        Button("Open in private tab", systemImage: "eye.slash") { Browser.shared.insert(Tab(url: m.url, isPrivate: true), after: nil, show: true) }
                        if i > 0 { Button("Move to the front", systemImage: "arrow.left.to.line") { withAnimation(.spring) { library.stamps.remove(at: i); library.stamps.insert(m, at: 0) } } }
                        Button("Peel off", systemImage: "trash", role: .destructive) { withAnimation(.spring) { library.stamps.removeAll { $0.id == m.id } }; Sounds.shared.tear() }
                    }
            }
        }
        .padding(.horizontal, 22)
    }
}

struct StampView: View {
    var mark: Mark
    var paper: Paper
    var seed: Int
    var body: some View {
        var c = Chance(seed * 7 + 3)
        let turn = c.next(-2.4, 2.4), face = paper.dark ? UInt32(0xF4EFE4) : paper.inks[0].brightness < 0.75 ? 0xFBF6EA : 0xFFFFFF
        return VStack(spacing: 7) {
            SiteIcon(url: mark.url, size: 34)
            Text(mark.title).font(.system(size: 10.5, weight: .semibold, design: .serif)).foregroundStyle(Color(hex: 0x23262E)).lineLimit(1).minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 7).frame(maxWidth: .infinity).frame(height: 84)
        .overlay { RoundedRectangle(cornerRadius: 1.5).strokeBorder(Color(hex: 0x23262E).opacity(0.16), lineWidth: 0.8).padding(6) }
        .background {
            Sheet(color: Color(hex: face)).clipShape(StampEdge())
                .shadow(color: .black.opacity(0.28), radius: 1.2, y: 0.8).shadow(color: .black.opacity(0.18), radius: 7, y: 5)
        }
        .rotationEffect(.degrees(turn))
        .accessibilityElement(children: .ignore).accessibilityLabel(mark.title).accessibilityAddTraits(.isButton)
    }
}
