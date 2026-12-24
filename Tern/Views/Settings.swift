import SwiftUI

struct SettingsView: View {
    @Environment(Browser.self) private var browser
    @Environment(Prefs.self) private var prefs
    @Environment(\.look) private var look
    @Environment(\.dismiss) private var dismiss
    @State private var clearing = false

    var body: some View {
        @Bindable var prefs = prefs
        NavigationStack {
            Form {
                Section {
                    BirdPicker().listRowInsets(EdgeInsets()).listRowBackground(Color.clear).listRowSeparator(.hidden)
                } header: { Text("Theme") }

                Section {
                    Picker("Day and night", selection: $prefs.mode) { ForEach(Prefs.Mode.allCases) { Text($0.name).tag($0) } }.listRowBackground(look.card)
                    Picker("Glass", selection: $prefs.glass) { ForEach(GlassKind.allCases) { Text($0.name).tag($0) } }.listRowBackground(look.card)
                    Button("Use \(prefs.bird.name) as the app icon") { AppIcon.wear(prefs.bird) }.listRowBackground(look.card)
                }

                Section {
                    Picker("Search with", selection: $prefs.engine) { ForEach(SearchEngine.allCases) { Text($0.name).tag($0) } }
                    Toggle("Suggestions while typing", isOn: $prefs.suggestions)
                    Toggle("Open straight to search", isOn: $prefs.startWithSearch)
                    Toggle("Load likely pages early", isOn: $prefs.preload)
                } header: { Text("Search") } footer: { Text("What you type goes to \(prefs.engine.name) for suggestions, except in private tabs. Early loading only covers sites you visit often.") }
                    .listRowBackground(look.card)

                Section {
                    Toggle("Block ads and trackers", isOn: $prefs.blockAds)
                    Toggle("Hide cookie banners", isOn: $prefs.blockCookies)
                    if browser.engine.shield.working {
                        HStack { Text("Preparing the blocker"); Spacer(); ProgressView() }.foregroundStyle(look.faint)
                    }
                    ForEach(prefs.openSites.sorted(), id: \.self) { site in
                        HStack { Text(site); Spacer(); Button("Block again") { prefs.openSites.remove(site) }.buttonStyle(.borderless) }
                    }
                } header: { Text("Blocking") } footer: { Text("Changes apply to the next page you load.") }
                    .listRowBackground(look.card)

                Section {
                    Picker("Archive old tabs", selection: $prefs.tidy) { ForEach(Prefs.Tidy.allCases) { Text($0.name).tag($0) } }
                    Toggle("Lock private tabs", isOn: $prefs.lockPrivate)
                    Toggle("Touch feedback", isOn: $prefs.touch)
                } header: { Text("Tabs") } footer: { Text("Archived tabs stay in your library.") }
                    .listRowBackground(look.card)

                Section {
                    Button("Clear history and website data", role: .destructive) { clearing = true }
                } footer: {
                    Text("Tern \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""). Blocking uses the EasyList, EasyPrivacy and EasyList Cookie filters, by their authors (easylist.to).")
                }
                .listRowBackground(look.card)
            }
            .scrollContentBackground(.hidden).background(look.paper)
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Close", systemImage: "xmark") { dismiss() }.accessibilityIdentifier("close-settings") } }
            .confirmationDialog("Clear history and website data?", isPresented: $clearing, titleVisibility: .visible) {
                Button("Clear", role: .destructive) { Task { await browser.forgetEverything() } }
            } message: { Text("This signs you out of websites. Favorites and open tabs stay.") }
        }
        .preferredColorScheme(browser.isPrivate ? .dark : prefs.mode == .auto ? nil : prefs.mode == .night ? .dark : .light)
    }
}

/// Eight wings to choose from. Each one is drawn live, so what you see is the theme itself.
struct BirdPicker: View {
    @Environment(Prefs.self) private var prefs
    @Environment(\.look) private var look

