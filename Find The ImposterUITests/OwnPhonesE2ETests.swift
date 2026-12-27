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
        try? data.write(to: URL(fileURLWithPath: "/tmp/e2e/\(["Host", "Guest"].first(where: self.name.contains) ?? "Large")-\(String(format: "%02d", shot))-\(name).png"))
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

    private func addPlayer(_ name: String, shot: String? = nil) {
        tap("nearby-open-spot-0")
        let field = app.textFields["nearby-shared-name"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 20))
        field.typeText(name)
        if let shot { snap(shot) }
        tap("nearby-add-player")
        XCTAssertTrue(field.waitForNonExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Remove \(name)"].waitForExistence(timeout: 10), name)
    }

    /// The whole table on one phone, in a very large text size
    func testLargeTextFullGame() throws {
        app.terminate()
        app.launchArguments += ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"]
        app.launch()
        enterName("Alexandria")
        tap("nearby-host")
        XCTAssertTrue(app.staticTexts["nearby-host-code"].waitForExistence(timeout: 5))
        snap("lobby")
        for name in ["Blair", "Casey"] {
            while !app.buttons["nearby-open-spot-0"].isHittable { app.swipeUp() }
            addPlayer(name, shot: "sheet")
        }
        app.swipeUp()
        snap("lobby-full")
        tap("nearby-begin")
        for name in ["Alexandria", "Blair", "Casey"] {
            XCTAssertTrue(app.buttons["I'm \(name)"].waitForExistence(timeout: 5))
            snap("pass")
            tap("nearby-holding-phone")
            tap("nearby-reveal-role")
            snap("card")
            tap("nearby-ready")
        }
        tap("nearby-check-card")
        snap("whose-card")
    }

    func testHostFullGame() throws {
        enterName("Alex")
        tap("nearby-host")
        let code = app.staticTexts["nearby-host-code"]
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        snap("lobby-empty")
        tap("More players")
        tap("More players")
        XCTAssertEqual(app.staticTexts["nearby-player-count"].label, "5 players")
        try code.label.filter(\.isNumber).write(toFile: "/tmp/e2e/code", atomically: true, encoding: .utf8)

        for name in ["Remove Blair", "Remove Casey", "Remove Eli"] {
            XCTAssertTrue(app.buttons[name].waitForExistence(timeout: 60), name)
        }
        XCTAssertTrue(app.staticTexts["1 spot is still open"].exists)
        snap("lobby-one-open")
        app.swipeUp()
        addPlayer("Dana", shot: "add-player")
        app.buttons["Remove Blair"].tap()
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 5))
        snap("remove-phone")
        app.alerts.buttons["Cancel"].tap()

        let begin = app.buttons["nearby-begin"]
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "enabled == true"), object: begin)
        wait(for: [enabled], timeout: 60)
        snap("lobby-full")
        begin.tap()

        for name in ["Alex", "Dana"] {
            XCTAssertTrue(app.buttons["I'm \(name)"].waitForExistence(timeout: 10), name)
            snap("pass-\(name)")
            tap("nearby-holding-phone")
            tap("nearby-reveal-role")
            snap("card-\(name)")
            tap("nearby-ready")
        }
        snap("waiting")
        tap("nearby-check-card", timeout: 40)
        snap("whose-card")
        tap("nearby-card-of-Dana")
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
        for _ in 0..<2 {
            tap("nearby-holding-phone")
            tap("nearby-reveal-role")
            tap("nearby-ready")
        }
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
        app.swipeUp()
        addPlayer("Dana")
        snap("lobby-full")

        tap("nearby-holding-phone", timeout: 30)
        tap("nearby-reveal-role")
        snap("card-Blair")
        tap("nearby-ready")
        XCTAssertTrue(app.buttons["I'm Dana"].waitForExistence(timeout: 5))
        snap("pass-Dana")
        tap("nearby-holding-phone")
        tap("nearby-reveal-role")
        snap("card-Dana")

        // A locked phone: iOS suspends the app and the connection has to come back
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 15)
        app.activate()
        snap("back-from-background")
        tap("nearby-ready")
        tap("nearby-check-card", timeout: 40)
        tap("nearby-card-of-Blair")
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
