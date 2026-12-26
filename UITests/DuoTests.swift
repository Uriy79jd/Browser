import XCTest

/// Wisp on iPhone Duo: every screen, shut and open, upright and on its side.
final class DuoTests: XCTestCase {
    private var app = XCUIApplication()
    private func launch(_ args: String...) { continueAfterFailure = true; app = XCUIApplication(); app.launchArguments = args + ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]; app.launch() }
    private func any(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
    private var side = "primary"
    private func note(_ s: String) { let u = URL(fileURLWithPath: "/tmp/duo-shots/notes.txt"), old = (try? String(contentsOf: u, encoding: .utf8)) ?? ""; try? (old + "\(Date().timeIntervalSince1970) \(s)\n").write(to: u, atomically: true, encoding: .utf8) }
    private func fold(_ degrees: Double, wait: UInt32 = 4) throws { guard let h = XCUIDevice.shared.hinge else { throw XCTSkip("no hinge") }; note("fold \(degrees)"); h.angle = degrees * .pi / 180; side = degrees < 60 ? "primary" : "primary-1"; note("folded"); sleep(wait) }
    private func ask(_ file: String, _ most: Int) { FileManager.default.createFile(atPath: "/tmp/duo-shots/" + file, contents: nil); for _ in 0..<most where FileManager.default.fileExists(atPath: "/tmp/duo-shots/" + file) { usleep(250_000) } }
    /// Whoever is running this takes the picture.
    private func save(_ n: String) { ask("want-\(n)@\(side)", 160) }
    private func tour(_ p: String) {
        launch("-demo", "home", "-world", "peaks"); XCTAssertTrue(app.buttons["Menu"].waitForExistence(timeout: 60)); sleep(6); save(p + "-1home")
        app.buttons["Menu"].tap(); sleep(3); save(p + "-2panel"); app.terminate()
        launch("-demo", "page", "-world", "peaks"); _ = any("seat").waitForExistence(timeout: 40); sleep(14); save(p + "-3page"); any("seat").tap(); sleep(3); save(p + "-4pagepanel"); app.terminate()
        launch("-demo", "tabs", "-world", "lanterns"); sleep(33); save(p + "-5tabs"); app.terminate()
        launch("-demo", "search", "-world", "meadow"); sleep(8); save(p + "-7search"); app.terminate()
        launch("-demo", "private"); sleep(8); save(p + "-8private"); app.terminate()
        launch("-demo", "customize", "-world", "tide"); sleep(6); save(p + "-9customize"); app.terminate()
        launch("-demo", "welcome", "-world", "dawn"); sleep(8); any("wake").tap(); sleep(4); save(p + "-w1"); app.buttons["Hello, Marvin"].tap(); sleep(3); save(p + "-w2")
        let skip = app.buttons["Skip"]; if skip.exists { skip.tap(); sleep(3); save(p + "-w3") }; app.terminate()
    }
    func testClosed() throws { launch("-demo", "home"); try fold(0); app.terminate(); tour("a") }
    func testOpen() throws { launch("-demo", "home"); sleep(3); try fold(180); app.terminate(); tour("b") }
    /// Stops one camera and starts the other, just before the phone is folded.
    private func film(_ d: String) { ask("film-" + d, 160); note("film " + d) }
    private func tap(_ x: Double, _ y: Double) { app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap() }

    /// The film: used closed, opened in the middle of a page, used open, and closed again.
    func testFilm() throws {
        launch("-demo", "search"); try fold(0); app.terminate(); launch("-demo", "search"); sleep(6)
        if app.buttons["Continue"].exists { app.buttons["Continue"].tap(); sleep(2) }; app.terminate(); sleep(1)
        launch("-demo", "home", "-world", "peaks", "-dots", "YES"); XCTAssertTrue(app.buttons["Menu"].waitForExistence(timeout: 60)); sleep(6)
        film("primary"); sleep(3)
        any("address").tap(); let field = app.textFields["search"]; XCTAssertTrue(field.waitForExistence(timeout: 8)); sleep(1); note("type"); field.typeText("nasa.gov"); sleep(1); note("go"); field.typeText("\n"); sleep(12); note("read")
        app.swipeUp(velocity: .slow); sleep(1); app.swipeUp(velocity: .slow); sleep(2); app.swipeDown(velocity: .slow); sleep(2); note("shut-end")
        film("primary-1"); try fold(180, wait: 5); note("open")
        app.swipeUp(velocity: .slow); sleep(2); app.swipeDown(velocity: .slow); sleep(2)
        note("panel"); any("seat").tap(); sleep(3); tap(0.2, 0.5); sleep(2)
        note("tabs"); app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Tabs'")).firstMatch.tap(); sleep(3); any("new").tap(); sleep(3)
        if app.keyboards.firstMatch.exists { tap(0.08, 0.3); sleep(2) }
        note("home"); sleep(2); app.buttons["Menu"].tap(); sleep(2)
        let a = any("ask"); a.tap(); sleep(1); note("ask"); a.typeText("something calm with the ocean"); app.buttons["Ask"].tap(); sleep(3); note("answer")
        let c = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'choice-'")).firstMatch; if c.waitForExistence(timeout: 8) { c.tap() }; sleep(4)
        tap(0.2, 0.12); sleep(2); if any("ask").exists { tap(0.2, 0.12) }; sleep(4); note("open-end")
        film("primary"); try fold(0, wait: 5); note("shut"); sleep(1); app.buttons["Menu"].tap(); sleep(3); tap(0.3, 0.1); sleep(3); note("end"); ask("film-stop", 200)
    }
    func testExtra() throws {
        launch("-demo", "home"); try fold(0); app.terminate(); launch("-demo", "tabs", "-world", "lanterns"); sleep(26); save("x-a-before"); sleep(7); save("x-a-tabs"); app.terminate()
        launch("-demo", "themes", "-world", "koi"); sleep(5); app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Foil'")).firstMatch.tap(); sleep(4); save("x-a-theme"); app.terminate()
        launch("-demo", "page"); sleep(16); save("x-a-page"); app.terminate()
        launch("-demo", "welcome", "-world", "dawn"); sleep(6); any("wake").tap(); sleep(4); app.buttons["Hello, Marvin"].tap(); sleep(3); save("x-a-name"); app.terminate()
        launch("-demo", "home"); sleep(2); try fold(180); app.terminate(); launch("-demo", "tabs", "-world", "lanterns"); sleep(26); save("x-b-before"); sleep(7); save("x-b-tabs"); app.terminate()
        launch("-demo", "themes", "-world", "koi"); sleep(5); app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Foil'")).firstMatch.tap(); sleep(4); save("x-b-theme"); app.terminate()
        launch("-demo", "page"); sleep(16); save("x-b-page"); app.terminate()
        launch("-demo", "library"); sleep(5); save("x-b-library"); app.terminate(); launch("-demo", "settings"); sleep(5); save("x-b-settings"); app.terminate()
    }
    func testWorlds() throws {
        launch("-demo", "home"); sleep(3); try fold(180)
        for w in ["arcade", "lava", "koi", "contour", "peaks", "ember", "tide", "day", "glass", "grove", "lanterns", "balloons"] { launch("-demo", "home", "-world", w); sleep(6); save("w-" + w); app.terminate() }
    }
}
