import XCTest

final class TernUITests: XCTestCase {
    private var app: XCUIApplication!
    private let folder = ProcessInfo.processInfo.environment["TERN_SHOTS"] ?? "/tmp/tern-shots"

    override func setUp() { continueAfterFailure = true; try? FileManager.default.createDirectory(atPath: folder, withIntermediateDirectories: true) }

    private func launch(_ env: [String: String] = [:]) {
        app = XCUIApplication()
        app.launchEnvironment = ["TERN_TEST": "1", "TERN_ENGINE": "duckduckgo"].merging(env) { $1 }
        app.launch()
    }
    private func shot(_ name: String, after wait: TimeInterval = 0.8) {
        Thread.sleep(forTimeInterval: wait)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(folder)/\(name).png"))
    }
    private func id(_ s: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: s).firstMatch }
    private func more() {
        let b = app.buttons.matching(NSPredicate(format: "label CONTAINS 'tab' AND identifier != 'tabs' AND label MATCHES '^[0-9]+ tab.*'")).firstMatch
        if !b.waitForExistence(timeout: 4) { try? app.debugDescription.write(toFile: "\(folder)/tree.txt", atomically: true, encoding: .utf8) }
        b.tap()
    }
    private func type(_ s: String, go: Bool = true) {
        let field = app.textFields["search"]
        XCTAssertTrue(field.waitForExistence(timeout: 8)); field.typeText(s + (go ? "\n" : ""))
    }

    func test1Welcome() {
        launch(["TERN_FRESH": "1", "TERN_WELCOME": "1", "TERN_MODE": "day"])
        shot("01-welcome", after: 2)
        app.swipeLeft(); shot("02-welcome-next", after: 1.2)
        app.swipeRight(); Thread.sleep(forTimeInterval: 1)
        id("start").tap()
        XCTAssertTrue(app.textFields["search"].waitForExistence(timeout: 5))
        shot("03-home", after: 1.5)
        XCTAssertTrue(app.keyboards.firstMatch.exists, "The keyboard should be up as soon as search opens")
    }

    func test2Browsing() {
        launch(["TERN_FRESH": "1", "TERN_MODE": "day"])
        type("arctic tern", go: false); shot("10-suggestions", after: 2.5)
        app.textFields["search"].buttons.firstMatch.tap()
        type("en.wikipedia.org/wiki/Arctic_tern")
        shot("11-arriving", after: 0.35)
        XCTAssertTrue(app.webViews.staticTexts["Arctic tern"].firstMatch.waitForExistence(timeout: 25))
        shot("12-page", after: 3)
        id("menu").tap(); shot("13-menu")
        id("favorite").tap(); id("Reader").tap()
        XCTAssertTrue(id("close-reader").waitForExistence(timeout: 8)); shot("14-reader", after: 2)
        app.swipeUp(); shot("15-reader-further", after: 1.5)
        id("close-reader").tap(); Thread.sleep(forTimeInterval: 1)
        id("menu").tap(); id("Summary").tap(); shot("16a-summary-waiting", after: 1); shot("16-summary", after: 8)
        id("close-summary").tap(); Thread.sleep(forTimeInterval: 0.8)
        app.webViews.firstMatch.swipeUp(); shot("17-tucked", after: 1.2)
        app.webViews.firstMatch.swipeDown(); Thread.sleep(forTimeInterval: 0.8)

        id("new").tap(); type("https://webkit.org")
        XCTAssertTrue(app.webViews.firstMatch.waitForExistence(timeout: 20)); shot("18-second", after: 4)
        id("new").tap(); shot("19-favorites", after: 1.2); type("https://example.com"); shot("20-third", after: 4)
        id("address").tap(); shot("21-edit", after: 1.2)
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.12)).tap(); Thread.sleep(forTimeInterval: 0.8)

        // Swipe the bar to the tab on the left.
        let pill = id("address")
        pill.coordinate(withNormalizedOffset: .init(dx: 0.2, dy: 0.5)).press(forDuration: 0.05, thenDragTo: pill.coordinate(withNormalizedOffset: .init(dx: 1.5, dy: 0.5)))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(pill.label.contains("webkit"), pill.label)
        id("tabs").tap(); shot("22-tabs", after: 1.6)
        app.buttons["Close Arctic tern - Wikipedia"].tap(); shot("23-closed", after: 0.7)
        app.buttons["Undo"].tap(); Thread.sleep(forTimeInterval: 0.8)
        id("private").tap(); shot("24-private", after: 1.2); id("private").tap(); shot("24b-back")
        more(); app.buttons["Library"].tap(); shot("25-library", after: 1.4)
        app.buttons["History"].tap(); shot("26-history", after: 1)
        id("close-library").tap(); shot("26a-closed", after: 1.6)
        more(); shot("26b-more", after: 0.8); app.buttons["Settings"].tap(); shot("27-settings", after: 1.4)
        app.swipeUp(); shot("28-settings-further")
        id("close-settings").tap(); Thread.sleep(forTimeInterval: 1.2)

        // Leaving a search early and coming straight back must bring the wing back every time.
        app.descendants(matching: .any).matching(identifier: "card").element(boundBy: 1).tap(); shot("28a-opened", after: 1.5)
        id("new").tap(); shot("28b-search-again", after: 1.2)
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.12)).tap(); id("new").tap(); shot("28c-quick-return", after: 1.2)

        // Everything should be where it was after a restart.
        app.terminate(); launch(["TERN_MODE": "day"])
        app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.12)).tap(); Thread.sleep(forTimeInterval: 1)
        id("tabs").tap(); shot("29-restored", after: 1.5)
        XCTAssertGreaterThanOrEqual(app.descendants(matching: .any).matching(identifier: "card").count, 3)
    }

    func test3Brief() {
        launch(["TERN_FRESH": "1", "TERN_MODE": "night", "TERN_BIRD": "kingfisher"])
        type("how far do arctic terns migrate", go: false); shot("30-ask", after: 2)
        id("brief").tap(); shot("31-brief-working", after: 1)
        shot("32-brief", after: 14)
        app.swipeUp(); shot("33-brief-further", after: 1.5)
    }

    func test3Sideways() {
        launch(["TERN_MODE": "day", "TERN_BIRD": "roller", "TERN_FRESH": "1"])
        type("webkit.org"); Thread.sleep(forTimeInterval: 4)
        XCUIDevice.shared.orientation = .landscapeLeft; shot("35-wide-page", after: 2)
        id("new").tap(); shot("36-wide-home", after: 1.5)
        XCUIDevice.shared.orientation = .portrait
    }

    func test4Offline() {
        launch(["TERN_FRESH": "1", "TERN_MODE": "night", "TERN_BIRD": "goldfinch"])
        type("no-such-site-tern-test.com"); XCTAssertTrue(app.buttons["Try again"].waitForExistence(timeout: 70)); shot("40-failure")
    }

    func test5Themes() {
        for (i, bird) in ["tern", "kingfisher", "flamingo", "mallard", "puffin", "goldfinch", "roller", "raven"].enumerated() {
            for mode in ["day", "night"] { launch(["TERN_BIRD": bird, "TERN_MODE": mode]); shot("5\(i)-\(bird)-\(mode)", after: 1.8) }
        }
    }

    func test6Launch() {
        let o = XCTMeasureOptions(); o.iterationCount = 3
        measure(metrics: [XCTApplicationLaunchMetric()], options: o) { launch() }
    }
}

