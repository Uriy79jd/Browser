import SwiftUI
import FoundationModels

/// A change Marvin made for you, and the way back.
struct Change: Identifiable, Equatable {
    let id = UUID()
    var title: String, icon: String
    var back: @MainActor () -> Void
    static func == (a: Change, b: Change) -> Bool { a.id == b.id }
}

/// Everything about the app that Marvin can change when you ask, in your own words.
@MainActor
enum Control {
    struct Dial {
        var id: String, icon: String
        var on: String, off: String              // what he says afterwards
        var words: [String]                      // any of these in what you said means this one
        var get: () -> Bool, set: (Bool) -> Void
    }

    static var dials: [Dial] {
        let s = Style.shared, b = Browser.shared
        func dial(_ id: String, _ icon: String, _ on: String, _ off: String, _ words: [String], _ k: ReferenceWritableKeyPath<Style, Bool>, then: @escaping () -> Void = {}) -> Dial { Dial(id: id, icon: icon, on: on, off: off, words: words, get: { s[keyPath: k] }, set: { s[keyPath: k] = $0; then() }) }
        return [
            Dial(id: "dark websites", icon: "moon.circle", on: "Bright websites are dark now.", off: "Websites have their own colors again.",
                 words: ["darken website", "darken web", "darken page", "darken site", "darken the site", "darken the page", "darken every", "darken all", "websites dark", "sites dark", "pages dark", "website dark", "page dark", "dark website", "dark web page", "dark page", "dark mode website", "dark mode on website", "dark mode for website", "dark mode on page", "dark mode for page", "dark mode on site", "dark mode for site", "dark mode on every", "website darker", "websites darker", "sites darker", "pages darker", "page darker", "website too bright", "websites are too bright", "pages are too bright", "page is too bright", "site is too bright", "darkening website"],
                 get: { s.darkPages }, set: { v in QuickAction.dim(v) }),
            dial("ad blocking", "shield.lefthalf.filled", "Ads and trackers are blocked.", "Ad blocking is off everywhere.", ["ad block", "adblock", "block ad", "blocking ad", "ads and tracker", "block tracker", "tracker block", "shield"], \.shields, then: b.applyShields),
            dial("cookie banners", "hand.raised", "Cookie banners will stay out of your way.", "Cookie banners will show again.", ["cookie banner", "cookie popup", "cookie pop-up", "cookie notice", "cookie message"], \.cookies, then: b.applyShields),
            dial("sounds", "speaker.wave.2", "Sounds are on.", "It'll be quiet now.", ["app sound", "sounds", "sound effect", "sound on", "sound off", "the sound", "all sound", "noises"], \.sounds),
            dial("keyboard sounds", "keyboard", "Keys make a sound as you type.", "Typing is silent.", ["typing sound", "keyboard sound", "key sound", "keyboard click", "typing noise"], \.typing),
            dial("vibration", "iphone.radiowaves.left.and.right", "You'll feel little taps again.", "No more vibration.", ["haptic", "vibrat"], \.haptics),
            dial("loading animation", "sparkles", "Pages open with an animation.", "Pages open without the animation.", ["loading animation", "loading screen", "opening animation", "page animation"], \.veilOn),
            dial("loading mix", "shuffle", "You'll get a different animation each time.", "You'll get the same animation each time.", ["different animation", "random animation", "mix up the animation", "different loading"], \.veilMix),
            dial("suggestions", "text.magnifyingglass", "I'll suggest as you type.", "No more suggestions as you type.", ["suggestion", "autocomplete"], \.suggestions),
            dial("keyboard ready", "keyboard.chevron.compact.down", "New tabs open ready to type.", "New tabs open without the keyboard.", ["ready to type", "open the keyboard", "show the keyboard", "keyboard open", "keyboard to open", "keyboard when"], \.readyToType),
            dial("new tab bookmarks", "bookmark", "Your bookmarks are on the new tab page.", "The new tab page is clear.", ["bookmarks on the new tab", "bookmarks on new tab", "new tab bookmark", "favorites on the new tab", "home bookmark"], \.showFavorites),
            dial("lock private tabs", "faceid", "Private tabs are locked when you leave.", "Private tabs won't be locked.", ["lock private", "lock my private", "private tabs lock", "private tab lock", "locking private", "unlock private"], \.lockPrivate),
            dial("privacy signal", "hand.raised.slash", "Sites are asked not to sell your data.", "Sites won't be asked about your data.", ["sell my data", "selling my data", "privacy signal", "privacy control"], \.privacySignal),
            dial("offers", "bubble", "I'll speak up when I spot something useful.", "I'll wait until you ask.", ["offer help", "offering help", "your tips", "speak up", "interrupt", "popping up", "pop up with", "bother me"], \.marvinOffers),
            dial("lookups", "globe", "I'll look things up when a page doesn't say.", "I'll stick to the page.", ["look things up", "looking things up", "look stuff up", "search the web for answers", "web lookups"], \.lookups),
            dial("on pages", "face.smiling", "I'll sit in the bar while you browse.", "I'll stay out of the bar on websites.", ["in the bar", "on websites with", "sit on page", "marvin on page", "marvin on website"], \.marvinOnPages),
        ]
    }

