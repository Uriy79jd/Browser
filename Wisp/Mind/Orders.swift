import SwiftUI
import WebKit

/// Things you can tell Marvin to do, in plain words, from the search bar or while asking about a page.
struct Order {
    var title: String, icon: String
    var stays = false                               // a change to the app: he makes it, says so, and can put it back
    var said: String?
    var prepare: (@MainActor () -> (@MainActor () -> Void)?)?
    var run: @MainActor () -> Void

    @MainActor static func match(_ text: String) -> Order? {
        var s = text.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: " .!?\n"))
        for lead in [Style.shared.marvin.lowercased() + ", ", Style.shared.marvin.lowercased() + " ", "hey ", "please ", "can you ", "could you "] where s.hasPrefix(lead) { s = String(s.dropFirst(lead.count)) }
        if s.hasSuffix(" please") { s = String(s.dropLast(7)) }
        guard s.count > 2 else { return nil }
        let b = Browser.shared, t = b.current, page = t.url != nil, style = Style.shared, lib = Library.shared
        func any(_ options: String...) -> Bool { options.contains(s) }
        func order(_ title: String, _ icon: String, _ run: @escaping @MainActor () -> Void) -> Order { Order(title: title, icon: icon, run: run) }

        // Tabs
        if any("new tab", "open a new tab", "open new tab") { return order("Open a new tab", "plus") { b.new() } }
        if any("new private tab", "private tab", "go private", "open a private tab", "incognito", "new incognito tab") { return order("Open a private tab", "sunglasses") { b.new(private: true) } }
        if any("close tab", "close this tab", "close this", "close this page") { return order("Close this tab", "xmark") { b.close(t) } }
        if any("close other tabs", "close the other tabs", "close all other tabs", "close my other tabs") { return order("Close other tabs", "rectangle.stack.badge.minus") { b.closeOthers(than: t) } }
        if any("close all tabs", "close everything", "close all my tabs") { return order("Close all tabs", "rectangle.stack.badge.minus") { b.closeAll(private: b.isPrivate) } }
        if any("tidy", "tidy up", "tidy tabs", "tidy my tabs", "clean up my tabs", "clean up tabs", "tidy up my tabs") { return order("Tidy up tabs", "square.stack.3d.up") { for x in b.clutter(private: b.isPrivate) { b.close(x) } } }
        if any("reopen tab", "reopen closed tab", "undo close", "reopen last tab"), let c = b.closed.first { return order("Reopen \(c.title)", "arrow.uturn.backward") { b.reopen(c) } }
        if any("show tabs", "show my tabs", "tabs", "all tabs") { return order("Show all tabs", "square.on.square") { NotificationCenter.default.post(name: .showTabs, object: nil) } }

        // This page
        if page {
            if any("go back", "back") { return order("Go back", "chevron.left") { t.back() } }
            if any("go forward", "forward") { return order("Go forward", "chevron.right") { t.forward() } }
            if any("reload", "refresh", "reload the page", "refresh the page", "reload this page") { return order("Reload", "arrow.clockwise") { t.reload() } }
            if any("bookmark this", "bookmark", "bookmark this page", "save this page", "save this"), let u = t.url, !lib.isFavorite(u) { return order("Bookmark this page", "bookmark") { lib.toggleFavorite(u, title: t.title); Sounds.shared.keep() } }
            if any("share", "share this", "share this page"), let u = t.url { return order("Share this page", "square.and.arrow.up") { share([u]) } }
            if any("reader", "reader mode", "reading mode", "open reader") { return order("Open Reader", "text.page") { Task { if let a = await t.read(), a.readable { b.sheet = .reader(a) } } } }
            if any("bigger text", "make text bigger", "larger text", "make the text bigger", "zoom in", "increase text size") { return order("Make text bigger", "textformat.size.larger") { t.zoom = min(3, t.zoom + 0.2) } }
            if any("smaller text", "make text smaller", "make the text smaller", "zoom out", "decrease text size") { return order("Make text smaller", "textformat.size.smaller") { t.zoom = max(0.5, t.zoom - 0.2) } }
            if any("desktop site", "desktop version", "show desktop site", "request desktop site") { return order("Ask for the desktop site", "desktopcomputer") { lib.desktop.insert(t.host); t.web?.reloadFromOrigin() } }
            if any("mobile site", "mobile version", "show mobile site") { return order("Ask for the mobile site", "iphone") { lib.desktop.remove(t.host); t.web?.reloadFromOrigin() } }
            if any("scroll to top", "go to the top", "back to top", "top of the page") { return order("Go to the top", "arrow.up.to.line") { t.scroll(top: true) } }
            if any("scroll to bottom", "go to the bottom", "bottom of the page") { return order("Go to the bottom", "arrow.down.to.line") { t.scroll(top: false) } }
            if any("allow ads here", "allow ads", "turn off ad blocking here", "stop blocking ads here", "unblock this site") { return order("Allow ads on \(t.host)", "shield.slash") { lib.open.insert(t.host); t.applyRules(for: t.url); t.reload() } }
            if any("block ads here", "block ads", "turn on ad blocking") { return order("Block ads on \(t.host)", "shield.lefthalf.filled") { style.shields = true; lib.open.remove(t.host); t.applyRules(for: t.url); t.reload() } }
            for lead in ["find ", "look for "] { for tail in [" on this page", " on the page", " here", " in this page", " on page"] where s.hasPrefix(lead) && s.hasSuffix(tail) {
                let word = String(s.dropFirst(lead.count).dropLast(tail.count)); if !word.isEmpty { return order("Find “\(word)” here", "text.magnifyingglass") { t.find(word) } }
            } }
        }

        // What he remembers. Never from a private tab.
        if !style.alone {
            for lead in ["remember that ", "remember "] where s.hasPrefix(lead) && s.count > lead.count + 3 {
                let raw = text.trimmingCharacters(in: CharacterSet(charactersIn: " .!\n")), note = raw.range(of: lead, options: .caseInsensitive).map { String(raw[$0.upperBound...]) } ?? String(s.dropFirst(lead.count))
                return order("Remember “\(note.count > 40 ? String(note.prefix(38)) + "…" : note)”", "brain") { style.notes = Array((style.notes.filter { $0 != note } + [note]).suffix(20)); Sounds.shared.keep() }
            }
            if any("forget everything", "forget what you know about me", "forget everything about me", "forget it all"), !style.notes.isEmpty { return order("Forget everything", "eraser") { style.notes = []; Sounds.shared.sweep() } }
        }

        // The app
        if any("history", "show history", "show my history", "open history") { return order("Open history", "clock") { b.sheet = .library } }
        if any("downloads", "bookmarks", "show downloads", "show bookmarks", "open downloads", "open bookmarks", "show my bookmarks", "show my downloads") { let d = s.contains("download"); return order(d ? "Open downloads" : "Open bookmarks", d ? "arrow.down.circle" : "bookmark") { LibrarySheet.start = d ? .downloads : .bookmarks; b.sheet = .library } }
        if !style.alone, any("get smarter", "be smarter", "make yourself smarter", "use chatgpt", "use chat gpt", "connect chatgpt", "use gemini", "connect gemini", "use claude", "connect claude", "change your brain", "connect a brain") { return order("Choose \(style.marvin)'s brain", "brain") { b.sheet = .brain } }
        if any("settings", "open settings") { return order("Open settings", "gearshape") { b.sheet = .settings } }
        if any("themes", "change theme", "change the theme", "change my theme", "theme store") { return order("Open the theme store", "paintpalette") { b.sheet = .themes } }
        if any("customize", "customize marvin", "customize wisp") { return order("Customize", "slider.horizontal.3") { b.sheet = .customize } }
        if any("edit the panel", "change the panel", "quick actions", "edit quick actions") { return order("Change the panel", "square.grid.2x2") { b.sheet = .panel } }
        if any("surprise me", "random theme", "new theme") { return order("Pick a theme for me", "shuffle") { style.mode = .one; style.worldID = World.all.filter { $0.id != style.world.id }.randomElement()!.id } }
        if any("follow the sun", "automatic theme", "match the time of day") { return order("Follow the sun outside", "sun.horizon") { style.mode = .day; Place.shared.ask() } }
        for verb in ["switch to ", "change to ", "set theme to ", "use the ", "use ", "theme "] where s.hasPrefix(verb) {
            let name = s.dropFirst(verb.count).replacingOccurrences(of: " theme", with: "").replacingOccurrences(of: "the ", with: "")
            if let w = World.all.first(where: { $0.name.lowercased() == name || $0.id == name }) { return order("Switch to \(w.name)", "paintpalette") { style.mode = .one; style.worldID = w.id; Task { await Sounds.shared.prepare(w); Sounds.shared.world() } } }
        }
        if any("mute", "be quiet") { return order("Turn sounds off", "speaker.slash") { style.sounds = false } }
        if any("unmute") { return order("Turn sounds on", "speaker.wave.2") { style.sounds = true; Sounds.shared.keep() } }
        if any("clear history", "clear my history", "delete my history", "delete history") {
            return order("Clear all history", "trash") { Task { if await Ask.confirm("Clear all history?", "Every page you've visited is removed from Wisp.", yes: "Clear") { lib.clear(since: nil); Sounds.shared.sweep() } } }
        }
        if !style.alone, any("wave", "spin", "dance", "do a trick", "jump") { return order("\(style.marvin), \(s)", "sparkles") { Marvin.shared.play(s == "wave" ? .wave : s == "spin" ? .spin : s == "jump" ? .hop : .dance) } }

        // "open youtube": a bookmark, somewhere you go often, or the obvious address
        for verb in ["open ", "go to ", "take me to "] where s.hasPrefix(verb) {
            let name = String(s.dropFirst(verb.count)); guard name.count > 1, Address.parse(name) == nil else { continue }
            if let f = lib.favorites.first(where: { $0.title.lowercased() == name || Address.siteName($0.url).lowercased() == name }) { return order("Open \(f.title)", "arrow.up.right") { b.go(f.url) } }
            if let v = lib.best(name, limit: 1).first, Address.siteName(v.url).lowercased() == name { return order("Open \(Address.display(v.url))", "arrow.up.right") { b.go(v.url) } }
            if name.allSatisfy({ $0.isLetter || $0.isNumber }), let u = URL(string: "https://www.\(name).com") { return order("Open \(name).com", "arrow.up.right") { b.go(u) } }
        }
        return Control.read(text)
    }

    /// Does it, with a nod and a picture of what was done.
    @MainActor func carryOut() {
        Haptics.shared.double()
        if !Style.shared.alone { Marvin.shared.play(.nod); Marvin.shared.think(.init(icon: icon), for: 1.8) }
        run()
    }
}

extension Notification.Name { static let showTabs = Notification.Name("wisp.showTabs") }
