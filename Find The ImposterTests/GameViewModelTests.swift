import XCTest
@testable import Find_The_Imposter

private struct FixedRandomNumberGenerator: RandomNumberGenerator {
    let value: UInt64

    mutating func next() -> UInt64 { value }
}

final class GameViewModelTests: XCTestCase {
    func testPlayerValidationRejectsBlankDuplicateAndLongNames() {
        let viewModel = makeViewModel()

        viewModel.players = [Player(name: "Alex"), Player(name: "Blair")]
        XCTAssertEqual(viewModel.playerSetupValidation, .notEnoughPlayers)

        viewModel.players = [Player(name: "Alex"), Player(name: " \n\t "), Player(name: "Casey")]
        XCTAssertEqual(viewModel.playerSetupValidation, .blankName)

        viewModel.players = [Player(name: " Alex "), Player(name: "alex"), Player(name: "Casey")]
        XCTAssertEqual(viewModel.playerSetupValidation, .duplicateName)

        viewModel.players = [
            Player(name: "Alex"),
            Player(name: String(repeating: "🙂", count: Constants.maxPlayerNameLength + 1)),
            Player(name: "Casey")
        ]
        XCTAssertEqual(viewModel.playerSetupValidation, .nameTooLong)
    }

    func testPlayerValidationAcceptsThreeUniqueTrimmedNames() {
        let viewModel = makeViewModel()
        viewModel.players = [
            Player(name: "  Alex  "),
            Player(name: "\nBlair\t"),
            Player(name: " Casey\n")
        ]

        XCTAssertEqual(viewModel.playerSetupValidation, .valid)

        viewModel.proceedToSettings()

        XCTAssertEqual(viewModel.players.map(\.name), ["Alex", "Blair", "Casey"])
        XCTAssertEqual(viewModel.gamePhase, .gameSettings)
    }

    func testPlayerNameLengthAcceptsTwentyFourCharactersAndRejectsTwentyFive() {
        let viewModel = makeViewModel()
        let boundaryName = String(repeating: "👨‍👩‍👧‍👦", count: Constants.maxPlayerNameLength)
        XCTAssertEqual(boundaryName.count, 24)
        viewModel.players = [Player(name: "Alex"), Player(name: boundaryName), Player(name: "Casey")]

        XCTAssertEqual(viewModel.playerSetupValidation, .valid)

        viewModel.players[1].name.append("🙂")
        XCTAssertEqual(viewModel.players[1].name.count, 25)
        XCTAssertEqual(viewModel.playerSetupValidation, .nameTooLong)
    }

    func testGameStartValidationDistinguishesMissingDifficultyCategoryAndWords() {
        let viewModel = makeViewModel()
        guard let category = viewModel.wordDataService.categories.first else {
            return XCTFail("Expected bundled word data to contain a category")
        }

        viewModel.settings.selectedDifficulties = []
        viewModel.settings.selectedCategoryIds = [category.id]
        XCTAssertEqual(viewModel.gameStartValidation, .noDifficulty)

        viewModel.settings.selectedDifficulties = [.kids]
        viewModel.settings.selectedCategoryIds = []
        XCTAssertEqual(viewModel.gameStartValidation, .noCategory)

        viewModel.settings.selectedCategoryIds = ["missing-category"]
        XCTAssertEqual(viewModel.gameStartValidation, .noAvailableWords)

        viewModel.settings.selectedCategoryIds = [category.id]
        XCTAssertEqual(viewModel.gameStartValidation, .ready)
        XCTAssertTrue(viewModel.canStartGame)
    }