/// A short tour, recorded, so the movement can be looked at frame by frame.
final class TernMotion: XCTestCase {
    func testTour() {
        let app = XCUIApplication()
        app.launchEnvironment = ["TERN_TEST": "1", "TERN_ENGINE": "duckduckgo", "TERN_BIRD": "kingfisher", "TERN_MODE": "day", "TERN_FRESH": "1"]
        app.launch()
        func id(_ s: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: s).firstMatch }
        func wait(_ t: Double) { Thread.sleep(forTimeInterval: t) }
        wait(1.5); app.textFields["search"].typeText("en.wikipedia.org/wiki/Kingfisher\n"); wait(6)
        id("menu").tap(); wait(1.2); app.coordinate(withNormalizedOffset: .init(dx: 0.5, dy: 0.1)).tap(); wait(1)
        app.webViews.firstMatch.swipeUp(); wait(1); app.webViews.firstMatch.swipeDown(); wait(1)
        id("new").tap(); wait(1.5); app.textFields["search"].typeText("webkit.org\n"); wait(4)
        id("tabs").tap(); wait(1.5); app.descendants(matching: .any).matching(identifier: "card").element(boundBy: 0).tap(); wait(1.5)
        id("menu").tap(); wait(0.8); id("Summary").tap(); wait(3); id("close-summary").tap(); wait(1.2)
    }
}
