import SwiftUI

/// The theme, the loading animations, Marvin and the sounds.
struct CustomizeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var style = Style.shared
    @State private var twin = { let m = Marvin(); m.dozes = false; return m }()
    @State private var icon = UIApplication.shared.alternateIconName ?? "AppIcon"
    @State private var place = Place.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    sky
                    loading
                    marvin
                    part("Lettering") {
                        HStack(spacing: 10) {
                            ForEach(Lettering.allCases) { l in
                                pick(style.lettering == l) { style.lettering = l } label: { VStack(spacing: 4) { Text("Ag").font(.system(size: 28, weight: .semibold, design: l.design)); Text(l.name).label(13, .medium) }.frame(maxWidth: .infinity).frame(height: 84) }
                            }
                        }
                    }
                    sound
                    part("App icon") {
                        HStack(spacing: 14) {
                            ForEach(["AppIcon", "Night", "Blush", "Ink"], id: \.self) { n in
                                Button {
                                    Sounds.shared.keep(); Haptics.shared.double(); icon = n
                                    UIApplication.shared.setAlternateIconName(n == "AppIcon" ? nil : n)
                                } label: {
                                    Image("Icon" + n).resizable().scaledToFit().clipShape(.rect(cornerRadius: 17, style: .continuous))
                                        .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(style.accent, lineWidth: icon == n ? 3 : 0).padding(-4) }.frame(maxWidth: 74)
                                }.buttonStyle(Press()).accessibilityLabel(n == "AppIcon" ? "Dawn icon" : "\(n) icon").accessibilityAddTraits(icon == n ? .isSelected : [])
                                if n != "Ink" { Spacer(minLength: 0) }
                            }
                        }.padding(.horizontal, 4)
                    }
                    part("New tab page") {
                        box {
                            HStack { Text("Your name").label(17); TextField("Not set", text: $style.person).label(17).multilineTextAlignment(.trailing).textContentType(.givenName).autocorrectionDisabled().submitLabel(.done) }.frame(minHeight: 50)
                            toggle("Show bookmarks", $style.showFavorites)
                            toggle("Open ready to type", $style.readyToType)
                        }
                    }
                }
                .padding(.horizontal, 20).padding(.vertical, 12)
            }
            .navigationTitle("Customize").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
        }
        .themeStage()
        .presentationDetents([.large]).presentationDragIndicator(.visible)
        .presentationBackgroundInteraction(.disabled)
    }

    // MARK: Theme

    private var sky: some View {
        part("Theme") {
            if style.hushed { Label("Private tabs are always grey. Your theme is back as soon as you leave.", systemImage: "sunglasses").label(15).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            Picker("How the theme is chosen", selection: Binding(get: { style.mode }, set: { m in
                Sounds.shared.toggle(true); Haptics.shared.tick()
                withAnimation(.spring(duration: 0.45)) { style.mode = m }
                if m == .day { Place.shared.ask() }
            })) { ForEach(SkyMode.allCases) { Text($0.name).tag($0) } }.pickerStyle(.segmented)
            Text(style.mode.line).label(15).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            switch style.mode {
            case .one: showcase(style.own, "Browse \(World.all.count) themes")
            case .appearance: HStack(spacing: 10) { showcase(.named(style.lightID), "Light"); showcase(.named(style.darkID), "Dark") }
            case .day:
                HStack(spacing: 8) {
                    ForEach([("dawn", "Sunrise"), ("day", "Day"), ("dusk", "Sunset"), ("night", "Night")], id: \.0) { id, name in
                        VStack(spacing: 7) {
                            Image("world-" + id).resizable().scaledToFill().frame(height: 96).frame(maxWidth: .infinity).clipShape(.rect(cornerRadius: 18, style: .continuous))
                                .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(style.accent, lineWidth: style.own.id == id ? 3 : 0) }
                            Text(name).label(13, .medium)
                        }.accessibilityElement(children: .combine).accessibilityAddTraits(style.own.id == id ? .isSelected : [])
                    }
                }
                if place.refused {
                    HStack { Text("Without your location, this goes by the clock.").label(14).foregroundStyle(.secondary); Spacer(); Button("Allow") { if let u = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(u) } }.label(15, .semibold) }
                }
            }
            slider("Movement", "wind", $style.motion)
        }
    }
    /// The way into the theme store, showing what is on.
    private func showcase(_ w: World, _ title: String) -> some View {
        NavigationLink { ThemeShelves() } label: {
            Color.clear.frame(height: 168).overlay { WorldPicture(world: w, tall: true) }.clipped()
                .overlay(alignment: .bottomLeading) {
                    HStack(alignment: .bottom) {
                        VStack(alignment: .leading, spacing: 2) { Text(w.name).display(24, .bold).lineLimit(1); Text(title).label(14, .medium).opacity(0.9) }
                        Spacer(minLength: 0); Image(systemName: "chevron.right").font(.system(size: 15, weight: .bold)).frame(width: 34, height: 34).background(.white.opacity(0.24), in: .circle)
                    }.foregroundStyle(.white).padding(14).padding(.top, 44).background { LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .top, endPoint: .bottom) }
                }
                .clipShape(.rect(cornerRadius: 26, style: .continuous))
        }.buttonStyle(Press()).accessibilityLabel("\(w.name). \(title)").accessibilityIdentifier("themes")
    }

    // MARK: Loading

    private var loading: some View {
        part("Loading animation") {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 12) {
                    ForEach(VeilStyle.allCases) { v in
                        Button { style.veil = v; style.veilOn = true; style.veilMix = false; Sounds.shared.depart(); Haptics.shared.double() } label: {
                            VStack(spacing: 8) {
                                ZStack { Color(uiColor: .systemBackground); VeilView(world: style.world, style: v, tint: style.light, loops: true) }
                                    .frame(width: 104, height: 168).clipShape(.rect(cornerRadius: 22, style: .continuous))
                                    .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(style.accent, lineWidth: style.veil == v && style.veilOn && !style.veilMix ? 3.5 : 0) }
                                Text(v.name).label(15, .medium)
                            }
                        }.buttonStyle(Press()).accessibilityLabel(v.name).accessibilityAddTraits(style.veil == v ? .isSelected : [])
                    }
                }.padding(.horizontal, 20).frame(height: 202)
            }.scrollIndicators(.hidden).padding(.horizontal, -20)
            HStack(spacing: 0) {
                ForEach(Array(Style.glows.enumerated()), id: \.offset) { i, g in
                    Button { style.glow = i; Sounds.shared.pluck(0.5 + Double(i) * 0.06) } label: {
                        ZStack { if i == 0 { Image(systemName: "circle.lefthalf.filled").font(.system(size: 17, weight: .medium)).frame(width: 34, height: 34).background(.quaternary, in: .circle) } else { Circle().fill(Color(g)).frame(width: 34, height: 34) } }
                            .overlay { Circle().strokeBorder(style.accent, lineWidth: style.glow == i ? 3 : 0).padding(-6) }.frame(maxWidth: .infinity).frame(height: 52).contentShape(.rect)
                    }.buttonStyle(Press()).accessibilityLabel(i == 0 ? "Loading color from the theme" : "Loading color \(i)").accessibilityAddTraits(style.glow == i ? .isSelected : [])
                }
            }
            box {
                toggle("Play when opening a page", $style.veilOn)
                if style.veilOn { toggle("A different one each time", $style.veilMix) }
                if style.veilOn { toggle("Also when following links", $style.veilLinks) }
            }
        }
    }

    // MARK: Marvin

    private var marvin: some View {
        part(style.marvin) {
            box {
                Toggle(isOn: Binding(get: { style.here }, set: { v in withAnimation(.spring(duration: 0.4)) { style.here = v }; if v { style.hubAsk = true }; Sounds.shared.toggle(v); Haptics.shared.double() })) {
                    VStack(alignment: .leading, spacing: 2) { Text("\(style.marvin) and AI").label(17, .medium); Text(style.here ? "He helps on pages, answers questions and finds themes." : "Everything AI is off, and he won't show up anywhere.").label(14).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }.padding(.vertical, 8)
                }.tint(style.accent).accessibilityIdentifier("here")
            }
            if style.here {
                NavigationLink { BrainView() } label: {
                    HStack(spacing: 13) {
                        Image(systemName: style.brain.icon).font(.system(size: 18, weight: .semibold)).foregroundStyle(style.onAccent).frame(width: 42, height: 42).background(style.accent, in: .rect(cornerRadius: 13, style: .continuous))
                        VStack(alignment: .leading, spacing: 1) { Text("Brain").label(17, .medium); Text(style.brain == .phone ? "Connect one to make him much smarter" : "Thinking with \(style.brain.name)").label(14).foregroundStyle(.secondary) }
                        Spacer(minLength: 0); Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(.tertiary)
                    }.padding(12).background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 22, style: .continuous)).contentShape(.rect)
                }.buttonStyle(Press()).accessibilityIdentifier("brain")
                about
            }
        }
    }
    @ViewBuilder private var about: some View {
            MarvinView(brain: twin, color: style.chosen ?? Color(style.world.ink)).frame(width: 220, height: 220).frame(maxWidth: .infinity).contentShape(.rect)
                .onTapGesture { p in twin.poke(CGPoint(x: (p.x / 350) * 2 - 1, y: 1 - (p.y / 220) * 2)) }
                .accessibilityLabel(style.marvin).accessibilityAddTraits(.isButton)
                .background { GeometryReader { g in let h = g.size.width * 4 / 3; WorldPicture(world: style.own).frame(width: g.size.width, height: h).offset(y: 110 - h * 0.385) }.allowsHitTesting(false) }        // taller than what shows, so it must not catch touches meant for the switch above
                .clipShape(.rect(cornerRadius: 28, style: .continuous))
            slider("Line", "scribble.variable", Binding(get: { (style.line - 0.65) / 0.85 }, set: { style.line = 0.65 + $0 * 0.85 }))
            HStack(spacing: 0) {
                ForEach(Array(Style.marks.enumerated()), id: \.offset) { i, c in
                    Button { style.mark = i; Sounds.shared.pluck(0.35 + Double(i) * 0.09); twin.play(.spin) } label: {
                        ZStack {
                            if i == 0 { Image(systemName: "circle.lefthalf.filled").font(.system(size: 18, weight: .medium)).frame(width: 36, height: 36).background(.quaternary, in: .circle) } else { Circle().fill(Color(c)).frame(width: 36, height: 36) }
                        }
                        .overlay { Circle().strokeBorder(style.accent, lineWidth: style.mark == i ? 3 : 0).padding(-6) }.frame(maxWidth: .infinity).frame(height: 54).contentShape(.rect)
                    }.buttonStyle(Press()).accessibilityLabel(i == 0 ? "Match the theme" : "Color \(i)").accessibilityAddTraits(style.mark == i ? .isSelected : [])
                }
            }
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(Extra.allCases) { o in
                        Button { style.extra = o; Sounds.shared.keep(); twin.play(o == .none ? .hop : .cheer) } label: {
                            Text(o.name).label(15, .semibold).foregroundStyle(style.extra == o ? AnyShapeStyle(style.onAccent) : AnyShapeStyle(.primary)).padding(.horizontal, 17).frame(height: 44)
                                .background(style.extra == o ? AnyShapeStyle(style.accent) : AnyShapeStyle(.quaternary.opacity(0.7)), in: .capsule).contentShape(.capsule)
                        }.buttonStyle(Press()).accessibilityAddTraits(style.extra == o ? .isSelected : [])
                    }
                }.padding(.horizontal, 20)
            }.scrollIndicators(.hidden).padding(.horizontal, -20)
            box {
                HStack { Text("Name").label(17); TextField("Marvin", text: $style.marvin).label(17).multilineTextAlignment(.trailing).submitLabel(.done).onSubmit { if style.marvin.trimmingCharacters(in: .whitespaces).isEmpty { style.marvin = "Marvin" }; twin.play(.wave) } }.frame(minHeight: 50)
                toggle("Sits in the bar on websites", $style.marvinOnPages)
                toggle("Answers questions in the panel", $style.hubAsk)
                if style.hubAsk { toggle("Looks things up when a page doesn't say", $style.lookups) }
                toggle("Offers help when he spots something", $style.marvinOffers)
                toggle("Soft notes when you tap him", $style.marvinSounds)
            }
            if !style.notes.isEmpty {
                Text("What he remembers").label(14, .semibold).foregroundStyle(.secondary)
                box {
                    ForEach(style.notes, id: \.self) { n in
                        HStack { Text(n).label(16).fixedSize(horizontal: false, vertical: true); Spacer(minLength: 8); Button("Forget", systemImage: "xmark.circle.fill") { withAnimation(.spring) { style.notes.removeAll { $0 == n } }; Haptics.shared.tick() }.labelStyle(.iconOnly).foregroundStyle(.secondary).font(.system(size: 20)) }.frame(minHeight: 48)
                    }
                }
            }
    }

    // MARK: Sound

    private var sound: some View {
        part("Sound and touch") {
            box {
                toggle("Sounds", $style.sounds)
                if style.sounds {
                    HStack { Text("Instrument").label(17); Spacer(); Picker("Instrument", selection: Binding(get: { style.glassy }, set: { style.glassy = $0; Sounds.shared.phrase([5, 7, 9, 12], volume: 0.4) })) { Text("Harp").tag(false); Text("Glass").tag(true) }.pickerStyle(.segmented).frame(width: 150) }.frame(minHeight: 50)
                    toggle("Notes while typing", $style.typing)
                    slider("Volume", "speaker.wave.2", Binding(get: { style.volume }, set: { style.volume = $0; Sounds.shared.pluck($0, volume: 0.4) }))
                }
                toggle("Vibration", $style.haptics)
            }
            Text("Sounds follow the silent switch and play alongside your music.").label(14).foregroundStyle(.secondary)
        }
    }

    // MARK: Pieces

    private func part<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 13) { Text(title).display(24, .semibold).accessibilityAddTraits(.isHeader); content() }
    }
    private func box<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(spacing: 2) { content() }.padding(.horizontal, 16).padding(.vertical, 4).background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 22, style: .continuous))
    }
    private func toggle(_ title: String, _ value: Binding<Bool>) -> some View {
        Toggle(isOn: Binding(get: { value.wrappedValue }, set: { v in withAnimation(.spring(duration: 0.35)) { value.wrappedValue = v }; Sounds.shared.toggle(v); Haptics.shared.tick() })) { Text(title).label(17) }.tint(style.accent).frame(minHeight: 50)
    }
    private func slider(_ title: String, _ icon: String, _ value: Binding<Double>) -> some View {
        HStack(spacing: 14) { Label(title, systemImage: icon).label(16).fixedSize(); Slider(value: value, in: 0...1).tint(style.accent).accessibilityLabel(title) }.frame(minHeight: 46)
    }
    private func pick<L: View>(_ on: Bool, _ action: @escaping () -> Void, @ViewBuilder label: () -> L) -> some View {
        Button { Sounds.shared.keep(); Haptics.shared.tick(); action() } label: { label().background(.quaternary.opacity(0.6), in: .rect(cornerRadius: 20, style: .continuous)).overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(style.accent, lineWidth: on ? 3 : 0) }.contentShape(.rect) }
            .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// How browsing works.
struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var style = Style.shared
    @State private var shield = Shield.shared
    @State private var asking = false

    var body: some View {
        NavigationStack {
            Form {
                Section { NavigationLink { PanelEditor() } label: { Label("Panel and quick actions", systemImage: "square.grid.2x2") } } footer: { Text("Choose the buttons in the panel, their order, and whether \(style.marvin) is there to ask.") }
                Section("Search") {
                    Picker("Search with", selection: $style.engine) { ForEach(Engine.allCases) { Text($0.name).tag($0) } }
                    Toggle("Suggestions as you type", isOn: $style.suggestions)
                }
                Section {
                    Toggle("Block ads and trackers", isOn: Binding(get: { style.shields }, set: { style.shields = $0; Browser.shared.applyShields(); Sounds.shared.toggle($0) }))
                    if style.shields {
                        Toggle("Hide cookie banners", isOn: Binding(get: { style.cookies }, set: { style.cookies = $0; Browser.shared.applyShields() }))
                        LabeledContent("Rules", value: shield.rules.formatted())
                        Button { Task { await shield.update() } } label: {
                            HStack { Text(shield.busy ? "Updating…" : "Update lists"); Spacer(); if shield.busy { ProgressView() } else if let d = shield.updated { Text(d.formatted(.relative(presentation: .named))).foregroundStyle(.secondary) } }
                        }.disabled(shield.busy)
                    }
                    Toggle("Ask sites not to sell my data", isOn: $style.privacySignal)
                } header: { Text("Protection") } footer: {
                    Text(shield.trouble ? "The lists couldn't be updated just now. The built-in list is still working." : "Uses the EasyList and EasyPrivacy lists, refreshed every week. To allow ads on one site, open the menu there.")
                }
                Section("Pages") {
                    Toggle("Darken bright websites", isOn: Binding(get: { style.darkPages }, set: { v in
                        style.darkPages = v
                        for t in Browser.shared.tabs { Task { _ = try? await t.web?.evaluateJavaScript(v ? Scripts.dark : Scripts.undark, in: nil, contentWorld: Scripts.world) } }
                    }))
                    Picker("Put away unused tabs", selection: $style.archiveDays) { Text("After a week").tag(7); Text("After a month").tag(30); Text("Never").tag(0) }
                }
                Section("Privacy") {
                    Toggle("Lock private tabs", isOn: $style.lockPrivate)
                    Button("Clear cookies and site data", role: .destructive) { asking = true }
                }
                Section {
                    Toggle("\(style.marvin) and AI", isOn: Binding(get: { style.here }, set: { v in style.here = v; if v { style.hubAsk = true }; Sounds.shared.toggle(v) })).accessibilityIdentifier("here-settings")
                    if style.here { NavigationLink { BrainView() } label: { LabeledContent("Brain", value: style.brain != .phone ? style.brain.name : Mind.clever ? "Apple Intelligence" : "Page search") } }
                } header: { Text(style.marvin) } footer: { Text(!style.here ? "Everything AI is off, and he won't show up anywhere." : style.brain != .phone ? "\(style.marvin) thinks with \(style.brain.name). What you ask him goes to \(style.brain.maker)." : Mind.why) }
                Section { LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"); Link("Filter lists by the EasyList authors", destination: URL(string: "https://easylist.to")!) } header: { Text("About Wisp") }
            }
            .environment(\.openURL, OpenURLAction { u in dismiss(); Browser.shared.insert(WebTab(), after: nil, show: true); Browser.shared.go(u); return .handled })
            .navigationTitle("Settings").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close", systemImage: "xmark") { dismiss() } } }
        }
        .confirmationDialog("Clear cookies and site data?", isPresented: $asking, titleVisibility: .visible) {
            Button("Clear", role: .destructive) { Task { await Browser.shared.clearSiteData(); Sounds.shared.sweep(); Haptics.shared.arrive() } }
        } message: { Text("You'll be signed out of most websites.") }
        .presentationDragIndicator(.visible)
    }
}
