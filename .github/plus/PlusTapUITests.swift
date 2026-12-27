import XCTest

final class PlusTapUITests: XCTestCase {
    func testTaps() {
        let app = XCUIApplication()
        app.launchArguments = ["-hasSeenOnboarding", "YES", "-enterNamesWhilePassing", "YES", "-soundEnabled", "NO", "-hapticsEnabled", "NO"]
        app.launch()
        _ = app.buttons["home-start-game"].waitForExistence(timeout: 20)
        app.buttons["home-start-game"].tap()
        let text = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]+ players")).firstMatch
        _ = text.waitForExistence(timeout: 20)
        var results: [String] = []
        for step in 0..<10 {
            let button = app.buttons[step < 5 ? "Increase player count" : "Decrease player count"]
            guard button.exists, button.isEnabled else { results.append("off"); continue }
            let before = text.label
            button.tap()
            Thread.sleep(forTimeInterval: 0.7)
            results.append(before == text.label ? "LOST" : "ok")
        }
        print("TAPS", results.joined(separator: " "))
    }
}