    var body: some View {
        ScrollViewReader { reader in
            ScrollView(.horizontal) {
                HStack(spacing: 12) {
                    ForEach(Bird.all) { bird in
                        let on = bird == prefs.bird
                        Button { Touch.tick(); withAnimation(.glide) { prefs.bird = bird } } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                Plumage(bird: bird, night: look.night).frame(width: 118, height: 170)
                                    .clipShape(.rect(cornerRadius: 24, style: .continuous))
                                    .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(on ? look.accent : look.ink.opacity(0.12), lineWidth: on ? 3 : 1) }
                                Text(bird.name).font(.subheadline.weight(on ? .bold : .medium)).foregroundStyle(on ? look.accent : look.ink).padding(.leading, 6)
                            }
                        }
                        .buttonStyle(.plain).id(bird.id)
                        .accessibilityLabel("\(bird.name). \(bird.note)").accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 4).padding(.vertical, 6)
            }
            .scrollIndicators(.hidden).scrollClipDisabled()
            .onAppear { reader.scrollTo(prefs.bird.id, anchor: .center) }
        }
    }
}

@MainActor enum AppIcon {
    static func wear(_ bird: Bird) {
        let name = bird.id == "tern" ? nil : bird.name
        guard UIApplication.shared.supportsAlternateIcons, UIApplication.shared.alternateIconName != name else { return }
        UIApplication.shared.setAlternateIconName(name) { _ in }
    }
}

/// The first screen: pick a wing, start browsing.
struct Welcome: View {
    @Environment(Browser.self) private var browser
    @Environment(Prefs.self) private var prefs
    @Environment(\.colorScheme) private var scheme
    @State private var page: String? = "tern"

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView(.horizontal) {
                HStack(spacing: 0) {
                    ForEach(Bird.all) { bird in
                        WelcomeWing(bird: bird, night: scheme == .dark, open: page == bird.id).containerRelativeFrame(.horizontal).id(bird.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging).scrollPosition(id: $page).scrollIndicators(.hidden).ignoresSafeArea()
            .onChange(of: page) { if let page { Touch.tick(); prefs.bird = .named(page) } }

            VStack(spacing: 18) {
                HStack(spacing: 7) {
                    ForEach(Bird.all) { b in
                        let on = b.id == page
                        Capsule().fill(Look(bird: prefs.bird, night: scheme == .dark).ink.opacity(on ? 0.9 : 0.25)).frame(width: on ? 20 : 7, height: 7)
                    }
                }
                .animation(.glide, value: page).accessibilityHidden(true)
                Button {
                    withAnimation(.easeInOut(duration: 0.3)) { prefs.welcomed = true }
                    browser.startSearch()
                } label: { Text("Start browsing").font(.headline).frame(maxWidth: .infinity, minHeight: 56).contentShape(.capsule) }
                    .buttonStyle(.plain).ternGlass(Capsule(), press: true).accessibilityIdentifier("start")
            }
            .frame(maxWidth: 420).padding(.horizontal, 24).padding(.bottom, 14)
        }
        .onAppear { page = prefs.bird.id }
    }

    struct WelcomeWing: View {
        let bird: Bird, night: Bool, open: Bool
        @Environment(\.accessibilityReduceMotion) private var still
        var body: some View {
            let look = Look(bird: bird, night: night)
            ZStack(alignment: .bottomLeading) {
                Plumage(bird: bird, night: night, spread: open || still ? 1 : 0.5).animation(.unfold, value: open)
                VStack(alignment: .leading, spacing: 6) {
                    Text(bird.id == "tern" ? "Tern" : bird.name).font(.wide(.largeTitle, .heavy)).accessibilityAddTraits(.isHeader)
                    Text(bird.id == "tern" ? "A small, quick browser. Swipe to pick your colors." : bird.note).font(.title3)
                }
                .foregroundStyle(look.ink).padding(.horizontal, 28).padding(.bottom, 170)
            }
            .ignoresSafeArea()
        }
    }
}
