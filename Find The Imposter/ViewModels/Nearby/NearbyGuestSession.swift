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
    /// The last thing the player should know on the join screen, such as a wrong code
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
    /// The last round whose card this player has looked at
    @ObservationIgnored private var seenRound: Int?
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

        guard let link = browser.makeLink(to: gameID, code: code) else {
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

    func sawCard() {
        guard var snapshot, snapshot.stage == .cards else { return }
        seenRound = snapshot.round
        // Show it right away, even when the host hears about it only after a reconnection
        if let index = snapshot.members.firstIndex(where: { $0.id == snapshot.you }) {
            snapshot.members[index].hasSeenCard = true
        }
        self.snapshot = snapshot
        send(.sawCard(round: snapshot.round))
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
            browser.start()
        case .connecting:
            returnToBrowsing(notice: nil)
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
            send(.hello(version: NearbyProtocol.version, token: token, name: name))
            return
        }

        closeLink()
        switch status {
        case .connecting:
            returnToBrowsing(
                notice: state == .wrongCode
                    ? "That code doesn't match. Check the code on the host's phone."
                    : "Couldn't connect to that game. Try again."
            )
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
            if status != .joined {
                status = .joined
                browser.stop()
            }
            if snapshot.stage == .cards, snapshot.round == seenRound, !snapshot.hasSeenOwnCard {
                // The connection dropped before the host heard about it
                sawCard()
            }
        case .rejected(let reason):
            returnToBrowsing(notice: reason.message)
        case .removed:
            returnToBrowsing(notice: "The host removed you from the game.")
        case .gameClosed:
            returnToBrowsing(notice: "The host ended the game.")
        }
    }

    private func returnToBrowsing(notice: String?) {
        closeLink()
        self.notice = notice
        // While connecting, the browser is still running and its list is current
        if status != .connecting {
            games = []
            browser.start()
        }
        snapshot = nil
        seenRound = nil
        status = .browsing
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
        guard let link = browser.makeLink(to: gameID, code: code) else {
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
