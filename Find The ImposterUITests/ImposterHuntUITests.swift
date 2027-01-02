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

    /// Taps an element once its screen has finished sliding in; a tap during the slide is often lost
    private func tapOnceStill(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5))
        for _ in 0..<20 {
            let frame = element.frame
            Thread.sleep(forTimeInterval: 0.3)
            if element.frame == frame { break }
        }
        element.tap()
    }

    /// Types once the field has the keyboard, which can take seconds to appear the first time
    private func enter(_ text: String, into field: XCUIElement) {
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        let hasKeyboard = expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: field)
        wait(for: [hasKeyboard], timeout: 30)
        field.typeText(text)
    }

    private func enterPlayersAndReachGameSettings(in app: XCUIApplication) {
        app.buttons["home-start-game"].tap()

        for (index, name) in ["Alex", "Blair", "Casey"].enumerated() {
            enter(name, into: app.textFields["Player \(index + 1)"])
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
            enter(name, into: app.textFields["Player \(index + 1)"])
        }

        if app.keyboards.buttons["Next"].exists {
            app.keyboards.buttons["Next"].tap()
        }

        XCTAssertTrue(app.staticTexts["Player names must be unique"].waitForExistence(timeout: 5))

        let nextButton = app.buttons["player-setup-next"]
        XCTAssertTrue(nextButton.waitForExistence(timeout: 5))
        XCTAssertFalse(nextButton.isEnabled)
    }

    func testGoingBackWhileTypingANameReturnsHome() {
        let app = launchApp()
        tapOnceStill(app.buttons["home-start-game"])
        enter("Alex", into: app.textFields["Player 1"])

        app.buttons["Back"].tap()

        XCTAssertTrue(app.buttons["home-start-game"].waitForExistence(timeout: 5))
    }

    func testRemovingAPlayerWhileTypingKeepsTheOtherNames() {
        let app = launchApp()
        tapOnceStill(app.buttons["home-start-game"])
        enter("Alex", into: app.textFields["Player 1"])
        // The new row takes the keyboard by itself
        app.buttons["Add Player"].tap()
        let lastField = app.textFields["Player 4"]
        XCTAssertTrue(lastField.waitForExistence(timeout: 5))
        let hasKeyboard = expectation(for: NSPredicate(format: "hasKeyboardFocus == true"), evaluatedWith: lastField)
        wait(for: [hasKeyboard], timeout: 30)

        let removeButtons = app.buttons.matching(NSPredicate(format: "label == %@", "Close"))
        tapOnceStill(removeButtons.element(boundBy: removeButtons.count - 1))

        XCTAssertTrue(app.staticTexts["3 players"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.textFields["Player 1"].value as? String, "Alex")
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

        enter("Alex\n", into: nameField)
        let revealButton = app.buttons["reveal-role"]
        XCTAssertTrue(revealButton.waitForExistence(timeout: 5))
        revealButton.tap()
        let nextPlayerButton = app.buttons["role-reveal-next"]
        XCTAssertTrue(nextPlayerButton.waitForExistence(timeout: 5))
        nextPlayerButton.tap()

        enter("alex\n", into: nameField)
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

    func testHostingWithEveryoneOnThisPhone() {
        let app = launchApp()
        app.buttons["home-nearby"].tap()

        let hostButton = app.buttons["nearby-host"]
        XCTAssertTrue(hostButton.waitForExistence(timeout: 5))
        XCTAssertFalse(hostButton.isEnabled)
        XCTAssertFalse(app.buttons["nearby-join"].isEnabled)

        enter("Alex\n", into: app.textFields["nearby-name"])
        XCTAssertTrue(hostButton.isEnabled)
        hostButton.tap()

        let code = app.staticTexts["nearby-host-code"]
        XCTAssertTrue(code.waitForExistence(timeout: 5))
        XCTAssertEqual(code.label.filter(\.isNumber).count, 4)
        XCTAssertTrue(app.staticTexts["2 spots are still open"].exists)
        XCTAssertFalse(app.buttons["nearby-begin"].isEnabled)

        for name in ["Blair", "Casey"] {
            tapOnceStill(app.buttons["nearby-open-spot-0"])
            let field = app.textFields["nearby-shared-name"]
            enter("\(name)\n", into: field)
            XCTAssertTrue(field.waitForNonExistence(timeout: 5))
            XCTAssertTrue(app.buttons["Remove \(name)"].waitForExistence(timeout: 5))
        }
        XCTAssertTrue(app.buttons["nearby-begin"].isEnabled)

        app.buttons["nearby-settings"].tap()
        XCTAssertTrue(app.staticTexts["Show Category"].waitForExistence(timeout: 5))
        app.buttons["Done"].tap()

        tapOnceStill(app.buttons["nearby-begin"])
        for name in ["Alex", "Blair", "Casey"] {
            XCTAssertTrue(app.buttons["I'm \(name)"].waitForExistence(timeout: 5))
            tapOnceStill(app.buttons["nearby-holding-phone"])
            tapOnceStill(app.buttons["nearby-reveal-role"])
            tapOnceStill(app.buttons["nearby-ready"])
        }
        XCTAssertTrue(app.staticTexts["nearby-round-code"].exists)
        tapOnceStill(app.buttons["nearby-check-card"])
        tapOnceStill(app.buttons["nearby-card-of-Blair"])
        tapOnceStill(app.buttons["nearby-reveal-role"])
        XCTAssertTrue(app.buttons["nearby-reveal-role"].waitForNonExistence(timeout: 5))
        tapOnceStill(app.buttons["nearby-hide-card"])

        tapOnceStill(app.buttons["nearby-leave"])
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
