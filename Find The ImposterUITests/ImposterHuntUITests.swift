import XCTest

final class ImposterHuntUITests: XCTestCase {
    private func makeApp(hasSeenOnboarding: Bool = true, enterNamesWhilePassing: Bool = false) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-hasSeenOnboarding", hasSeenOnboarding ? "YES" : "NO",
            "-enterNamesWhilePassing", enterNamesWhilePassing ? "YES" : "NO",
            "-soundEnabled", "NO",
            "-hapticsEnabled", "NO"
        ]
        return app
    }

    @discardableResult
    private func launchApp(enterNamesWhilePassing: Bool = false) -> XCUIApplication {
        let app = makeApp(enterNamesWhilePassing: enterNamesWhilePassing)
        app.launch()
        XCTAssertTrue(app.buttons["home-start-game"].waitForExistence(timeout: 5))
        return app
    }

    /// Taps an element once its screen has finished sliding in. A tap during the
    /// slide lands beside the element and does nothing.
    private func tapOnceStill(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        var lastFrame = CGRect.null
        for _ in 0..<20 where element.frame != lastFrame {
            lastFrame = element.frame
            Thread.sleep(forTimeInterval: 0.3)
        }
        element.tap()
    }

    private func enterPlayersAndReachGameSettings(in app: XCUIApplication) {
        app.buttons["home-start-game"].tap()

        for (index, name) in ["Alex", "Blair", "Casey"].enumerated() {
            let field = app.textFields["Player \(index + 1)"]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.tap()
            field.typeText(name)
        }

        if app.keyboards.buttons["Next"].exists {
            app.keyboards.buttons["Next"].tap()
        }

        let nextButton = app.buttons["player-setup-next"]
        XCTAssertTrue(nextButton.waitForExistence(timeout: 5))
        XCTAssertTrue(nextButton.isEnabled)
        nextButton.tap()

        XCTAssertTrue(app.staticTexts["Game Settings"].waitForExistence(timeout: 5))
    }

    private func beginRoleReveal(in app: XCUIApplication) {
        let beginButton = app.buttons["game-settings-begin"]
        XCTAssertTrue(beginButton.waitForExistence(timeout: 5))
        XCTAssertTrue(beginButton.isEnabled)
        beginButton.tap()
        XCTAssertTrue(app.buttons["pass-phone-ready"].waitForExistence(timeout: 5))
    }

    private func revealCurrentRole(in app: XCUIApplication) {
        app.buttons["pass-phone-ready"].tap()

        let revealButton = app.buttons["reveal-role"]
        XCTAssertTrue(revealButton.waitForExistence(timeout: 5))
        revealButton.tap()
    }

    func testDuplicatePlayerNamesCannotContinue() {
        let app = launchApp()
        app.buttons["home-start-game"].tap()

        for (index, name) in ["Alex", "Alex", "Casey"].enumerated() {
            let field = app.textFields["Player \(index + 1)"]
            XCTAssertTrue(field.waitForExistence(timeout: 5))
            field.tap()
            field.typeText(name)
        }

        if app.keyboards.buttons["Next"].exists {
            app.keyboards.buttons["Next"].tap()
        }

        XCTAssertTrue(app.staticTexts["Player names must be unique"].waitForExistence(timeout: 5))

        let nextButton = app.buttons["player-setup-next"]
        XCTAssertTrue(nextButton.waitForExistence(timeout: 5))
        XCTAssertFalse(nextButton.isEnabled)
    }

    func testNamesAsWeGoAsksEachPlayerForAUniqueName() {
        let app = launchApp(enterNamesWhilePassing: true)
        app.buttons["home-start-game"].tap()

        tapOnceStill(app.buttons["Increase player count"])
        XCTAssertTrue(app.staticTexts["4 players"].waitForExistence(timeout: 5))
        app.buttons["player-setup-next"].tap()
        beginRoleReveal(in: app)

        let nameField = app.textFields["pass-phone-name"]
        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        app.buttons["pass-phone-ready"].tap()
        XCTAssertTrue(app.staticTexts["Enter your name"].waitForExistence(timeout: 5))

        nameField.tap()
        nameField.typeText("Alex\n")
        let revealButton = app.buttons["reveal-role"]
        XCTAssertTrue(revealButton.waitForExistence(timeout: 5))
        revealButton.tap()
        app.buttons["role-reveal-next"].tap()

        XCTAssertTrue(nameField.waitForExistence(timeout: 5))
        nameField.tap()
        nameField.typeText("alex\n")
        XCTAssertTrue(app.staticTexts["Another player already has that name"].waitForExistence(timeout: 5))
        XCTAssertFalse(revealButton.exists)
    }

    func testRoleCanBeRevealedWithButton() {
        let app = launchApp()
        enterPlayersAndReachGameSettings(in: app)
        beginRoleReveal(in: app)

        revealCurrentRole(in: app)

        XCTAssertTrue(app.buttons["role-reveal-next"].waitForExistence(timeout: 5))
    }

    func testRoleRevealCanReturnToSettings() {
        let app = launchApp()
        enterPlayersAndReachGameSettings(in: app)
        beginRoleReveal(in: app)

        let passScreenBackButton = app.buttons["back-to-settings"]
        XCTAssertTrue(passScreenBackButton.waitForExistence(timeout: 5))
        passScreenBackButton.tap()
        XCTAssertTrue(app.staticTexts["Game Settings"].waitForExistence(timeout: 5))

        beginRoleReveal(in: app)
        revealCurrentRole(in: app)

        let revealedRoleBackButton = app.buttons["back-to-settings"]
        XCTAssertTrue(revealedRoleBackButton.waitForExistence(timeout: 5))
        revealedRoleBackButton.tap()

        let alert = app.alerts["Return to Settings?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts[
            "Revealed roles will be cleared and reassigned when you begin again."
        ].exists)
        XCTAssertTrue(alert.buttons["Keep Playing"].exists)
        alert.buttons["Return to Settings"].tap()

        XCTAssertTrue(app.staticTexts["Game Settings"].waitForExistence(timeout: 5))
    }

    func testHostingOnOwnPhonesShowsACodeAndWaitsForPlayers() {
        let app = launchApp()
        app.buttons["home-nearby"].tap()

        let hostButton = app.buttons["nearby-host"]
        XCTAssertTrue(hostButton.waitForExistence(timeout: 5))
        XCTAssertFalse(hostButton.isEnabled)
        XCTAssertFalse(app.buttons["nearby-join"].isEnabled)

        let nameField = app.textFields["nearby-name"]
        nameField.tap()
        nameField.typeText("Alex\n")
        XCTAssertTrue(hostButton.isEnabled)
        hostButton.tap()

        let code = app.staticTexts["nearby-host-code"]
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        XCTAssertEqual(code.label.filter(\.isNumber).count, 4)
        XCTAssertTrue(app.staticTexts["You need at least 3 players"].exists)
        XCTAssertFalse(app.buttons["nearby-begin"].isEnabled)

        app.buttons["nearby-settings"].tap()
        XCTAssertTrue(app.staticTexts["Show Category"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()

        app.buttons["nearby-leave"].tap()
        let alert = app.alerts["End the Game?"]
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        alert.buttons["End Game"].tap()
        XCTAssertTrue(app.buttons["home-start-game"].waitForExistence(timeout: 5))
    }

    func testSettingsExposeCustomWordsAndPrivacyPolicy() {
        let app = launchApp()
        app.buttons["home-settings"].tap()

        let customWordsButton = app.buttons.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Custom Words")
        ).firstMatch
        XCTAssertTrue(customWordsButton.waitForExistence(timeout: 5))

        let privacyPolicyLink = app.buttons["Privacy Policy"]
        XCTAssertTrue(privacyPolicyLink.waitForExistence(timeout: 5))
        for _ in 0..<3 where !privacyPolicyLink.isHittable {
            app.swipeUp()
        }
        XCTAssertTrue(privacyPolicyLink.isHittable)
        privacyPolicyLink.tap()

        let privacyRoot = app.descendants(matching: .any)["privacy-policy"]
        XCTAssertTrue(privacyRoot.waitForExistence(timeout: 8))
    }
}