    private static let no = ["turn off", "turning off", "switch off", "disable", "stop", "don't", "dont", "do not", "no more", "hide", "without", "get rid of", "remove", "not dark", "undarken", "quit", " off", "never", "unlock", "less of", "normal again", "back to normal"]
    private static let ask = ["what ", "what's ", "why ", "who ", "when ", "where ", "how does", "how did", "is it", "is there", "does ", "did ", "tell me about", "explain"]
    private static let numbers = ["a little": 0.25, "a bit": 0.25, "a lot": 0.6, "way ": 0.6, "much ": 0.6]

    /// Works out a change from what was said, or gives nil when it isn't about the app.
    static func read(_ text: String) -> Order? {
        let whole = tidy(text); guard whole.count > 3, !ask.contains(where: whole.hasPrefix) else { return nil }
        // "darken websites and turn off the sounds"
        let parts = whole.replacingOccurrences(of: " and then ", with: ",").replacingOccurrences(of: " and ", with: ",").replacingOccurrences(of: " then ", with: ",").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        let all = parts.count > 1 && parts.count < 6 ? parts.compactMap(single) : []
        guard all.count > 1, all.count == parts.count, Set(all.map(\.title)).count > 1 else { return single(whole) }
        return Order(title: "Make \(all.count) changes", icon: "slider.horizontal.3", stays: true, said: all.compactMap(\.said).joined(separator: " "), prepare: { let backs = all.map { $0.prepare?() }; return { for b in backs.reversed() { b?() } } }) { for o in all { o.run() } }
    }

    static func tidy(_ text: String) -> String {
        var s = " " + text.lowercased().replacingOccurrences(of: "’", with: "'").trimmingCharacters(in: CharacterSet(charactersIn: " .!?\n")) + " "
        let name = Style.shared.marvin.lowercased()
        for lead in [" hey " + name + ", ", " hey " + name + " ", " ok " + name + " ", " " + name + ", ", " " + name + " please ", " " + name + " can you "] where s.hasPrefix(lead) { s = " " + s.dropFirst(lead.count) }
        if s.hasSuffix(", " + name + " ") { s = String(s.dropLast(name.count + 3)) + " " }
        for w in [" hey ", " please ", " can you ", " could you ", " would you ", " will you ", " i want you to ", " i'd like you to ", " just ", " for me "] { s = s.replacingOccurrences(of: w, with: " ") }
        return s.trimmingCharacters(in: .whitespaces)
    }

