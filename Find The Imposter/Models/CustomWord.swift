//
//  CustomWord.swift
//  Find The Imposter
//
//  Created by Farhoud Talebi on 2026-01-09.
//

import Foundation

/// A user-created custom word for personalized gameplay
struct CustomWord: Codable, Identifiable, Hashable {
    let id: UUID
    var word: String
    var difficulty: Difficulty
    /// Built-in category this word belongs to, shown as the category hint.
    /// Optional so words saved before tagging existed still decode; `nil` means
    /// no category is shown for this word.
    var categoryId: String?
    /// Optional clue word shown to imposters when clues are on; `nil` means no clue.
    var clue: String?

    init(id: UUID = UUID(), word: String, difficulty: Difficulty, categoryId: String? = nil, clue: String? = nil) {
        self.id = id
        self.word = word
        self.difficulty = difficulty
        self.categoryId = categoryId
        self.clue = clue
    }

    private enum CodingKeys: String, CodingKey {
        case id, word, difficulty, categoryId, clue
    }

    /// Falls back to medium for a difficulty this version doesn't know, so a saved
    /// word is never dropped (and later overwritten) because of one unknown value.
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        word = try container.decode(String.self, forKey: .word)
        let rawDifficulty = try container.decodeIfPresent(String.self, forKey: .difficulty)
        difficulty = rawDifficulty.flatMap(Difficulty.init(rawValue:)) ?? .medium
        categoryId = try container.decodeIfPresent(String.self, forKey: .categoryId)
        clue = try container.decodeIfPresent(String.self, forKey: .clue)
    }
}
