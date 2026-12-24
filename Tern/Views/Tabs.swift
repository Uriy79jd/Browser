import SwiftUI

struct TabsGrid: View {
    @Environment(Browser.self) private var browser
    @Binding var frames: [UUID: CGRect]

    var body: some View {
        if browser.needsUnlock {
            VStack(spacing: 16) {
                Text("Private tabs are locked").font(.wide(.title2))
                Button("Unlock") { Task { await browser.unlock() } }.buttonStyle(Solid())
            }
            .padding(28).ternGlass(RoundedRectangle(cornerRadius: 34, style: .continuous))
        } else {
            ScrollViewReader { reader in
                ScrollView {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150, maximum: 240), spacing: 14)], spacing: 16) {
                        ForEach(browser.visibleTabs) { tab in
                            TabCard(tab: tab, isCurrent: tab.id == browser.currentID)
                                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { frames[tab.id] = CGRect(x: $0.minX, y: $0.minY, width: $0.width, height: $0.height - TabCard.foot) }
                                .id(tab.id)
                                .transition(.scale(scale: 0.86).combined(with: .opacity))
                        }
                    }
                    .padding(.horizontal, 16).padding(.top, 12).padding(.bottom, 90)
                }
                .scrollIndicators(.hidden)
                .onAppear { if let id = browser.currentID { reader.scrollTo(id, anchor: .center) } }
            }
            .overlay {
                if browser.visibleTabs.isEmpty {
                    VStack(spacing: 6) {
                        Text(browser.isPrivate ? "Private tabs" : "No open tabs").font(.wide(.title3))
                        Text(browser.isPrivate ? "Nothing you open here is saved to history, and it's all forgotten when you close it." : "Tap + to look something up.").font(.subheadline).multilineTextAlignment(.center).opacity(0.75)
                    }
                    .padding(24).ternGlass(RoundedRectangle(cornerRadius: 28, style: .continuous)).padding(.horizontal, 40)
                }
            }
        }
    }
}

struct TabCard: View {
    static let foot: CGFloat = 44
    @Environment(Browser.self) private var browser
    @Environment(\.look) private var look
    let tab: Tab
    let isCurrent: Bool

    var body: some View {
        Button { browser.select(tab); browser.rest() } label: {
            VStack(spacing: 0) {
                TabPicture(tab: tab)
                    .frame(maxWidth: .infinity).aspectRatio(0.82, contentMode: .fit)
                    .clipShape(.rect(topLeadingRadius: 20, topTrailingRadius: 20, style: .continuous))
                HStack(spacing: 8) {
                    if tab.brief == nil { SiteIcon(host: tab.host, side: 20) } else { Image(systemName: "text.alignleft").font(.footnote.weight(.bold)).foregroundStyle(look.accent) }
                    Text(tab.name).font(.footnote.weight(.semibold)).lineLimit(1).foregroundStyle(look.ink)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 12).frame(height: Self.foot)
            }
            .background(look.night ? AnyShapeStyle(look.card) : AnyShapeStyle(.white), in: .rect(cornerRadius: 20, style: .continuous))
            .overlay { if isCurrent { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(look.accent, lineWidth: 3) } }
            .shadow(color: .black.opacity(0.18), radius: 10, y: 5)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .topTrailing) {
            Button { browser.close(tab, telling: true) } label: {
                Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(.primary).frame(width: 30, height: 30).ternGlass(Circle()).frame(width: 44, height: 44).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityLabel("Close \(tab.name)")
        }
        .contextMenu {
            if let url = tab.url, tab.brief == nil {
                ShareLink(item: url)
                Button("Copy Address", systemImage: "doc.on.doc") { UIPasteboard.general.url = url }
            }
            Button("Close Tab", systemImage: "xmark", role: .destructive) { browser.close(tab, telling: true) }
        }
        .accessibilityElement(children: .contain).accessibilityIdentifier("card")
    }
}

/// The last picture of a tab, or a calm stand-in with its name.
struct TabPicture: View {
    @Environment(\.look) private var look
    let tab: Tab
    @State private var image: UIImage?

    var body: some View {
        look.paper.overlay(alignment: image == nil && tab.brief == nil ? .center : .top) {
            if let brief = tab.brief {
                VStack(alignment: .leading, spacing: 6) {
                    Text(brief.question).font(.wide(.footnote)).foregroundStyle(look.ink).lineLimit(3)
                    Text(brief.written.lead).font(.caption2).foregroundStyle(look.faint).lineLimit(9)
                }
                .frame(maxWidth: .infinity, alignment: .leading).padding(14).padding(.top, 12)
            } else if let image {
                Image(uiImage: image).resizable().scaledToFill().frame(maxWidth: .infinity, alignment: .top)
            } else {
                VStack(spacing: 10) {
                    SiteIcon(host: tab.host, side: 44)
                    Text(tab.host).font(.caption.weight(.semibold)).foregroundStyle(look.faint).lineLimit(1)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity).padding(.horizontal, 10)
            }
        }
        .clipped()
        .task(id: "\(tab.id)\(tab.pictureTaken)") { image = await Pictures.shared.get(tab.pictureKey) }
    }
}