    private static func single(_ s: String) -> Order? {
        let style = Style.shared, b = Browser.shared
        func make(_ title: String, _ icon: String, _ said: String, _ back: @escaping () -> Void, _ run: @escaping @MainActor () -> Void) -> Order { Order(title: title, icon: icon, stays: true, said: said, prepare: { back }, run: run) }
        func has(_ w: String...) -> Bool { w.contains { s.contains($0) } }
        let off = no.contains { (" " + s).contains($0) }

        // Himself
        if has("turn yourself off", "turn you off", "turn marvin off", "turn off marvin", "turn \(style.marvin.lowercased()) off", "turn off \(style.marvin.lowercased())", "turn off ai", "turn off all ai", "disable ai", "no ai", "go away for good") {
            return Order(title: "Turn \(style.marvin) and all AI off", icon: "power", run: { style.here = false; b.asking = false; b.toast = Toast("\(style.marvin) is off. Turn him on in Customize.", icon: "power") })
        }
        if has("turn marvin on", "turn marvin back on", "turn on marvin", "bring marvin back", "bring back marvin", "turn \(style.marvin.lowercased()) on", "turn \(style.marvin.lowercased()) back on", "turn on \(style.marvin.lowercased())", "turn ai on", "turn on ai") { return Order(title: "Turn \(style.marvin) back on", icon: "face.smiling", run: { style.here = true; style.hubAsk = true; Marvin.shared.play(.wave) }) }
        for lead in ["call me ", "my name is ", "change my name to "] where s.hasPrefix(lead) {
            let name = s.dropFirst(lead.count).split(separator: " ").prefix(3).map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " "), was = style.person
            if !name.isEmpty, name.count < 25 { return make("Call you \(name)", "person", "Got it, \(name).", { style.person = was }) { style.person = name } }
        }
        for lead in ["change your name to ", "your name is ", "call yourself ", "rename yourself ", "i'll call you ", "i will call you "] where s.hasPrefix(lead) {
            let name = s.dropFirst(lead.count).split(separator: " ").prefix(2).map { $0.prefix(1).uppercased() + $0.dropFirst() }.joined(separator: " "), was = style.marvin
            if !name.isEmpty, name.count < 17 { return make("Answer to \(name)", "face.smiling", "\(name) it is.", { style.marvin = was }) { style.marvin = name } }
        }
        let paints: [(String, Int)] = [("red", 1), ("orange", 2), ("yellow", 2), ("green", 3), ("blue", 4), ("purple", 5), ("violet", 5), ("pink", 6), ("normal color", 0), ("your own color", 0), ("the theme's color", 0)]
        if has("your color", "turn yourself", "make yourself", "be blue", "be red", "be green", "be pink", "be purple", "be orange", "marvin's color", "make marvin", "paint yourself"), let (word, i) = paints.first(where: { s.contains($0.0) }) {
            let was = style.mark; return make(i == 0 ? "Match the theme" : "Turn \(word)", "paintbrush.pointed", i == 0 ? "Back to matching your theme." : "How do I look?", { style.mark = was }) { style.mark = i }
        }

        // Light, dark and automatic
        if has("light and dark", "dark and light", "match my phone", "match the phone", "follow my phone", "change with my phone") { let was = style.mode; return make("Change with light and dark mode", "circle.lefthalf.filled", "Your theme now changes when your phone goes light or dark.", { style.mode = was }) { style.mode = .appearance } }
        if has("time of day", "follow the sun", "sunrise and sunset", "automatic theme", "theme automatic") { let was = style.mode; return make("Follow the time of day", "sun.horizon", "The sky will follow the sun where you are.", { style.mode = was }) { style.mode = .day; Place.shared.ask() } }

