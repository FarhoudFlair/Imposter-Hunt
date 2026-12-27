//
//  NearbySnapshot.swift
//  Find The Imposter
//

import Foundation

/// Everything one phone needs to draw the current moment of a nearby game.
///
/// The host builds a separate snapshot for each phone and sends it after every change.
/// A snapshot holds only what the players on that phone may know, so a phone with only
/// imposters on it never receives the secret word before the host reveals it.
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
        /// The player whose phone this member uses: their own ID on their own phone
        var phoneOwnerID: UUID
        var isConnected: Bool
        /// Left on purpose while a round was being played
        var hasLeft: Bool
        var hasSeenCard: Bool

        var isOnOwnPhone: Bool { phoneOwnerID == id }
    }

    /// One player's secret card
    struct Card: Codable, Equatable {
        var playerID: UUID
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
    /// The members on the phone this snapshot was made for; the phone's owner comes first
    var yours: [UUID]
    var members: [Member]
    /// Players the host still expects; any phone can add someone in an open spot
    var openSpots: Int
    var imposterCount: Int
    /// The cards of the members on this phone
    var cards: [Card] = []
    var startingPlayerName: String?
    /// Set only when the category is announced to the whole table
    var publicCategory: CategoryLabel?
    var imposterNames: [String]?
    var wordReveal: WordReveal?

    /// The players who look at this phone, in the order it is passed around
    var ownMembers: [Member] {
        yours.compactMap(member)
    }

    /// The next player to look at a card on this phone, or nil once all of them have
    var nextOwnPlayer: Member? {
        ownMembers.first { !$0.hasSeenCard }
    }

    var isPhoneShared: Bool {
        yours.count > 1
    }

    /// Players the round still waits for before the debate starts
    var playersStillLooking: [Member] {
        members.filter { !$0.hasSeenCard && !$0.hasLeft }
    }

    var hostName: String {
        members.first(where: \.isHost)?.name ?? ""
    }

    func member(_ id: UUID) -> Member? {
        members.first { $0.id == id }
    }

    func card(for playerID: UUID) -> Card? {
        cards.first { $0.playerID == playerID }
    }
}