    func testCategoryModesDecideWhoSeesTheCategory() {
        let viewModel = makeViewModel()
        viewModel.players = [
            Player(name: "Alex", isImposter: true),
            Player(name: "Blair"),
            Player(name: "Casey", isImposter: true)
        ]
        var generator = FixedRandomNumberGenerator(value: UInt64.max)
        viewModel.selectStartingPlayer(using: &generator)
        XCTAssertEqual(viewModel.startingPlayerIndex, 2)

        viewModel.settings.categoryMode = .imposterIfStarts
        XCTAssertEqual(viewModel.players.map(viewModel.playerGetsCategory), [false, false, true])

        viewModel.settings.categoryMode = .off
        XCTAssertEqual(viewModel.players.map(viewModel.playerGetsCategory), [false, false, false])

        viewModel.settings.categoryMode = .imposters
        XCTAssertEqual(viewModel.players.map(viewModel.playerGetsCategory), [true, false, true])

        viewModel.settings.categoryMode = .everyone
        XCTAssertEqual(viewModel.players.map(viewModel.playerGetsCategory), [true, true, true])
    }

    func testClueModesOnlyEverReachImposters() {
        let viewModel = makeViewModel()
        viewModel.players = [
            Player(name: "Alex", isImposter: true),
            Player(name: "Blair"),
            Player(name: "Casey", isImposter: true)
        ]
        var generator = FixedRandomNumberGenerator(value: UInt64.max)
        viewModel.selectStartingPlayer(using: &generator)

        viewModel.settings.clueMode = .off
        XCTAssertEqual(viewModel.players.map(viewModel.imposterGetsClue), [false, false, false])

        viewModel.settings.clueMode = .imposters
        XCTAssertEqual(viewModel.players.map(viewModel.imposterGetsClue), [true, false, true])

        viewModel.settings.clueMode = .imposterIfStarts
        XCTAssertEqual(viewModel.players.map(viewModel.imposterGetsClue), [false, false, true])
    }

    func testEveryoneModeMakesBuiltInCategoryPublicAndCluesComeFromWordData() throws {
        let viewModel = makeViewModel()
        let category = try XCTUnwrap(viewModel.wordDataService.categories.first)
        viewModel.players = [Player(name: "Alex"), Player(name: "Blair"), Player(name: "Casey")]
        viewModel.settings.selectedDifficulties = [.kids]
        viewModel.settings.selectedCategoryIds = [category.id]
        viewModel.settings.categoryMode = .everyone
        viewModel.settings.clueMode = .imposters

        viewModel.assignRoles()

        XCTAssertEqual(viewModel.selectedCategory, category)
        XCTAssertTrue(viewModel.isCategoryPublic)
        XCTAssertEqual(viewModel.selectedClue, category.clue(for: viewModel.selectedWord))
        XCTAssertNotNil(viewModel.selectedClue)
        XCTAssertTrue(viewModel.players.allSatisfy(viewModel.shouldShowCategory))
        XCTAssertEqual(viewModel.players.filter(viewModel.shouldShowClue), viewModel.imposters)

        viewModel.settings.categoryMode = .imposters
        XCTAssertFalse(viewModel.isCategoryPublic)
        XCTAssertEqual(viewModel.players.filter(viewModel.shouldShowCategory), viewModel.imposters)
    }

    func testStartingPlayerCandidatesIncludeEveryPlayer() {
        let viewModel = makeViewModel()
        viewModel.players = [
            Player(name: "Alex"),
            Player(name: "Blair"),
            Player(name: "Casey", isImposter: true)
        ]
        let cases: [(value: UInt64, expectedIndex: Int)] = [
            (1, 0),
            (UInt64.max / 2, 1),
            (UInt64.max, 2)
        ]

        for testCase in cases {
            var generator = FixedRandomNumberGenerator(value: testCase.value)
            viewModel.selectStartingPlayer(using: &generator)
            XCTAssertEqual(viewModel.startingPlayerIndex, testCase.expectedIndex)
        }

        XCTAssertTrue(viewModel.players[2].isImposter)
    }

