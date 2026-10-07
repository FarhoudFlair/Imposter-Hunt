import Foundation
import XCTest
@testable import Find_The_Imposter

extension XCTestCase {
    func makeDefaults() -> UserDefaults {
        let suite = "tests.\(name).\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        addTeardownBlock {
            defaults.removePersistentDomain(forName: suite)
        }
        return defaults
    }
}

final class GameSettingsTests: XCTestCase {
    func testSettingsPersistInInjectedDefaults() {
        let defaults = makeDefaults()
        let settings = GameSettings(defaults: defaults)
        settings.categoryMode = .everyone
        settings.clueMode = .imposterIfStarts
        settings.soundEnabled = false
        settings.enterNamesWhilePassing = true

        let restored = GameSettings(defaults: defaults)
        XCTAssertTrue(restored.enterNamesWhilePassing)
        XCTAssertEqual(restored.categoryMode, .everyone)
        XCTAssertEqual(restored.clueMode, .imposterIfStarts)
        XCTAssertFalse(restored.soundEnabled)
    }

    func testNewPlayersDefaultToCategoryIfStartsAndNoClue() {
        let settings = GameSettings(defaults: makeDefaults())

        XCTAssertEqual(settings.categoryMode, .imposterIfStarts)
        XCTAssertEqual(settings.clueMode, .off)
        XCTAssertFalse(settings.enterNamesWhilePassing)
    }

    func testEarlierHintSettingsMigrateToCategoryMode() {
        let cases: [(key: String, value: Any, expected: GameSettings.CategoryMode)] = [
            ("hintMode", "off", .off),
            ("hintMode", "always", .imposters),
            ("hintMode", "onlyIfStarts", .imposterIfStarts),
            ("imposterHintsEnabled", true, .imposters),
            ("imposterHintsEnabled", false, .imposterIfStarts)
        ]

        for testCase in cases {
            let defaults = makeDefaults()
            defaults.set(testCase.value, forKey: testCase.key)
            XCTAssertEqual(
                GameSettings(defaults: defaults).categoryMode,
                testCase.expected,
                "\(testCase.key)=\(testCase.value)"
            )
        }
    }
}