        // Search
        if has("search with", "search engine", "use google", "use duckduckgo", "use brave", "use bing", "use ecosia", "use startpage", "use kagi", "switch to google", "switch to duckduckgo", "switch to bing", "switch to ecosia"), let e = Engine.allCases.first(where: { s.contains($0.rawValue) || s.contains($0.name.lowercased()) || $0 == .duckduckgo && s.contains("duck") }) {
            let was = style.engine; return make("Search with \(e.name)", "magnifyingglass", "Searching with \(e.name) from now on.", { style.engine = was }) { style.engine = e }
        }
        // Loading animations by name
        if has("loading", "animation"), !off, let v = VeilStyle.allCases.first(where: { s.contains($0.name.lowercased()) }) {
            let was = (style.veil, style.veilOn, style.veilMix); return make("Load with \(v.name)", "sparkles", "Pages will open with \(v.name).", { (style.veil, style.veilOn, style.veilMix) = was }) { style.veil = v; style.veilOn = true; style.veilMix = false }
        }
        // How loud, how lively, how thick
        let step = numbers.first { (s + " ").contains($0.key) }?.value ?? 0.35, up = has("louder", "turn up", "volume up", "faster", "more movement", "more animation", "more motion", "livelier"), down = has("quieter", "turn down", "volume down", "softer sound", "slower", "less movement", "less animation", "less motion", "calmer movement", "reduce motion", "stop moving", "stop the movement", "no movement")
        if up || down {
            if has("loud", "quiet", "volume", "sound") { let was = (style.volume, style.sounds), v = max(0.05, min(1, style.volume + (up ? step : -step))); return make(up ? "Make sounds louder" : "Make sounds quieter", up ? "speaker.wave.3" : "speaker.wave.1", up ? "Louder now." : "Quieter now.", { (style.volume, style.sounds) = was }) { style.volume = v; style.sounds = true; Sounds.shared.keep() } }
            if has("mov", "motion", "theme", "background", "slower", "faster", "animation") { let was = style.motion, v = has("stop", "no movement", "reduce") ? 0 : max(0, min(1, style.motion + (up ? step : -step))); return make(up ? "Make the theme livelier" : v == 0 ? "Hold the theme still" : "Calm the theme down", "wind", up ? "There's more going on now." : v == 0 ? "The theme is still now." : "Slowed it down.", { style.motion = was }) { style.motion = v } }
        }
        // Text on this page
        if b.current.url != nil, has("text", "font", "words", "letters"), has("big", "larg", "small", "tiny", "normal size") {
            let t = b.current, was = t.zoom, grow = has("bigger", "larger", "too small", "too tiny", "make it big", "big text", "large text"), v = has("normal size") ? 1 : max(0.5, min(3, was + (grow ? 1 : -1) * max(0.2, step * 0.7))); return make(grow ? "Make text bigger" : "Make text smaller", grow ? "textformat.size.larger" : "textformat.size.smaller", "Text is at \(Int((v * 100).rounded()))% here.", { t.zoom = was }) { t.zoom = v }
        }
        // The switches. The longest match wins, so "typing sounds" isn't taken for "sounds".
        var best: (Dial, Int)?
        for d in dials { for w in d.words where s.contains(w) { if w.count > best?.1 ?? 0 { best = (d, w.count) } } }
        guard let (d, n) = best else { return nil }
        guard s.count < n + 46, off || s.contains("turn on") || s.contains(" on") || ["turn", "switch", "enable", "start", "darken", "make", "use", "block", "set", "show", "lock", "hide", "play", "give", "put", "keep", "always", "i want", "i'd like", "mix", "open", "let", "ask", "look", "speak", "offer", "dark mode", "add"].contains(where: s.hasPrefix) || s.contains("too bright") || s.count <= n + 6 else { return nil }
        let flip = d.id == "dark websites" && s.contains("too bright") ? true : !off, was = d.get()
        return make((flip ? "Turn on " : "Turn off ") + d.id, d.icon, was == flip ? "That was already \(flip ? "on" : "off")." : flip ? d.on : d.off, { d.set(was) }) { d.set(flip) }
    }

    // MARK: When the words don't match anything, but it sounds like a request

    @Generable struct Wish {
        @Guide(description: "The setting they want changed, or none if they are asking about something else") var setting: String
        @Guide(description: "true to turn it on, false to turn it off") var on: Bool
    }
    static func sounds(_ q: String) -> Bool { let s = tidy(q); return !ask.contains(where: s.hasPrefix) && ["turn ", "make ", "change ", "set ", "switch ", "stop ", "start ", "enable ", "disable ", "i want ", "i'd like ", "i hate ", "i don't like ", "get rid of ", "hide ", "show ", "can we "].contains(where: s.hasPrefix) && s.split(separator: " ").count < 16 }
    static func guess(_ q: String) async -> Order? {
        guard Mind.clever, sounds(q) else { return nil }
        let list = dials
        let session = LanguageModelSession(instructions: "You match a request to one setting of a web browser app. Settings: \(list.map(\.id).joined(separator: ", ")). Answer none unless the request is clearly about one of these settings.")
        guard let w = try? await session.respond(to: q, generating: Wish.self).content, let d = list.first(where: { $0.id == w.setting.lowercased() }) else { return nil }
        let was = d.get(); return Order(title: (w.on ? "Turn on " : "Turn off ") + d.id, icon: d.icon, stays: true, said: w.on ? d.on : d.off, prepare: { { d.set(was) } }) { d.set(w.on) }
    }
}

