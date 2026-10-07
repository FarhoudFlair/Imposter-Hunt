import Foundation
import XCTest
@testable import Find_The_Imposter

final class CustomWordServiceTests: XCTestCase {
    func testAddWordTrimsWhitespaceAndNewlines() {
        let defaults = makeDefaults()
        let service = CustomWordService(defaults: defaults)

        let result = service.addWord("  \n  Blue Whale \t ", difficulty: .medium, categoryId: "animals")

        guard case let .added(word) = result else {
            return XCTFail("Expected the trimmed word to be added, got \(result)")
        }
        XCTAssertEqual(word.word, "Blue Whale")
        XCTAssertEqual(word.difficulty, .medium)
        XCTAssertEqual(word.categoryId, "animals")
        XCTAssertEqual(service.customWords, [word])

        let restored = CustomWordService(defaults: defaults)
        XCTAssertEqual(restored.customWords, [word])
    }

    func testAddWordRejectsEmptyInput() {
        let service = CustomWordService(defaults: makeDefaults())

        XCTAssertEqual(service.addWord("   \n\t", difficulty: .kids), .empty)
        XCTAssertTrue(service.customWords.isEmpty)
    }

    func testAddWordRejectsCaseInsensitiveDuplicate() {
        let service = CustomWordService(defaults: makeDefaults())

        guard case .added = service.addWord("Otter", difficulty: .kids) else {
            return XCTFail("Expected the first word to be added")
        }

        XCTAssertEqual(service.addWord("  OTTER \n", difficulty: .hard), .duplicate)
        XCTAssertEqual(service.wordCount, 1)
    }

    func testAddWordRejectsDiacriticInsensitiveDuplicate() {
        let service = CustomWordService(defaults: makeDefaults())

        guard case .added = service.addWord("Café", difficulty: .kids) else {
            return XCTFail("Expected the first word to be added")
        }

        XCTAssertEqual(service.addWord("  CAFE\u{301} \n", difficulty: .hard), .duplicate)
        XCTAssertEqual(service.wordCount, 1)
    }

    func testAddWordRejectsMoreThanFiftyCharacters() {
        let service = CustomWordService(defaults: makeDefaults())
        let word = String(repeating: "👨‍👩‍👧‍👦", count: Constants.maxCustomWordLength + 1)
        XCTAssertEqual(word.count, 51)

        XCTAssertEqual(
            service.addWord(word, difficulty: .hard),
            .tooLong(maximum: Constants.maxCustomWordLength)
        )
        XCTAssertTrue(service.customWords.isEmpty)
    }

    func testAddWordAcceptsFiftyUserPerceivedCharacters() {
        let service = CustomWordService(defaults: makeDefaults())
        let word = String(repeating: "👨‍👩‍👧‍👦", count: Constants.maxCustomWordLength)
        XCTAssertEqual(word.count, 50)

        guard case let .added(addedWord) = service.addWord(word, difficulty: .hard) else {
            return XCTFail("Expected a 50-character word to be accepted")
        }
        XCTAssertEqual(addedWord.word, word)
    }

    func testInvalidLegacyEntriesRemainStoredButAreExcludedFromGameplay() throws {
        let defaults = makeDefaults()
        let rawWords = [
            CustomWord(word: " \n\t ", difficulty: .kids),
            CustomWord(word: " Café ", difficulty: .kids, categoryId: "food"),
            CustomWord(word: "cafe", difficulty: .medium),
            CustomWord(
                word: String(repeating: "A", count: Constants.maxCustomWordLength + 1),
                difficulty: .hard
            ),
            CustomWord(word: "  Apple\n", difficulty: .hard)
        ]
        let storedData = try JSONEncoder().encode(rawWords)
        defaults.set(storedData, forKey: "customWords")

        let service = CustomWordService(defaults: defaults)

        XCTAssertEqual(service.customWords, rawWords)
        XCTAssertEqual(service.usableWords.map(\.word), ["Café", "Apple"])
        XCTAssertEqual(service.usableWords.map(\.categoryId), ["food", nil])
        XCTAssertEqual(service.words(for: [.kids, .medium, .hard]).map(\.word), ["Café", "Apple"])
        XCTAssertEqual(service.wordStrings(for: .kids), ["Café"])
        XCTAssertEqual(service.wordCount, 2)
        XCTAssertTrue(service.hasWords)
        XCTAssertEqual(defaults.data(forKey: "customWords"), storedData)
    }

