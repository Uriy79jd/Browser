import SwiftUI

/// A new tab: the day cast in glass, and your favourite sites as beads the light shines through.
struct HomeView: View {
    var pane: Pane
    var safe: UIEdgeInsets
    var full: CGSize
    var isPrivate: Bool
    @State private var library = Library.shared
    @State private var on = false

    /// Where the lettering lies. The wall draws it, so it can bend the light.
    static func lettering(_ full: CGSize, _ safe: UIEdgeInsets) -> (middle: CGPoint, room: CGSize) {
        if full.width > full.height, full.height < 500 { return (CGPoint(x: full.width * 0.27, y: full.height * 0.34), CGSize(width: full.width * 0.38, height: 78)) }
        let w = min(full.width - 48, 520)
        return (CGPoint(x: full.width / 2, y: safe.top + 84), CGSize(width: w, height: w > 420 ? 120 : 92))
    }

    var body: some View {
        let flat = full.width > full.height && full.height < 500
        Group {
            if flat {
                HStack(alignment: .top, spacing: 24) {
                    label.padding(.top, full.height * 0.34 + 34).frame(width: full.width * 0.42)
                    if !isPrivate, !library.stamps.isEmpty { beads.padding(.top, 34) }
                }
            } else {
                VStack(spacing: 0) {
                    label.padding(.top, safe.top + 84 + 52)
                    if !isPrivate, !library.stamps.isEmpty { beads.padding(.top, 48) }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: 520)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .onAppear { on = true }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }

    private var label: some View {
        VStack(spacing: 5) {
            if isPrivate {
                Text("Nothing in this tab is kept. Cookies and history go when you close it.").font(.plain(16, .medium)).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 48)
            } else {
                Text(Date.now.formatted(.dateTime.day().month(.wide))).font(.plain(19, .semibold))
                if library.stopped > 0 { Text("^[\(library.stopped) tracker](inflect: true) and ads kept away").font(.plain(14.5, .medium)).foregroundStyle(pane.quiet) }
            }
        }
        .multilineTextAlignment(.center).foregroundStyle(pane.words)
        .shadow(color: pane.ground.opacity(0.9), radius: 6)
        .arrive(2, on)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(isPrivate ? "Private tab. Nothing in this tab is kept." : Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)) + ". \(library.stopped) trackers and ads kept away.")
    }

    private var beads: some View {
        GlassEffectContainer(spacing: 2) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 22) {
                ForEach(Array(library.stamps.prefix(8).enumerated()), id: \.element.id) { i, m in
                    Button { Browser.shared.go(m.url) } label: { BeadView(mark: m, pane: pane) }
                        .buttonStyle(Squeeze(amount: 0.92))
                        .contextMenu {
                            Button("Open in new tab", systemImage: "plus.square.on.square") { Browser.shared.insert(Tab(url: m.url), after: nil, show: true) }
                            Button("Open in private tab", systemImage: "eye.slash") { Browser.shared.insert(Tab(url: m.url, isPrivate: true), after: nil, show: true) }
                            if i > 0 { Button("Move to the front", systemImage: "arrow.left.to.line") { withAnimation(.spring) { library.stamps.remove(at: i); library.stamps.insert(m, at: 0) } } }
                            Button("Remove", systemImage: "trash", role: .destructive) { withAnimation(.spring) { library.stamps.removeAll { $0.id == m.id } }; Sounds.shared.tear() }
                        }
                        .arrive(i + 3, on)
                }
            }
            .padding(.horizontal, 18)
        }
    }
}

struct BeadView: View {
    var mark: Mark
    var pane: Pane
    var body: some View {
        VStack(spacing: 8) {
            SiteIcon(url: mark.url, size: 38).frame(width: 68, height: 68).contentShape(.rect(cornerRadius: 23))
                .glassEffect(.clear.interactive(), in: .rect(cornerRadius: 23, style: .continuous))
                .spills("bead-\(mark.id)", corner: 23)
            Text(mark.title).font(.plain(12, .semibold)).foregroundStyle(pane.words).lineLimit(1).minimumScaleFactor(0.8).shadow(color: pane.ground.opacity(0.9), radius: 4)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore).accessibilityLabel(mark.title).accessibilityAddTraits(.isButton)
    }
}
