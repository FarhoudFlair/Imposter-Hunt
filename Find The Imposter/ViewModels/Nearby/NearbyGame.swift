//
//  NearbyGame.swift
//  Find The Imposter
//

import Foundation

/// A game over several phones, on this phone as host or as guest
@Observable
final class NearbyGame {
    /// Set on the phone that hosts
    private(set) var host: NearbyHostSession?
    /// Set on a phone that is joining or has joined
    private(set) var guest: NearbyGuestSession?

    private let game: GameViewModel
    private let makeAdvertiser: () -> NearbyAdvertiser
    private let makeBrowser: () -> NearbyBrowser
    @ObservationIgnored private var wasInBackground = false

    init(
        game: GameViewModel,
        makeAdvertiser: @escaping () -> NearbyAdvertiser = { BonjourAdvertiser() },
        makeBrowser: @escaping () -> NearbyBrowser = { BonjourBrowser() }
    ) {
        self.game = game
        self.makeAdvertiser = makeAdvertiser
        self.makeBrowser = makeBrowser
    }

    /// The current moment of the game, once this phone is in one
    var snapshot: NearbySnapshot? {
        host?.snapshot ?? guest?.snapshot
    }

    var isReconnecting: Bool {
        guest?.status == .reconnecting
    }

    /// What the player should know in the lobby, such as why someone could not be added
    var notice: String? {
        host?.notice ?? guest?.notice
    }

    func clearNotice() {
        host?.clearNotice()
        guest?.clearNotice()
    }

    func hostGame(name: String) {
        guard host == nil, guest == nil else { return }
        host = NearbyHostSession(
            game: game,
            hostName: name.trimmingCharacters(in: .whitespacesAndNewlines),
            advertiser: makeAdvertiser()
        )
    }

    func findGames(name: String) {
        guard host == nil, guest == nil else { return }
        guest = NearbyGuestSession(name: name, browser: makeBrowser())
    }

    /// A player who shares this phone takes an open spot
    func addPlayer(name: String) {
        host?.addPlayer(name: name)
        guest?.addPlayer(name: name)
    }

    func removePlayer(id: UUID) {
        host?.removePlayer(id: id)
        guest?.removePlayer(id: id)
    }

    func sawCard(playerID: UUID) {
        host?.sawCard(playerID: playerID)
        guest?.sawCard(playerID: playerID)
    }

    /// Leaves the game, or ends it for everyone when this phone hosts
    func leave() {
        host?.close()
        guest?.leave()
        host = nil
        guest = nil
    }

    func enteredBackground() {
        wasInBackground = true
    }

    func becameActive() {
        guard wasInBackground else { return }
        wasInBackground = false
        host?.resumeFromBackground()
        guest?.resumeFromBackground()
    }
}