    func testCancelRoleRevealClearsSecretStateAndPreservesSetup() {
        let viewModel = makeViewModel()
        guard let category = viewModel.wordDataService.categories.first else {
            return XCTFail("Expected bundled word data to contain a category")
        }
        viewModel.players = [
            Player(name: "Alex", isImposter: true, hasRevealedRole: true),
            Player(name: "Blair", hasRevealedRole: true),
            Player(name: "Casey")
        ]
        viewModel.imposterCount = 2
        viewModel.settings.selectedDifficulties = [.medium]
        viewModel.settings.selectedCategoryIds = [category.id]
        viewModel.settings.categoryMode = .imposters
        viewModel.currentRevealIndex = 1
        viewModel.selectedWord = "Secret"
        viewModel.selectedCategory = category
        viewModel.selectedClue = "Clue"
        viewModel.startingPlayerIndex = 2
        viewModel.isCardFlipped = true
        viewModel.showPassPhoneScreen = false
        viewModel.showImposterReveal = true
        viewModel.showWordReveal = true
        viewModel.cameFromEndGame = true
        viewModel.gamePhase = .roleReveal

        viewModel.cancelRoleReveal()

        XCTAssertEqual(viewModel.players.map(\.name), ["Alex", "Blair", "Casey"])
        XCTAssertTrue(viewModel.players.allSatisfy { !$0.isImposter && !$0.hasRevealedRole })
        XCTAssertEqual(viewModel.imposterCount, 2)
        XCTAssertEqual(viewModel.settings.selectedDifficulties, [.medium])
        XCTAssertEqual(viewModel.settings.selectedCategoryIds, [category.id])
        XCTAssertEqual(viewModel.settings.categoryMode, .imposters)
        XCTAssertEqual(viewModel.currentRevealIndex, 0)
        XCTAssertEqual(viewModel.selectedWord, "")
        XCTAssertNil(viewModel.selectedCategory)
        XCTAssertNil(viewModel.selectedClue)
        XCTAssertEqual(viewModel.startingPlayerIndex, 0)
        XCTAssertFalse(viewModel.isCardFlipped)
        XCTAssertTrue(viewModel.showPassPhoneScreen)
        XCTAssertFalse(viewModel.showImposterReveal)
        XCTAssertFalse(viewModel.showWordReveal)
        XCTAssertFalse(viewModel.cameFromEndGame)
        XCTAssertEqual(viewModel.gamePhase, .gameSettings)
    }

    func testTaggedCustomWordUsesItsBuiltInCategoryAndClue() {
        let defaults = makeDefaults()
        let viewModel = makeViewModel(defaults: defaults)
        guard let category = viewModel.wordDataService.categories.first else {
            return XCTFail("Expected bundled word data to contain a category")
        }
        guard case .added = viewModel.customWordService.addWord(
            "Task Three Tagged Word",
            difficulty: .kids,
            categoryId: category.id,
            clue: "  Custom Clue  "
        ) else {
            return XCTFail("Expected the custom word to be added")
        }
        viewModel.players = [Player(name: "Alex"), Player(name: "Blair"), Player(name: "Casey")]
        viewModel.settings.selectedDifficulties = [.kids]
        viewModel.settings.selectedCategoryIds = [CustomWordService.customCategoryId]
        viewModel.settings.categoryMode = .imposters
        viewModel.settings.clueMode = .imposters

        viewModel.assignRoles()

        XCTAssertEqual(viewModel.selectedWord, "Task Three Tagged Word")
        XCTAssertEqual(viewModel.selectedCategory, category)
        XCTAssertEqual(viewModel.selectedClue, "Custom Clue")
        guard let imposter = viewModel.players.first(where: \.isImposter) else {
            return XCTFail("Expected an assigned imposter")
        }
        XCTAssertTrue(viewModel.shouldShowCategory(to: imposter))
        XCTAssertTrue(viewModel.shouldShowClue(to: imposter))
    }

