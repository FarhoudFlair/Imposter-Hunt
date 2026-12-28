//
//  NearbyGuestSession.swift
//  Find The Imposter
//

import Foundation

/// Finds, joins and follows a nearby game that another phone hosts
@Observable
final class NearbyGuestSession {
    enum Status: Equatable {
        /// Choosing a game
        case browsing
        case connecting
        case joined
        /// The connection dropped during a game and is being restored
        case reconnecting
    }

    /// Runs work on the main queue after a delay; tests pass their own
    typealias Scheduler = (TimeInterval, @escaping () -> Void) -> Void

    static let connectTimeout: TimeInterval = 10
    static let reconnectTimeout: TimeInterval = 5
    static let reconnectDelay: TimeInterval = 1

    private(set) var status: Status = .browsing
    private(set) var games: [NearbyGameListing] = []
    private(set) var serviceState: NearbyServiceState = .starting
    /// The last thing the player should know while joining or in the lobby, such as a wrong code
    private(set) var notice: String?
    /// The current moment of the game, or nil before joining
    private(set) var snapshot: NearbySnapshot?

    let name: String

    private let browser: NearbyBrowser
    private let schedule: Scheduler
    @ObservationIgnored private let token = UUID()
    @ObservationIgnored private var gameID = ""
    @ObservationIgnored private var code = ""
    @ObservationIgnored private var link: NearbyLink?
    /// The players on this phone who have looked at their card in `seenRound`
    @ObservationIgnored private var seenPlayers: Set<UUID> = []
    @ObservationIgnored private var seenRound: Int?
    /// Players this phone added that the host has not confirmed yet
    @ObservationIgnored private var playersToAdd: [String] = []
    /// Goes up with each connection attempt, so that an old timer does nothing
    @ObservationIgnored private var attempt = 0

    init(
        name: String,
        browser: NearbyBrowser,
        schedule: @escaping Scheduler = { delay, work in
            DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
        }
    ) {
        self.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        self.browser = browser
        self.schedule = schedule
        browser.onStateChange = { [weak self] in self?.serviceState = $0 }
        browser.onGamesChange = { [weak self] in self?.gamesChanged($0) }
        browser.start()
    }

    // MARK: - Player actions

    func join(_ game: NearbyGameListing, code: String) {
        guard status == .browsing else { return }
        gameID = game.id
        self.code = code
        notice = nil

        guard let link = browser.makeLink(to: gameID) else {
            notice = "That game is no longer nearby."
            return
        }
        status = .connecting
        open(link)
        let attempt = attempt
        schedule(Self.connectTimeout) { [weak self] in
            guard let self, self.attempt == attempt, self.status == .connecting else { return }
            self.returnToBrowsing(notice: "Couldn't reach that phone. Move closer, check that Wi-Fi is on, and try again.")
        }
    }

    func clearNotice() {
        notice = nil
    }

    /// Asks the host for an open spot for someone who shares this phone. While the phone is
    /// reconnecting, the host hears about it afterwards.
    func addPlayer(name: String) {
        notice = nil
        playersToAdd.append(name.trimmingCharacters(in: .whitespacesAndNewlines))
        guard status == .joined else { return }
        send(.addPlayer(name: name))
    }

    func removePlayer(id: UUID) {
        guard status == .joined else {
            notice = "Reconnecting to the host. Try again in a moment."
            return
        }
        send(.removePlayer(id: id))
    }

    func sawCard(playerID: UUID) {
        guard var snapshot, snapshot.stage == .cards, snapshot.yours.contains(playerID) else { return }
        if seenRound != snapshot.round {
            seenRound = snapshot.round
            seenPlayers = []
        }
        seenPlayers.insert(playerID)
        // Show it right away, even when the host hears about it only after a reconnection
        if let index = snapshot.members.firstIndex(where: { $0.id == playerID }) {
            snapshot.members[index].hasSeenCard = true
        }
        self.snapshot = snapshot
        send(.sawCard(round: snapshot.round, playerID: playerID))
    }

    /// Leaves for good; the session is not used again
    func leave() {
        send(.leave)
        closeLink()
        browser.onStateChange = nil
        browser.onGamesChange = nil
        browser.stop()
        snapshot = nil
        status = .browsing
    }

