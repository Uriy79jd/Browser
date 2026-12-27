import XCTest

@MainActor
final class FlowTests: XCTestCase {
    private func launch(_ args: String...) -> XCUIApplication {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = args + ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        app.launch()
        return app
    }
    private func save(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/wisp-shots/\(n).png")) }
    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    func testWelcome() {
        let app = launch("-demo", "welcome")
        XCTAssertTrue(any(app, "wake").waitForExistence(timeout: 30)); sleep(3); save("t1-asleep")
        any(app, "marvin").tap(); sleep(3); save("t2-awake")
        let hello = app.buttons["Hello, Marvin"]; XCTAssertTrue(hello.waitForExistence(timeout: 8)); hello.tap()
        sleep(2)
        let name = any(app, "name"); XCTAssertTrue(name.waitForExistence(timeout: 8)); name.tap(); name.typeText("Sam"); sleep(1); save("t3-name")
        app.buttons["That's me"].tap(); sleep(2); save("t3-themes")
        app.buttons["Start browsing"].tap()
        XCTAssertTrue(any(app, "address").waitForExistence(timeout: 8)); sleep(2); save("t4-home")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Sam'")).firstMatch.exists, "greets you by name")
    }

    func testMarvinReacts() {
        let app = launch("-demo", "home")
        let m = any(app, "marvin"); XCTAssertTrue(m.waitForExistence(timeout: 30)); sleep(2)
        m.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap(); usleep(450_000); save("t5-wave"); sleep(3)
        m.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).tap(); usleep(350_000); save("t6-giggle"); sleep(3)
        for _ in 0..<7 { m.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap() }
        usleep(500_000); save("t7-dizzy"); sleep(3)
        XCUIDevice.shared.orientation = .landscapeLeft; sleep(3); save("t18-landscape")
        XCUIDevice.shared.orientation = .portrait; sleep(2)
    }

    func testBrowseAskAndTabs() {
        let app = launch("-demo", "home")
        XCTAssertTrue(any(app, "address").waitForExistence(timeout: 30)); sleep(3)
        any(app, "address").tap()
        let f = app.textFields["search"]; XCTAssertTrue(f.waitForExistence(timeout: 8), "a tap opens search"); sleep(1); save("t8-open")
        f.typeText("en.m.wikipedia.org/wiki/Cloud"); sleep(1); save("t8-typing")
        f.typeText("\n"); usleep(900_000); save("t9-veil")
        sleep(8); save("t10-page")
        app.webViews.firstMatch.swipeUp(); sleep(3); save("t11-scrolled")
        XCTAssertFalse(app.buttons["Back"].exists, "the buttons have melted into the address"); XCTAssertLessThan(any(app, "address").frame.width, 260)
        app.webViews.firstMatch.swipeDown(); sleep(2)
        any(app, "seat").tap()
        let ask = any(app, "ask"); XCTAssertTrue(ask.waitForExistence(timeout: 8)); sleep(2); save("t12-panel")
        ask.tap(); ask.typeText("How are clouds formed?"); app.buttons["Ask"].tap()
        sleep(5); save("t13-answer")
        if app.buttons["Show on page"].exists { app.buttons["Show on page"].tap(); sleep(2); save("t14-shown"); sleep(2) } else { app.buttons["Close"].firstMatch.tap() }
        sleep(1)
        any(app, "seat").tap(); XCTAssertTrue(ask.waitForExistence(timeout: 8)); sleep(1)
        ask.tap(); ask.typeText("bookmark this"); sleep(1); save("t14-order"); XCTAssertTrue(any(app, "order").exists); any(app, "order").tap(); sleep(1); save("t14-done"); sleep(2)
        any(app, "seat").tap(); XCTAssertTrue(app.buttons["Saved"].waitForExistence(timeout: 8), "the order really bookmarked it")
        app.buttons["Settings"].tap(); sleep(2); save("t15-settings"); XCTAssertTrue(app.staticTexts["Panel and quick actions"].exists || app.buttons["Panel and quick actions"].exists)
    }