    func testUntaggedCustomWordHasNoSyntheticCategoryOrClue() {
        let defaults = makeDefaults()
        let viewModel = makeViewModel(defaults: defaults)
        guard case .added = viewModel.customWordService.addWord("Task Three Untagged Word", difficulty: .kids) else {
            return XCTFail("Expected the custom word to be added")
        }
        viewModel.players = [Player(name: "Alex"), Player(name: "Blair"), Player(name: "Casey")]
        viewModel.settings.selectedDifficulties = [.kids]
        viewModel.settings.selectedCategoryIds = [CustomWordService.customCategoryId]
        viewModel.settings.categoryMode = .everyone
        viewModel.settings.clueMode = .imposters

        viewModel.assignRoles()

        XCTAssertEqual(viewModel.selectedWord, "Task Three Untagged Word")
        XCTAssertNil(viewModel.selectedCategory)
        XCTAssertNil(viewModel.selectedClue)
        XCTAssertFalse(viewModel.isCategoryPublic)
        guard let imposter = viewModel.players.first(where: \.isImposter) else {
            return XCTFail("Expected an assigned imposter")
        }
        XCTAssertTrue(viewModel.playerGetsCategory(imposter))
        XCTAssertFalse(viewModel.shouldShowCategory(to: imposter))
        XCTAssertTrue(viewModel.imposterGetsClue(imposter))
        XCTAssertFalse(viewModel.shouldShowClue(to: imposter))
    }

    func testUnknownCustomCategoryIdentifierShowsNoCategory() {
        let defaults = makeDefaults()
        let viewModel = makeViewModel(defaults: defaults)
        guard case .added = viewModel.customWordService.addWord(
            "Task Three Unknown Category",
            difficulty: .kids,
            categoryId: "missing-category"
        ) else {
            return XCTFail("Expected the custom word to be added")
        }
        viewModel.players = [Player(name: "Alex"), Player(name: "Blair"), Player(name: "Casey")]
        viewModel.settings.selectedDifficulties = [.kids]
        viewModel.settings.selectedCategoryIds = [CustomWordService.customCategoryId]
        viewModel.settings.categoryMode = .imposters

        viewModel.assignRoles()

        XCTAssertNil(viewModel.selectedCategory)
        guard let imposter = viewModel.players.first(where: \.isImposter) else {
            return XCTFail("Expected an assigned imposter")
        }
        XCTAssertFalse(viewModel.shouldShowCategory(to: imposter))
    }

    func testClueCountsAsShownOnlyWhenAnImposterSawIt() {
        let viewModel = makeViewModel()
        viewModel.players = [
            Player(name: "Alex", isImposter: true),
            Player(name: "Blair"),
            Player(name: "Casey")
        ]
        viewModel.selectedClue = "River"
        viewModel.startingPlayerIndex = 1

        viewModel.settings.clueMode = .imposterIfStarts
        XCTAssertFalse(viewModel.wasClueShown)

        viewModel.startingPlayerIndex = 0
        XCTAssertTrue(viewModel.wasClueShown)

        viewModel.settings.clueMode = .off
        XCTAssertFalse(viewModel.wasClueShown)
    }

    func testPlayAgainWithNoAvailableWordsReturnsToSettings() {
        let viewModel = makeViewModel()
        viewModel.players = [Player(name: "Alex"), Player(name: "Blair"), Player(name: "Casey")]
        viewModel.settings.selectedDifficulties = [.kids]
        viewModel.settings.selectedCategoryIds = [CustomWordService.customCategoryId]
        viewModel.gamePhase = .endGame
        viewModel.showWordReveal = true

        viewModel.playAgain()

        XCTAssertEqual(viewModel.gameStartValidation, .noAvailableWords)
        XCTAssertEqual(viewModel.gamePhase, .gameSettings)
        XCTAssertTrue(viewModel.cameFromEndGame)
    }

    func testImpostersAreCappedAtAThirdOfThePlayers() {
        let viewModel = makeViewModel()
        let expected = [3: 1, 5: 1, 6: 2, 8: 2, 9: 3, 12: 4]

        for (count, maxImposters) in expected {
            viewModel.players = (0..<count).map { Player(name: "P\($0)") }
            XCTAssertEqual(viewModel.maxImposters, maxImposters, "\(count) players")
        }
    }