// MARK: Themes by feeling

extension World {
    /// What each theme is like, in words people use.
    static let moods: [String: String] = [
        "falls": "waterfall water river green moss cliff rock nature fresh calm soothing jungle cool",
        "lagoon": "ocean sea beach water sand tropical summer vacation island palm blue teal bright calm happy relaxing nature",
        "canyon": "canyon desert river water rock red orange warm adventure hiking nature cliff",
        "ice": "ice frozen lake winter snow cold blue mountain calm quiet nature water peaceful",
        "valley": "mountain meadow grass flower wildflower spring summer green alps hiking nature bright happy fresh peaceful",
        "redwood": "forest wood tree redwood giant fern mist sun warm calm quiet nature brown green hiking peaceful",
        "autumn": "autumn fall leaf leaves lake water reflection orange red warm cozy tree forest nature october thanksgiving golden calm",
        "milkyway": "space stars night galaxy universe milky dark sky lake mountain magical dreamy calm quiet nature cool",
        "moonsea": "moon night ocean sea water wave calm soothing quiet dark blue sleepy peaceful romantic dreamy nature space",
        "thunder": "thunder lightning storm rain cloud dark purple dramatic moody intense wild night cool nature",
        "trails": "stars space night desert sand dark blue dreamy quiet cool adventure calm nature universe",
        "tulips": "tulip flower field garden spring colorful rainbow red orange purple sunrise warm bright happy pretty nature",
        "sunflower": "sunflower flower field yellow gold summer bright happy cheerful warm sunny nature blue sky",
        "wisteria": "wisteria flower blossom purple garden spring japan japanese pretty romantic dreamy magical soft cute tree nature",
        "dawn": "sky cloud morning sunrise golden warm soft hopeful calm soothing bright gentle", "day": "sky cloud noon blue bright clear fresh happy cheerful airy summer", "dusk": "sky cloud sunset evening pink purple romantic warm dreamy pretty",
        "night": "sky aurora northern lights stars night green mountain lake snow magical calm cold winter dark cool", "pearl": "sky cloud white light clean minimal quiet simple soft calm bright pale", "rain": "rain forest lake mist fog green cozy moody calm soothing quiet nature pine sleepy",
        "ember": "sky cloud fire red orange sunset dramatic hot bold intense dark warm", "grove": "forest wood tree green sun mist nature calm soothing morning peaceful fern spring", "reef": "ocean sea underwater fish coral blue water calm summer tropical soothing diving nature",
        "dunes": "desert sand warm orange sunset minimal quiet calm hot dry empty", 
        "cotton": "sky cloud pink candy cute sweet pastel dreamy soft pretty fluffy",
        "storm": "storm sea ocean wave cloud dark dramatic moody grey gray wild cold water", "peaks": "mountain snow lake water reflection calm cold soothing peaceful nature winter blue alps hiking", "orbit": "space earth planet stars moon dark black universe galaxy cool astronaut",
        "meadow": "meadow grass flower firefly evening field nature calm soothing summer warm wildflower peaceful daisy", "snowfall": "snow winter pine tree forest christmas holiday cozy cold blue night calm quiet evergreen", "blossom": "cherry blossom flower sakura pink spring pretty cute soft japan japanese romantic tree light",
        "mint": "mint green fresh leaf dew water drop clean light spring pale cool nature plant", 
        "lanterns": "lantern night lake glow warm romantic magical festival light orange purple dreamy wish", "tide": "beach ocean sea sand wave water summer blue tropical bright calm soothing vacation holiday relaxing", 
        "maple": "autumn fall leaf leaves orange red warm cozy maple tree nature golden october thanksgiving", "koi": "koi fish pond water lily lotus japan japanese calm soothing zen nature peaceful garden", 
        "balloons": "hot air balloon sky mountain hill morning adventure travel happy cheerful dream sunrise colorful",
        "lavender": "lavender flower field purple sunset france calm soothing relaxing nature sleepy evening provence", "bamboo": "bamboo forest green zen calm soothing peaceful japan japanese nature panda mist light"
    ]
}

