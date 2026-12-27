import XCTest

final class OwnPhonesE2ETests: XCTestCase {
    private var app: XCUIApplication!
    private var shot = 0

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-hasSeenOnboarding", "YES", "-soundEnabled", "NO", "-hapticsEnabled", "NO"]
        app.launch()
    }

    private func snap(_ name: String) {
        shot += 1
        Thread.sleep(forTimeInterval: 1.2)
        let data = XCUIScreen.main.screenshot().pngRepresentation
        try? data.write(to: URL(fileURLWithPath: "/tmp/e2e/\(self.name.contains("Host") ? "host" : "guest")-\(String(format: "%02d", shot))-\(name).png"))
    }

    private func tap(_ id: String, timeout: TimeInterval = 20) {
        let button = app.buttons[id]
        XCTAssertTrue(button.waitForExistence(timeout: timeout), id)
        button.tap()
    }

    private func enterName(_ name: String) {
        snap("home")
        tap("home-nearby")
        let field = app.textFields["nearby-name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        snap("entry")
        field.tap()
        field.typeText(name + "\n")
    }

    func testHostFullGame() throws {
        enterName("Alex")
        tap("nearby-host")
        let code = app.staticTexts["nearby-host-code"]
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        snap("lobby-empty")
        try code.label.filter(\.isNumber).write(toFile: "/tmp/e2e/code", atomically: true, encoding: .utf8)

        let begin = app.buttons["nearby-begin"]
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: begin)
        wait(for: [enabled], timeout: 60)
        snap("lobby-full")
        begin.tap()

        tap("nearby-reveal-role")
        snap("card")
        tap("nearby-ready")
        snap("waiting")
        tap("nearby-check-card", timeout: 40)
        snap("card-again-hidden")
        tap("nearby-reveal-role")
        snap("card-again-shown")
        tap("nearby-hide-card")
        snap("playing")
        tap("nearby-end-round")
        snap("ended")
        tap("reveal-imposters")
        snap("imposters")
        tap("reveal-word")
        snap("word")
        tap("nearby-play-again")
        tap("nearby-reveal-role")
        tap("nearby-ready")
        XCTAssertTrue(app.buttons["nearby-check-card"].waitForExistence(timeout: 40))
        tap("nearby-leave")
        snap("leave-alert")
        app.alerts.buttons["End Game"].tap()
        XCTAssertTrue(app.buttons["home-start-game"].waitForExistence(timeout: 5))
    }

    func testGuestFullGame() throws {
        enterName("Blair")
        tap("nearby-join")
        let game = app.buttons["nearby-game"]
        XCTAssertTrue(game.waitForExistence(timeout: 60))
        snap("games")
        game.tap()
        let code = app.textFields["nearby-code"]
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        snap("code")
        code.typeText("1111")
        XCTAssertTrue(app.staticTexts["That code doesn't match. Check the code on the host's phone."].waitForExistence(timeout: 20))
        snap("wrong-code")
        code.tap()
        code.typeText("4821")
        XCTAssertTrue(app.staticTexts["Waiting for Morgan to start"].waitForExistence(timeout: 20))
        snap("lobby")

        tap("nearby-reveal-role", timeout: 30)
        snap("card")

        // A locked phone: iOS suspends the app and the connection has to come back
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 15)
        app.activate()
        snap("back-from-background")
        tap("nearby-ready")
        tap("nearby-check-card", timeout: 40)
        app.buttons["nearby-hide-card"].tap()
        snap("playing")
        XCTAssertTrue(app.staticTexts["Game Over!"].waitForExistence(timeout: 60))
        snap("ended")
        XCTAssertTrue(app.staticTexts["The Imposter was..."].waitForExistence(timeout: 30))
        snap("imposters")
        XCTAssertTrue(app.staticTexts["The secret word was..."].waitForExistence(timeout: 30))
        snap("word")
        XCTAssertTrue(app.staticTexts["The host ended the game."].waitForExistence(timeout: 40))
        snap("closed")
    }
}