    func testRoleAssignmentNeverExceedsTheImposterCap() throws {
        let viewModel = makeViewModel()
        let category = try XCTUnwrap(viewModel.wordDataService.categories.first)
        viewModel.settings.selectedDifficulties = [.medium]
        viewModel.settings.selectedCategoryIds = [category.id]
        viewModel.players = (0..<6).map { Player(name: "P\($0)") }
        viewModel.imposterCount = 4

        viewModel.assignRoles()

        XCTAssertEqual(viewModel.imposters.count, 2)
    }

    func testNamesAsWeGoAllowsBlankNamesAtSetupAndSetsTheTableSize() {
        let viewModel = makeViewModel()
        viewModel.startNewGame()
        XCTAssertEqual(viewModel.playerSetupValidation, .blankName)

        viewModel.settings.enterNamesWhilePassing = true
        viewModel.imposterCount = 2
        viewModel.setPlayerCount(7)
        XCTAssertEqual(viewModel.players.count, 7)
        XCTAssertEqual(viewModel.playerSetupValidation, .valid)

        viewModel.setPlayerCount(4)
        XCTAssertEqual(viewModel.players.count, 4)
        XCTAssertEqual(viewModel.imposterCount, 1)

        viewModel.setPlayerCount(99)
        XCTAssertEqual(viewModel.players.count, Constants.maxPlayers)
        viewModel.setPlayerCount(0)
        XCTAssertEqual(viewModel.players.count, Constants.minPlayers)
    }

    func testNameEnteredWhilePassingIsRequiredUniqueAndTrimmed() {
        let viewModel = makeViewModel()
        viewModel.settings.enterNamesWhilePassing = true
        viewModel.players = [Player(name: "Alex"), Player(name: ""), Player(name: "")]
        viewModel.currentRevealIndex = 1

        XCTAssertTrue(viewModel.currentPlayerNeedsName)
        XCTAssertEqual(viewModel.nameEntryValidation("  "), .blank)
        XCTAssertEqual(viewModel.nameEntryValidation(" alex "), .duplicate)
        XCTAssertEqual(
            viewModel.nameEntryValidation(String(repeating: "a", count: Constants.maxPlayerNameLength + 1)),
            .tooLong
        )
        XCTAssertFalse(viewModel.confirmCurrentPlayerName("ALEX"))
        XCTAssertEqual(viewModel.players[1].name, "")

        XCTAssertTrue(viewModel.confirmCurrentPlayerName("  Blair "))
        XCTAssertEqual(viewModel.players[1].name, "Blair")
        XCTAssertFalse(viewModel.currentPlayerNeedsName)
    }

    func testNamesEnteredInTheFirstRoundAreKeptForLaterRounds() throws {
        let viewModel = makeViewModel()
        let category = try XCTUnwrap(viewModel.wordDataService.categories.first)
        viewModel.settings.selectedDifficulties = [.medium]
        viewModel.settings.selectedCategoryIds = [category.id]
        viewModel.settings.enterNamesWhilePassing = true
        viewModel.startNewGame()
        viewModel.proceedToSettings()
        viewModel.beginRoleReveal()

        for name in ["Ann", "Ben", "Cat"] {
            XCTAssertTrue(viewModel.currentPlayerNeedsName)
            XCTAssertTrue(viewModel.confirmCurrentPlayerName(name))
            viewModel.playerReady()
            viewModel.flipCard()
            viewModel.moveToNextPlayer()
        }
        viewModel.endGame()

        viewModel.playAgain()
        XCTAssertEqual(viewModel.gamePhase, .roleReveal)
        XCTAssertEqual(viewModel.players.map(\.name), ["Ann", "Ben", "Cat"])
        for index in viewModel.players.indices {
            viewModel.currentRevealIndex = index
            XCTAssertFalse(viewModel.currentPlayerNeedsName)
        }
    }

    private func makeViewModel(defaults: UserDefaults? = nil) -> GameViewModel {
        let defaults = defaults ?? makeDefaults()
        let settings = GameSettings(defaults: defaults)
        settings.soundEnabled = false
        settings.hapticsEnabled = false
        return GameViewModel(
            settings: settings,
            customWordService: CustomWordService(defaults: defaults)
        )
    }
}