    /// iOS drops connections while the app is in the background
    func resumeFromBackground() {
        switch status {
        case .browsing:
            // Games may have ended meanwhile, and a browser that finds nothing does not say so
            games = []
            browser.start()
        case .connecting:
            returnToBrowsing(notice: nil)
            games = []
            browser.start()
        case .joined, .reconnecting:
            startReconnecting()
        }
    }

    // MARK: - Connection

    private func open(_ link: NearbyLink) {
        closeLink()
        attempt += 1
        self.link = link
        link.onStateChange = { [weak self] in self?.linkChanged($0) }
        link.onMessage = { [weak self] data in
            guard let message = NearbyProtocol.decode(HostMessage.self, from: data) else { return }
            self?.received(message)
        }
        link.start()
    }

    private func closeLink() {
        link?.onStateChange = nil
        link?.onMessage = nil
        link?.close()
        link = nil
    }

    private func send(_ message: GuestMessage) {
        guard let link, let data = NearbyProtocol.encode(message) else { return }
        link.send(data)
    }

    private func linkChanged(_ state: NearbyLinkState) {
        if state == .ready {
            send(.hello(version: NearbyProtocol.version, code: code, token: token, name: name, isReconnecting: status == .reconnecting))
            return
        }

        closeLink()
        switch status {
        case .connecting:
            returnToBrowsing(notice: "Couldn't connect to that game. Try again.")
        case .joined:
            startReconnecting()
        case .reconnecting:
            retryReconnecting(after: Self.reconnectDelay)
        case .browsing:
            break
        }
    }

    private func received(_ message: HostMessage) {
        switch message {
        case .snapshot(let snapshot):
            self.snapshot = snapshot
            playersToAdd.removeAll { name in snapshot.ownMembers.contains { $0.name == name } }
            if snapshot.stage != .lobby {
                notice = nil
                playersToAdd = []
            }
            if status != .joined {
                status = .joined
                notice = nil
                browser.stop()
                playersToAdd.forEach { send(.addPlayer(name: $0)) }
            }
            if snapshot.stage == .cards, snapshot.round == seenRound {
                // The connection dropped before the host heard about these
                for player in snapshot.ownMembers where !player.hasSeenCard && seenPlayers.contains(player.id) {
                    sawCard(playerID: player.id)
                }
            }
        case .rejected(let reason):
            returnToBrowsing(notice: reason.message)
        case .playerNotAdded(let reason):
            // The host answers in order, and confirmed players are no longer in the list
            if !playersToAdd.isEmpty { playersToAdd.removeFirst() }
            notice = reason.message
        case .removed:
            returnToBrowsing(notice: "The host removed you from the game.")
        case .gameClosed:
            returnToBrowsing(notice: "The host ended the game.")
        }
    }

    private func returnToBrowsing(notice: String?) {
        closeLink()
        let wasConnecting = status == .connecting
        // First, so that games found below do not start another reconnection
        status = .browsing
        self.notice = notice
        snapshot = nil
        seenRound = nil
        seenPlayers = []
        playersToAdd = []
        // While connecting, the browser is still running and its list is current
        if !wasConnecting {
            games = []
            browser.start()
        }
    }

    // MARK: - Reconnecting

    private func startReconnecting() {
        closeLink()
        status = .reconnecting
        games = []
        browser.start()
        reconnect()
    }

    private func reconnect() {
        guard status == .reconnecting else { return }
        guard let link = browser.makeLink(to: gameID) else {
            // gamesChanged continues once the host is visible again
            return
        }
        open(link)
        retryReconnecting(after: Self.reconnectTimeout)
    }

    private func retryReconnecting(after delay: TimeInterval) {
        let attempt = attempt
        schedule(delay) { [weak self] in
            guard let self, self.attempt == attempt, self.status == .reconnecting else { return }
            self.closeLink()
            self.reconnect()
        }
    }

    private func gamesChanged(_ games: [NearbyGameListing]) {
        self.games = games
        if status == .reconnecting, link == nil {
            reconnect()
        }
    }
}