@MainActor
enum Taste {
    static let same: [(String, [String])] = [
        ("calm", ["calm", "calming", "sooth", "relax", "peace", "chill", "serene", "tranquil", "quiet", "gentle", "unwind", "stress"]), ("mountain", ["mountain", "mount", "alps", "hill", "peak"]), ("sea", ["ocean", "sea", "beach", "coast", "wave", "shore", "island"]), ("forest", ["forest", "wood", "tree", "jungle"]),
        ("space", ["space", "planet", "galaxy", "universe", "cosmic", "moon", "star", "earth"]), ("snow", ["snow", "winter", "christmas", "ice", "frost", "cold"]), ("flower", ["flower", "floral", "blossom", "bloom", "garden"]), ("cute", ["cute", "adorable", "kawaii", "sweet", "girly", "pretty"]), ("cozy", ["cozy", "cosy", "comfy", "homey"]),
        ("autumn", ["autumn", "fall", "october", "thanksgiving", "leaves"]), ("summer", ["summer", "vacation", "tropical", "sunny"]), ("spring", ["spring"]), ("retro", ["retro", "vintage", "80s", "70s", "eighties", "seventies", "groovy", "synthwave", "vaporwave"]), ("minimal", ["minimal", "simple", "plain", "clean", "boring", "distract"]),
        ("dark", ["dark", "black", "night", "oled"]), ("bright", ["bright", "light", "white", "airy"]), ("moody", ["moody", "dramatic", "gloomy", "intense", "stormy", "storm"]), ("elegant", ["elegant", "fancy", "classy", "luxur", "rich"]), ("romantic", ["romantic", "love", "date"]), ("rain", ["rain", "drizzle"]), ("cloud", ["cloud", "sky", "skies"]),
        ("japan", ["japan", "zen", "asia"]), ("warm", ["warm", "golden", "sunset", "sunrise"]), ("water", ["water", "lake", "river", "pond"]), ("desert", ["desert", "canyon", "sand"]), ("nature", ["nature", "outdoor", "natural", "landscape", "scenic", "scenery"]), ("colorful", ["colorful", "colourful", "rainbow", "vibrant", "fun", "happy", "cheerful"]), ("city", ["city", "urban", "town"]), ("fish", ["fish", "underwater", "coral", "aquarium"]),
        ("dreamy", ["dream", "magic", "fantasy", "fairy"]), ("neon", ["neon", "glow", "cyber", "gaming", "gamer"]), ("pastel", ["pastel", "soft"])]
    private static let hues = ["blue", "red", "green", "pink", "purple", "orange", "yellow", "teal", "gold", "grey", "gray", "white", "black", "brown"]
    private static let kin: [String: [String]] = ["calm": ["calm", "soothing", "peaceful", "quiet", "relaxing"], "sea": ["ocean", "sea", "beach", "wave"], "forest": ["forest", "wood", "tree"], "space": ["space", "stars", "planet", "galaxy"], "snow": ["snow", "winter", "cold"], "cute": ["cute", "pretty", "sweet"], "autumn": ["autumn", "fall"], "bright": ["bright", "light", "white"], "moody": ["moody", "dramatic", "storm"], "elegant": ["elegant", "luxury", "classy", "fancy"], "cloud": ["cloud", "sky"], "japan": ["japan", "zen"], "warm": ["warm", "golden", "sunset", "sunrise"], "desert": ["desert", "sand", "canyon"], "water": ["water", "lake", "river", "pond", "ocean", "sea"], "colorful": ["colorful", "rainbow", "cheerful", "happy", "fun"], "city": ["city", "urban"], "fish": ["fish", "underwater"], "dreamy": ["dreamy", "magical", "dream"], "neon": ["neon", "glow"], "pastel": ["pastel", "soft"], "minimal": ["minimal", "simple", "plain", "clean"], "retro": ["retro"], "flower": ["flower", "blossom"], "mountain": ["mountain", "hill"], "dark": ["dark", "night", "black"]]

    struct Pick: Equatable { var worlds: [World]; var wants: [String] }

