import Foundation
import XCTest
@testable import Find_The_Imposter

final class WordDataServiceTests: XCTestCase {
    func testEveryDifficultyBucketHasEnoughNonEmptyUniqueEntries() {
        let service = WordDataService()

        for category in service.categories {
            for difficulty in Difficulty.allCases {
                let words = category.words(for: difficulty)
                let normalizedWords = words.map(normalized)
                let bucket = "\(category.id)/\(difficulty.rawValue)"

                XCTAssertGreaterThanOrEqual(words.count, 12, "\(bucket) must contain at least 12 entries")
                XCTAssertTrue(
                    normalizedWords.allSatisfy { !$0.isEmpty },
                    "\(bucket) must not contain empty entries"
                )
                XCTAssertEqual(
                    Set(normalizedWords).count,
                    words.count,
                    "\(bucket) must not contain duplicate entries"
                )
            }
        }
    }

    func testNoWordAppearsInMoreThanOneCategory() {
        var seen: [String: String] = [:]

        for category in WordDataService().categories {
            for word in Set(category.allWords.map(normalized)) {
                if let other = seen[word] {
                    XCTFail("\(word) appears in both \(other) and \(category.id)")
                }
                seen[word] = category.id
            }
        }
    }

    func testEveryWordHasAClueThatDoesNotGiveItAway() {
        for category in WordDataService().categories {
            XCTAssertEqual(
                Set(category.clues?.keys.map { $0 } ?? []),
                Set(category.allWords),
                "\(category.id) clues must cover exactly its words"
            )

            for word in category.allWords {
                guard let clue = category.clue(for: word).map(normalized), !clue.isEmpty else {
                    XCTFail("\(category.id)/\(word) has no clue")
                    continue
                }
                let normalizedWord = normalized(word)
                XCTAssertFalse(
                    normalizedWord.contains(clue) || clue.contains(normalizedWord),
                    "\(category.id)/\(word) clue overlaps the word"
                )
            }
        }
    }

    func testCategoryIdentifiersAreUnique() {
        let identifiers = WordDataService().categories.map { normalized($0.id) }

        XCTAssertEqual(Set(identifiers).count, identifiers.count)
    }

    func testPeopleCategoriesHaveUniqueNames() throws {
        let categories = WordDataService().categories

        for categoryId in ["creators", "athletes", "celebrities"] {
            let category = try XCTUnwrap(
                categories.first { $0.id == categoryId },
                "Missing \(categoryId) category"
            )
            let normalizedNames = category.allWords.map(normalized)

            XCTAssertEqual(Set(normalizedNames).count, normalizedNames.count, "\(categoryId) names must be unique")
        }
    }

    private func normalized(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(
                options: [.caseInsensitive, .diacriticInsensitive],
                locale: .current
            )
    }
}