    func testOnlyInvalidLegacyEntriesDoNotEnableCustomWords() throws {
        let defaults = makeDefaults()
        let rawWords = [
            CustomWord(word: " \n ", difficulty: .kids),
            CustomWord(
                word: String(repeating: "A", count: Constants.maxCustomWordLength + 1),
                difficulty: .hard
            )
        ]
        defaults.set(try JSONEncoder().encode(rawWords), forKey: "customWords")

        let service = CustomWordService(defaults: defaults)

        XCTAssertEqual(service.customWords, rawWords)
        XCTAssertTrue(service.usableWords.isEmpty)
        XCTAssertEqual(service.wordCount, 0)
        XCTAssertFalse(service.hasWords)
    }

    func testTaggedWordReturnsItsBuiltInCategory() {
        let service = CustomWordService(defaults: makeDefaults())

        let result = service.addWord("Otter", difficulty: .kids, categoryId: "animals")

        guard case let .added(word) = result else {
            return XCTFail("Expected the tagged word to be added, got \(result)")
        }
        XCTAssertEqual(word.categoryId, "animals")
        XCTAssertEqual(service.usableWords.first?.categoryId, "animals")
    }

    func testClueIsTrimmedBlankClueIsDroppedAndLongClueIsRejected() {
        let service = CustomWordService(defaults: makeDefaults())

        guard case let .added(clued) = service.addWord("Otter", difficulty: .kids, clue: "  River  ") else {
            return XCTFail("Expected the clued word to be added")
        }
        XCTAssertEqual(clued.clue, "River")

        guard case let .added(blank) = service.addWord("Beaver", difficulty: .kids, clue: " \n ") else {
            return XCTFail("Expected the word with a blank clue to be added")
        }
        XCTAssertNil(blank.clue)

        let longClue = String(repeating: "a", count: Constants.maxCustomWordLength + 1)
        XCTAssertEqual(
            service.addWord("Badger", difficulty: .kids, clue: longClue),
            .clueTooLong(maximum: Constants.maxCustomWordLength)
        )
        XCTAssertEqual(service.wordCount, 2)
    }

    func testWordsSavedBeforeCluesStillDecode() throws {
        let defaults = makeDefaults()
        let legacyJSON = #"[{"id":"7C9E6679-7425-40DE-944B-E07FC1F90AE7","word":"Otter","difficulty":"kids"}]"#
        defaults.set(Data(legacyJSON.utf8), forKey: "customWords")

        let word = try XCTUnwrap(CustomWordService(defaults: defaults).usableWords.first)
        XCTAssertEqual(word.word, "Otter")
        XCTAssertNil(word.clue)
        XCTAssertNil(word.categoryId)
    }

    func testClueThatContainsTheWordIsRejected() {
        let service = CustomWordService(defaults: makeDefaults())

        XCTAssertEqual(service.addWord("Otter", difficulty: .kids, clue: "Sea otter"), .clueRevealsWord)
        XCTAssertEqual(service.addWord("Ice Cream", difficulty: .kids, clue: "ice"), .clueRevealsWord)
        XCTAssertEqual(service.addWord("Café", difficulty: .kids, clue: "CAFE"), .clueRevealsWord)
        XCTAssertEqual(service.wordCount, 0)
    }

    func testUnknownDifficultyKeepsTheWordInsteadOfDroppingTheList() throws {
        let defaults = makeDefaults()
        let json = #"""
        [{"id":"7C9E6679-7425-40DE-944B-E07FC1F90AE7","word":"Otter","difficulty":"expert"},
         {"id":"not-a-uuid","word":"Broken","difficulty":"kids"},
         {"id":"16FD2706-8BAF-433B-82EB-8C7FADA847DA","word":"Beaver","difficulty":"kids"}]
        """#
        defaults.set(Data(json.utf8), forKey: "customWords")

        let service = CustomWordService(defaults: defaults)

        XCTAssertEqual(service.customWords.map(\.word), ["Otter", "Beaver"])
        XCTAssertEqual(service.customWords.first?.difficulty, .medium)
    }

    func testUnreadableStorageIsBackedUpBeforeItCanBeOverwritten() {
        let defaults = makeDefaults()
        let garbage = Data("not json".utf8)
        defaults.set(garbage, forKey: "customWords")

        let service = CustomWordService(defaults: defaults)
        service.addWord("Otter", difficulty: .kids)

        XCTAssertEqual(defaults.data(forKey: "customWordsUnreadableBackup"), garbage)
        XCTAssertEqual(service.customWords.map(\.word), ["Otter"])
    }
}