    /// "Something soothing with mountains." Nil when it isn't about themes.
    static func read(_ text: String, after last: [String] = [], home: Bool) -> Pick? {
        let s = " " + Control.tidy(text) + " ", words = s.split { !$0.isLetter && !$0.isNumber }.map(String.init)
        let themey = ["theme", "wallpaper", "background", "backdrop", " vibe", " look "].contains { s.contains($0) }
        let wanting = ["i want", "i'd like", "i would like", "show me", "give me", "find me", "something", "looking for", "i need", "suggest", "recommend", "pick me", "i feel like", "i'm in the mood", "in the mood", "how about", "maybe a", "got any", "any ", "more ", "another", "what about", "but "].contains { s.contains($0) }
        var wants: [String] = []
        for (k, forms) in same where words.contains(where: { w in forms.contains { w.hasPrefix($0) } }) { wants.append(k) }
        for h in hues where words.contains(h) && !wants.contains(h) { wants.append(h) }
        for w in words where w.count > 3 && wants.isEmpty { if World.moods.values.contains(where: { $0.split(separator: " ").contains(Substring(w)) || w.hasSuffix("s") && $0.split(separator: " ").contains(Substring(w.dropLast())) }) { wants.append(w.hasSuffix("s") ? String(w.dropLast()) : w) } }
        let going = !last.isEmpty && (wanting || words.count < 5 || s.contains("darker") || s.contains("lighter"))
        guard themey && (!wants.isEmpty || wanting) || going && !wants.isEmpty || home && wanting && !wants.isEmpty && words.count < 14 else { return nil }
        if going { wants = Array((wants + last.filter { !wants.contains($0) && !(wants.contains("dark") && $0 == "bright") && !(wants.contains("bright") && $0 == "dark") }).prefix(5)) }
        let got = rank(wants); return got.isEmpty && !themey ? nil : Pick(worlds: got, wants: wants)
    }
    static func rank(_ wants: [String]) -> [World] {
        guard !wants.isEmpty else { return Array(World.all.shuffled().prefix(6)) }
        let scored = World.all.map { w -> (World, Double) in
            let tags = Set((World.moods[w.id] ?? "").split(separator: " ").map(String.init)); var n = 0.0
            for (i, k) in wants.enumerated() {
                let hits = (kin[k] ?? [k]).filter(tags.contains).count; if hits > 0 { n += 2 - Double(i) * 0.05 + min(0.5, Double(hits) * 0.15) }
                if k == "dark" { n += w.dark ? 1.2 : -1.5 }; if k == "bright" { n += w.dark ? -1.5 : 1.0 }; if hues.contains(k), hits == 0, w.hues.joined(separator: " ").contains(k) { n += 0.7 }
            }
            return (w, n)
        }.sorted { $0.1 > $1.1 }
        let top = scored.first?.1 ?? 0; guard top > 1 else { return [] }
        return scored.enumerated().filter { $0.element.1 >= max(1, top - ($0.offset < 4 ? 2.6 : 1.2)) }.prefix(6).map(\.element.0)
    }
    static func words(_ p: Pick) -> String {
        if p.worlds.isEmpty { return "I don't have one like that yet. You can use a photo of your own, though." }
        let names = ["calm": "soothing", "sea": "by the sea", "mountain": "with mountains", "forest": "in the woods", "space": "out in space", "snow": "snowy", "flower": "with flowers", "water": "with water", "cloud": "up in the clouds", "japan": "a bit Japanese", "fish": "underwater", "rain": "with rain", "city": "in the city", "bright": "bright", "nature": "from nature"]
        let said = p.wants.prefix(3).map { names[$0] ?? $0 }, lead = said.isEmpty ? "Here are a few" : "Something " + (said.count == 1 ? said[0] : said.dropLast().joined(separator: ", ") + (said.last!.hasPrefix("with") || said.last!.hasPrefix("in") || said.last!.hasPrefix("by") || said.last!.hasPrefix("up") || said.last!.hasPrefix("out") || said.last!.hasPrefix("from") ? " " : " and ") + said.last!)
        return lead + (said.isEmpty ? " I like. " : p.worlds.count == 1 ? ". This one fits best. " : ". \(p.worlds[0].name) fits best. ") + "Tap one to try it."
    }
}