    /// The stack of cards: move through it, open the one behind, throw one away.
    func testCards() {
        let app = launch("-demo", "tabs", "-world", "dusk")
        XCTAssertTrue(any(app, "card-3").waitForExistence(timeout: 90)); sleep(2); save("t16-cards")
        let cards = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'card-'"))
        let screen = app.windows.firstMatch
        let a = screen.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.45)), b = screen.coordinate(withNormalizedOffset: CGVector(dx: 0.80, dy: 0.45))
        a.press(forDuration: 0.03, thenDragTo: b); sleep(2); save("t16-moved")
        let label = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tabs'")).firstMatch
        let mid = screen.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)), up = screen.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.04))
        mid.press(forDuration: 0.03, thenDragTo: up, withVelocity: .fast, thenHoldForDuration: 0); sleep(2); save("t16-closed")
        XCTAssertGreaterThan(cards.count, 1)
        screen.coordinate(withNormalizedOffset: CGVector(dx: 0.93, dy: 0.45)).tap(); sleep(3); save("t16-opened")
        XCTAssertTrue(label.waitForExistence(timeout: 6), "a card opens"); XCTAssertTrue(label.label.contains("5"), "one of six was closed: \(label.label)")
        label.tap(); sleep(2); app.buttons["New tab"].tap(); sleep(2); save("t17-new")
    }

    /// A short pull reloads every time, and so does the button in the bar.
    func testReload() {
        for page in ["https://en.m.wikipedia.org/wiki/Cloud", "https://www.apple.com"] {
            let app = launch("-demo", "page", "-page", page)
            let bar = any(app, "address")
            func reloads(_ n: Int, _ why: String) { XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "Reloads \(n)"), object: bar)], timeout: 6), .completed, "\(page) \(why): \(bar.value ?? "")") }
            XCTAssertTrue(bar.waitForExistence(timeout: 30)); sleep(14)
            let w = app.windows.firstMatch
            for i in 1...3 {
                w.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)).press(forDuration: 0.03, thenDragTo: w.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.54)), withVelocity: .default, thenHoldForDuration: 0)
                reloads(i, "pull \(i)"); sleep(5)
            }
            save(page.contains("apple") ? "t31-apple" : "t30-pulled")
            any(app, "reload").tap(); reloads(4, "the button")
            app.terminate()
        }
    }

    /// Left edge goes back, all the way to the new tab page; right edge goes forward again. The bar slides between tabs, and a pinch shows them all.
    func testSwipes() {
        let app = launch("-demo", "trail", "-page", "https://example.com")
        let bar = any(app, "address"), w = app.windows.firstMatch
        func at(_ x: Double, _ y: Double) -> XCUICoordinate { w.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)) }
        func shows(_ s: String, _ why: String) { XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", s), object: bar)], timeout: 9), .completed, "\(why): \(bar.label)") }
        XCTAssertTrue(bar.waitForExistence(timeout: 30)); _ = XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: NSPredicate(format: "label CONTAINS %@", "example.org"), object: bar)], timeout: 30); sleep(6); save("t39-page")
        at(0.001, 0.5).press(forDuration: 0.05, thenDragTo: at(0.85, 0.5))
        shows("Search", "left edge reaches the new tab page"); sleep(3); save("t41-start")
        at(0.999, 0.5).press(forDuration: 0.05, thenDragTo: at(0.15, 0.5)); shows("example.org", "and the right edge returns"); sleep(2); save("t42-returned")

        let y = bar.frame.midY / w.frame.height
        at(0.55, y).press(forDuration: 0.05, thenDragTo: at(0.15, y)); shows("Search", "past the last tab there is a new one"); sleep(2)
        at(0.25, y).press(forDuration: 0.05, thenDragTo: at(0.70, y)); shows("example.org", "sliding the other way comes back"); sleep(2)
        XCTAssertFalse(app.textFields["search"].exists, "a swipe never opens search"); save("t43-slid")
        at(0.4, y).press(forDuration: 0.05, thenDragTo: at(0.4, 0.45)); XCTAssertTrue(any(app, "card-0").waitForExistence(timeout: 6), "swiping up from the bar draws the tabs out"); sleep(1); save("t44-risen")
        any(app, "card-0").tap(); shows("example.org", "a card opens"); sleep(2)
        app.webViews.firstMatch.pinch(withScale: 0.4, velocity: -2)
        XCTAssertTrue(any(app, "card-0").waitForExistence(timeout: 6), "a pinch shows the tabs"); sleep(1); save("t45-pinched")
    }

    /// Asking for a theme by feeling, changing the app in plain words, and doing without him.
    func testMarvinDoes() {
        var app = launch("-demo", "home", "-world", "dawn"); XCTAssertTrue(app.buttons["Menu"].waitForExistence(timeout: 30)); sleep(3); app.buttons["Menu"].tap()
        let ask = any(app, "ask"); XCTAssertTrue(ask.waitForExistence(timeout: 10)); ask.tap(); ask.typeText("I want something soothing with mountains"); app.buttons["Ask"].tap()
        let peaks = any(app, "choice-peaks"); XCTAssertTrue(peaks.waitForExistence(timeout: 10)); sleep(2); save("t60-taste"); peaks.tap(); sleep(3); save("t61-peaks")
        ask.tap(); ask.typeText("darken websites"); sleep(1); save("t62-typing"); app.buttons["Ask"].tap(); XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 8)); sleep(2); save("t63-darkened"); app.buttons["Undo"].tap(); sleep(1); XCTAssertTrue(app.staticTexts["Put back"].exists); app.terminate()
        app = launch("-demo", "welcome"); XCTAssertTrue(any(app, "wake").waitForExistence(timeout: 30)); sleep(3); any(app, "wake").tap(); XCTAssertTrue(any(app, "without").waitForExistence(timeout: 10)); sleep(2); save("t64-hello"); any(app, "without").tap(); sleep(4); save("t65-without")
        XCTAssertFalse(any(app, "marvin").exists); app.buttons["Start browsing"].tap(); sleep(3); save("t66-alone"); app.buttons["Menu"].tap(); sleep(2); XCTAssertFalse(any(app, "ask").exists); save("t67-alone-panel")
    }

    /// One panel for everything, on a page, on a new tab, and in private, where Marvin is nowhere to be found.
    func testPanel() {
        var app = launch("-demo", "page", "-world", "tide")
        XCTAssertTrue(any(app, "seat").waitForExistence(timeout: 30)); sleep(12); any(app, "seat").tap()
        XCTAssertTrue(any(app, "ask").waitForExistence(timeout: 8)); XCTAssertTrue(app.buttons["Settings"].exists); XCTAssertTrue(app.buttons["Bookmark"].exists); sleep(3); save("t50-panel")
        app.buttons["Bookmark"].tap(); XCTAssertTrue(app.buttons["Saved"].waitForExistence(timeout: 5)); app.buttons["Themes"].tap()
        XCTAssertTrue(app.staticTexts["Using now"].waitForExistence(timeout: 8)); sleep(2); save("t51-store")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Waterfall.' OR label BEGINSWITH 'Lagoon.'")).firstMatch.tap(); sleep(4); save("t52-theme")
        let w = app.windows.firstMatch, use = app.buttons["Use this theme"]; XCTAssertTrue(use.exists, "the theme is open")
        w.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)).press(forDuration: 0.05, thenDragTo: w.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))); sleep(2); save("t52b-back")
        XCTAssertFalse(use.exists, "pulled down, it goes back to the shelf"); XCTAssertTrue(app.staticTexts["Using now"].exists, "and the store is still there")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Waterfall.'")).firstMatch.tap(); sleep(3); save("t52c-again"); w.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.45)).press(forDuration: 0.05, thenDragTo: w.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.45))); sleep(2); save("t52d-next")
        app.buttons["theme-close"].tap(); sleep(2); save("t52e-closed"); XCTAssertTrue(app.staticTexts["Using now"].exists); app.terminate()
        app = launch("-demo", "hub", "-world", "lanterns"); XCTAssertTrue(any(app, "ask").waitForExistence(timeout: 20)); sleep(2); save("t53-home-panel"); app.terminate()
        app = launch("-demo", "private"); XCTAssertTrue(app.staticTexts["Private"].waitForExistence(timeout: 20)); sleep(3); XCTAssertFalse(any(app, "marvin").exists); save("t54-private")
        app.buttons["Menu"].tap(); sleep(3); XCTAssertFalse(any(app, "ask").exists, "nobody to ask in private"); save("t55-private-panel")
    }

    /// Turning Marvin off by tapping his row, over and over, in both places. Every tap has to count.
    func testOff() {
        for (screen, id) in [("customize", "here"), ("settings", "here-settings")] {
            let app = launch("-demo", screen, "-world", "lagoon"), s = app.switches[id].firstMatch; _ = app.buttons["Close"].firstMatch.waitForExistence(timeout: 30)
            for _ in 0..<12 where !(s.exists && s.isHittable && s.frame.midY < app.frame.height * 0.75) { app.swipeUp(velocity: .slow) }; sleep(2)
            XCTAssertTrue(s.exists, id); var on = true
            for (n, x) in [0.88, 0.2, 0.5, 0.88, 0.88].enumerated() {
                let f = s.frame; app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.minX + f.width * x, dy: f.midY)).tap(); sleep(2); on.toggle()
                XCTAssertEqual(s.value as? String, on ? "1" : "0", "\(id) tap \(n)"); save("t80-\(id)-\(n)")
            }
            app.buttons["Close"].firstMatch.tap(); sleep(2); save("t82-\(id)-off"); XCTAssertTrue(app.staticTexts["Search"].exists, "off, so the bar no longer says ask")
        }
    }
    /// Asking, finding it in history, and going back to it.
    func testChats() {
        let app = launch("-demo", "home", "-world", "milkyway"); XCTAssertTrue(app.buttons["Menu"].waitForExistence(timeout: 30)); sleep(2); app.buttons["Menu"].tap()
        let ask = any(app, "ask"); XCTAssertTrue(ask.waitForExistence(timeout: 8)); ask.tap(); ask.typeText("Who made you?\n")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Camren'")).firstMatch.waitForExistence(timeout: 12)); XCTAssertTrue(any(app, "mistakes").waitForExistence(timeout: 5)); save("t90-made")
        ask.tap(); ask.typeText("What is the Eiffel Tower?\n"); XCTAssertTrue(any(app, "snap").waitForExistence(timeout: 45), "a photo of it"); sleep(3); save("t91-photo")
        app.buttons["Done talking"].tap(); sleep(1); app.buttons["Library"].tap(); let row = any(app, "chat-row"); XCTAssertTrue(row.waitForExistence(timeout: 8)); sleep(1); save("t92-history")
        row.tap(); XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Camren'")).firstMatch.waitForExistence(timeout: 10), "the conversation is back"); sleep(1); save("t93-back")
    }
    func testBookmarks() {
        let app = launch("-demo", "library", "-part", "bookmarks", "-many", "1", "-world", "lagoon"), cards = app.descendants(matching: .any).matching(identifier: "bookmark-card")
        XCTAssertTrue(app.staticTexts["Spotify"].waitForExistence(timeout: 30)); sleep(5); save("t87-bookmarks"); XCTAssertGreaterThan(cards.count, 5)
        app.buttons["Edit"].tap(); sleep(1); save("t88-edit"); app.buttons["Remove Spotify"].tap(); sleep(1); XCTAssertFalse(app.staticTexts["Spotify"].exists); app.buttons["Done"].tap()
        cards.staticTexts["Reddit"].firstMatch.press(forDuration: 1.2); sleep(1); save("t89-menu"); XCTAssertTrue(app.buttons["Rename"].exists)
    }

    /// Every pull has to close the theme, wherever the finger starts and however fast it goes.
    func testPull() {
        let app = launch("-demo", "themes", "-world", "tide"), w = app.windows.firstMatch, use = app.buttons["Use this theme"], card = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Waterfall.'")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 30)); sleep(3); var bad: [String] = []
        for (x, a, b, v) in [(0.5, 0.30, 0.75, 900.0), (0.4, 0.3, 0.8, 1500), (0.15, 0.45, 0.85, 700), (0.65, 0.5, 0.9, 1200), (0.5, 0.80, 0.95, 1800), (0.3, 0.7, 0.95, 500), (0.5, 0.15, 0.6, 2500), (0.8, 0.25, 0.7, 350)] {
            card.tap(); guard use.waitForExistence(timeout: 8) else { bad.append("\(x),\(a) didn't open"); continue }; sleep(2)
            w.coordinate(withNormalizedOffset: CGVector(dx: x, dy: a)).press(forDuration: 0.02, thenDragTo: w.coordinate(withNormalizedOffset: CGVector(dx: x, dy: b)), withVelocity: .init(v), thenHoldForDuration: 0); sleep(2)
            if use.exists { bad.append("\(x),\(a)"); app.buttons["theme-close"].tap(); sleep(2) }
        }
        XCTAssertTrue(bad.isEmpty, "these pulls did nothing: \(bad)"); XCTAssertTrue(app.staticTexts["Using now"].exists)
        card.tap(); sleep(3); w.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.45)).press(forDuration: 0.05, thenDragTo: w.coordinate(withNormalizedOffset: CGVector(dx: 0.15, dy: 0.45))); sleep(2); XCTAssertTrue(use.exists, "sideways turns the page"); save("t70-sideways")
        use.tap(); sleep(3); save("t71-used")
    }

    /// The buttons stay level, the last card leaves a new tab behind, and that tab is ready to type in.
    func testLastTabAndKeyboard() {
        let app = launch("-demo", "home", "-ready", "YES", "-world", "reef")
        let tabs = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tabs'")).firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 30)); sleep(1)
        let level = tabs.frame
        tabs.tap(); XCTAssertTrue(any(app, "card-0").waitForExistence(timeout: 8)); sleep(2); save("t20-one-card")
        let done = app.buttons["More"].firstMatch.frame, menu = level.offsetBy(dx: 62, dy: 0)
        XCTAssertFalse(any(app, "marvin").exists, "Marvin stays out of the tab cards"); XCTAssertGreaterThan(any(app, "card-0").frame.minY, 90, "the cards start below the clock")
        XCTAssertEqual(done.midY, level.midY, accuracy: 1, "the buttons stay at the same height"); XCTAssertEqual(done.midX, menu.midX, accuracy: 1.5); XCTAssertFalse(app.buttons["Done"].exists)
        let w = app.windows.firstMatch
        w.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).press(forDuration: 0.03, thenDragTo: w.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.03)), withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(app.textFields["search"].waitForExistence(timeout: 6), "a new tab opens"); XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 4), "with the keyboard up"); sleep(1); save("t21-ready")
    }

    /// Picking themes through Marvin on a real page, light to dark and back, then tabs, settings, and all of it again after reopening. Nothing here is a demo.
    private func pick(_ n: String, phone: XCUIDevice.Appearance, _ args: [String], page: String, asks: [String]) {
        XCUIDevice.shared.appearance = phone; let base = ["-welcomed", "YES", "-trace", "YES", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
        let app = XCUIApplication(); continueAfterFailure = true
        func look(_ w: String) -> Bool {
            let tabs = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tabs'")).firstMatch
            guard tabs.waitForExistence(timeout: 12) else { XCTFail("\(n) \(w): no bar"); save("\(n)-\(w)-stuck"); return false }
            tabs.tap(); guard any(app, "card-0").waitForExistence(timeout: 12) else { XCTFail("\(n) \(w): the tabs never came"); save("\(n)-\(w)-stuck"); return false }
            sleep(1); save("\(n)-\(w)-tabs"); any(app, "card-0").tap(); sleep(3); any(app, "seat").tap()
            let s = app.buttons["Settings"]; guard s.waitForExistence(timeout: 12) else { XCTFail("\(n) \(w): no panel"); return false }
            s.tap(); guard app.switches["here-settings"].firstMatch.waitForExistence(timeout: 12) || app.staticTexts["Panel and quick actions"].exists || app.buttons["Panel and quick actions"].exists else { XCTFail("\(n) \(w): settings never came"); save("\(n)-\(w)-stuck"); return false }
            sleep(2); save("\(n)-\(w)-settings"); app.buttons["Close"].firstMatch.tap(); sleep(2); return true
        }
        app.launchArguments = base + args; app.launch()
        let bar = any(app, "address"); XCTAssertTrue(bar.waitForExistence(timeout: 30)); sleep(3); bar.tap()
        let f = app.textFields["search"]; XCTAssertTrue(f.waitForExistence(timeout: 8)); f.typeText(page + "\n"); sleep(12)
        any(app, "seat").tap(); let ask = any(app, "ask"); guard ask.waitForExistence(timeout: 10) else { save("\(n)-nopanel"); return XCTFail("no panel") }
        for (i, q) in asks.enumerated() {
            ask.tap(); ask.typeText(q + "\n"); sleep(4)
            let all = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'choice-'")).allElementsBoundByIndex.filter(\.isHittable); save("\(n)-ask\(i)")
            guard let c = all.last(where: { $0.frame.midX < app.frame.width - 60 }) else { XCTFail("\(n): no choices for \(q)"); continue }
            c.tap(); sleep(4); save("\(n)-picked\(i)"); XCTAssertEqual(app.state, .runningForeground, "\(n): it closed"); if app.state != .runningForeground { break }
        }
        app.buttons["Close"].firstMatch.tap(); sleep(2); _ = look("now"); app.terminate()
        app.launchArguments = base + (asks.isEmpty ? Array(args.prefix(6)) : args.contains("appearance") ? ["-mode", "appearance"] : []) + (args.contains("-oldwatch") ? ["-oldwatch", "YES"] : []); app.launch(); sleep(10); _ = look("again"); app.terminate(); XCUIDevice.shared.appearance = .light
    }
    private let words = ["show me dark themes", "show me bright themes", "show me themes with stars"]
    /// A dark theme for light mode and a light one for dark mode, which is what he had.
    private let crossed = ["-mode", "appearance", "-light", "milkyway", "-dark", "tulips"]
    func testCrossedOld() { pick("c1", phone: .light, crossed + ["-oldwatch", "YES"], page: "www.google.com", asks: []) }
    func testCrossed() { pick("c2", phone: .light, crossed, page: "www.google.com", asks: []) }
    func testBackupScreens() {
        let app = launch("-demo", "settings", "-world", "lagoon"); let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Backup'")).firstMatch; _ = app.buttons["Close"].firstMatch.waitForExistence(timeout: 30)
        for _ in 0..<10 where !(row.exists && row.isHittable && row.frame.midY < app.frame.height * 0.8) { app.swipeUp(velocity: .slow) }; sleep(1); save("b1-row"); row.tap(); sleep(2); save("b2-off")
        let a = any(app, "backup-first"), b = any(app, "backup-second"), go = app.buttons["Choose a folder and turn on"].firstMatch; XCTAssertTrue(a.waitForExistence(timeout: 8)); XCTAssertFalse(go.isEnabled)
        a.tap(); a.typeText("correct horse"); b.tap(); b.typeText("correct horsf"); sleep(1); XCTAssertFalse(go.isEnabled, "they don't match"); save("b3-typed"); b.typeText(XCUIKeyboardKey.delete.rawValue + "e"); sleep(1); save("b3-match")
        XCTAssertTrue(go.isEnabled); go.tap(); sleep(5); save("b4-folder"); app.terminate()
        let w = launch("-demo", "welcome"); XCTAssertTrue(any(w, "wake").waitForExistence(timeout: 30)); sleep(3); any(w, "wake").tap(); sleep(4); save("b5-hello"); w.buttons["Restore a backup"].tap(); sleep(3); save("b6-restore"); XCTAssertTrue(w.buttons["Restore from a backup"].exists)
    }
    func testPickOne() { pick("p1", phone: .light, ["-world", "tide"], page: "en.m.wikipedia.org/wiki/Cloud", asks: words) }
    func testPickPairOld() { pick("p2", phone: .light, ["-mode", "appearance", "-oldwatch", "YES"], page: "en.m.wikipedia.org/wiki/Cloud", asks: words) }
    func testPickPair() { pick("p3", phone: .light, ["-mode", "appearance"], page: "en.m.wikipedia.org/wiki/Cloud", asks: words) }
    func testPickNightOld() { pick("p4", phone: .dark, ["-mode", "appearance", "-oldwatch", "YES"], page: "www.google.com", asks: words) }
    func testPickNight() { pick("p5", phone: .dark, ["-mode", "appearance"], page: "www.google.com", asks: words) }
}
