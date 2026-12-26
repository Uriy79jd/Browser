import XCTest

/// Wisp on iPhone Duo: every screen, shut and open, upright and on its side.
final class DuoTests: XCTestCase {
    private var app = XCUIApplication()
    private func launch(_ args: String...) { continueAfterFailure = true; app = XCUIApplication(); app.launchArguments = args + ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]; app.launch() }
    private func any(_ id: String) -> XCUIElement { app.descendants(matching: .any).matching(identifier: id).firstMatch }
    private func fold(_ degrees: Double) throws { guard let h = XCUIDevice.shared.hinge else { throw XCTSkip("no hinge") }; h.angle = degrees * .pi / 180; sleep(4) }
    /// Whoever is running this takes the picture, of both displays.
    private func save(_ n: String) {
        let want = "/tmp/duo-shots/want-\(n)"; FileManager.default.createFile(atPath: want, contents: nil)
        for _ in 0..<40 where FileManager.default.fileExists(atPath: want) { usleep(250_000) }
    }
    private func tour(_ p: String) {
        launch("-demo", "home", "-world", "peaks"); XCTAssertTrue(app.buttons["Menu"].waitForExistence(timeout: 60)); sleep(7); save(p + "-1home")
        app.buttons["Menu"].tap(); sleep(3); save(p + "-2panel"); app.terminate()
        launch("-demo", "page", "-world", "peaks"); _ = any("seat").waitForExistence(timeout: 40); sleep(14); save(p + "-3page"); any("seat").tap(); sleep(3); save(p + "-4pagepanel"); app.terminate()
        launch("-demo", "tabs", "-world", "lanterns"); sleep(36); save(p + "-5tabs"); app.terminate()
        launch("-demo", "themes", "-world", "koi"); sleep(8); save(p + "-6themes"); app.terminate()
        launch("-demo", "search", "-world", "meadow"); sleep(8); save(p + "-7search"); app.terminate()
        launch("-demo", "private"); sleep(8); save(p + "-8private"); app.terminate()
        launch("-demo", "welcome", "-world", "dawn"); sleep(8); save(p + "-9welcome"); app.terminate()
    }
    func testClosed() throws { launch("-demo", "home"); try fold(0); app.terminate(); tour("a") }
    func testOpen() throws { launch("-demo", "home"); sleep(3); try fold(180); app.terminate(); tour("b") }
    func testBook() throws { launch("-demo", "home", "-world", "blossom"); sleep(6); for (i, d) in [0.0, 128, 180, 0].enumerated() { try fold(d); save("c-\(i)") } }
    func testUpright() throws { launch("-demo", "home"); sleep(3); try fold(180); XCUIDevice.shared.orientation = .landscapeLeft; sleep(3); save("d-0turned"); app.terminate(); tour("d"); XCUIDevice.shared.orientation = .portrait }
}
