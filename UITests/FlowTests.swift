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
    private func save(_ n: String) { try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "/tmp/deckle-shots/\(n).png")) }
    private func any(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    func testWelcome() {
        let app = launch("-demo", "welcome")
        sleep(4); save("t1-blank")
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).tap(); usleep(700_000); save("t2-first-drop")
        let begin = app.buttons["Begin"]; XCTAssertTrue(begin.waitForExistence(timeout: 12)); sleep(1); save("t3-title")
        begin.tap(); sleep(2); save("t4-papers")
        app.buttons["Riso"].firstMatch.tap(); sleep(2); save("t5-riso")
        app.buttons["Use this one"].tap(); sleep(2); save("t6-private")
        app.buttons["Start browsing"].tap()
        XCTAssertTrue(any(app, "address").waitForExistence(timeout: 8)); sleep(2); save("t7-home")
    }

    func testBrowse() {
        let app = launch("-demo", "home")
        XCTAssertTrue(any(app, "address").waitForExistence(timeout: 30)); sleep(1)
        let a = app.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.72)), b = app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.80))
        a.press(forDuration: 0.05, thenDragTo: b); b.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.86))); save("u1-stirred")
        let low = any(app, "address").frame.maxY, tall = app.windows.firstMatch.frame.height
        XCTAssertLessThan(low, tall - 12, "the bar is off the bottom of the home page")
        any(app, "address").tap()
        let f = app.textFields["search"]; XCTAssertTrue(f.waitForExistence(timeout: 8)); sleep(1)
        f.typeText("en.m.wikipedia.org/wiki/Paper"); sleep(1); save("u2-typing")
        f.typeText("\n"); usleep(300_000); save("u3-veil"); usleep(500_000); save("u4-veil"); usleep(400_000); save("u5-veil")
        let during = any(app, "address").frame.maxY
        sleep(8); save("u6-page")
        let after = any(app, "address").frame.maxY
        print("BAR home \(low), loading \(during), page \(after), screen \(tall)")
        XCTAssertEqual(during, low, accuracy: 2, "the bar moved while loading"); XCTAssertEqual(after, low, accuracy: 2, "the bar moved once loaded")
        app.webViews.firstMatch.swipeUp(); sleep(3); save("u7-scrolled")
        app.webViews.firstMatch.swipeDown(velocity: .slow); sleep(2)
        app.buttons["Menu"].tap(); sleep(2); save("u8-menu")
        app.buttons["Bookmark"].firstMatch.tap(); sleep(1); save("u9-bookmarked")
        app.buttons["Read as an article"].tap(); sleep(3); save("u10-reader")
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 5)); app.buttons["Done"].tap(); sleep(2)
        let tabs = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tabs,'")).firstMatch
        XCTAssertTrue(tabs.waitForExistence(timeout: 5)); tabs.tap(); sleep(2); save("u11-desk")
        app.buttons["New tab"].firstMatch.tap(); sleep(2); save("u12-new")
        app.buttons["Wikipedia"].firstMatch.tap(); sleep(9); save("u13-stamp")
        any(app, "address").swipeRight(); sleep(2); save("u14-swiped")
        tabs.tap(); sleep(2)
        let close = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Close '")).firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 5)); close.tap()
        for i in 1...4 { save("u15-crumple-\(i)") }
        sleep(2); save("u16-closed")
    }

    func testRotates() {
        let app = launch("-demo", "home")
        XCTAssertTrue(any(app, "address").waitForExistence(timeout: 30)); sleep(1)
        XCUIDevice.shared.orientation = .landscapeLeft; sleep(3); save("v1-landscape")
        XCUIDevice.shared.orientation = .portrait; sleep(2)
        XCTAssertTrue(any(app, "address").exists)
    }

    func testBadAddress() {
        let app = launch("-demo", "page", "-page", "https://no-such-place.invalid")
        XCTAssertTrue(app.staticTexts["No such place"].waitForExistence(timeout: 20)); sleep(2); save("v2-lost")
    }
}
