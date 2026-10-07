//
//  Category.swift
//  Find The Imposter
//
//  Created by Farhoud Talebi on 2025-12-31.
//

import Foundation

/// A word category containing words organized by difficulty level
struct Category: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let icon: String  // SF Symbol name
    let words: [String: [String]]  // difficulty key -> word array
    var clues: [String: String]? = nil  // word -> clue word shown to imposters

    var localizedName: String {
        String(localized: String.LocalizationValue(name))
    }

    func words(for difficulty: Difficulty) -> [String] {
        words[difficulty.rawValue] ?? []
    }

    /// Clue word for a word in this category, if one exists
    func clue(for word: String) -> String? {
        clues?[word]
    }

    /// Returns all words across all difficulty levels
    var allWords: [String] {
        words.values.flatMap { $0 }
    }
}

/// Container for decoding the word data JSON
struct CategoryData: Codable {
    let categories: [Category]
}
