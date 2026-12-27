//
//  NearbySnapshot.swift
//  Find The Imposter
//

import Foundation

/// Everything one player's phone needs to draw the current moment of a nearby game.
///
/// The host builds a separate snapshot for each player and sends it after every change.
/// A snapshot holds only what that player may know, so an imposter's phone never
/// receives the secret word before the host reveals it.
struct NearbySnapshot: Codable, Equatable {
    enum Stage: String, Codable {
        /// Players are joining
        case lobby
        /// Everyone is looking at their own card
        case cards
        /// The table is describing the word and debating
        case playing
        /// The round is over and nothing is revealed yet
        case ended
        case impostersRevealed
        case wordRevealed
    }

    struct Member: Codable, Equatable, Identifiable {
        let id: UUID
        var name: String
        var isHost: Bool
        var isConnected: Bool
        /// Left on purpose while a round was being played
        var hasLeft: Bool
        var hasSeenCard: Bool
    }

    /// One player's secret card
    struct Card: Codable, Equatable {
        var isImposter: Bool
        /// Nil on an imposter's card
        var word: String?
        var categoryName: String?
        var clue: String?
    }

    struct CategoryLabel: Codable, Equatable {
        var name: String
        var icon: String
    }

    /// The secret word and its hints, sent once the host reveals the word
    struct WordReveal: Codable, Equatable {
        var word: String
        var category: CategoryLabel?
        /// Only set when an imposter was shown the clue this round
        var clue: String?
    }

    var stage: Stage
    /// Goes up by one each time cards are dealt
    var round: Int
    /// The member this snapshot was made for
    var you: UUID
    var members: [Member]
    var imposterCount: Int
    var card: Card?
    var startingPlayerName: String?
    /// Set only when the category is announced to the whole table
    var publicCategory: CategoryLabel?
    var imposterNames: [String]?
    var wordReveal: WordReveal?

    var hasSeenOwnCard: Bool {
        members.first { $0.id == you }?.hasSeenCard ?? false
    }

    /// Players the round still waits for before the debate starts
    var playersStillLooking: [Member] {
        members.filter { !$0.hasSeenCard && !$0.hasLeft }
    }

    var hostName: String {
        members.first(where: \.isHost)?.name ?? ""
    }
}
