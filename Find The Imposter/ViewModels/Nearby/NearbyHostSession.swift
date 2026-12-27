//
//  NearbyHostSession.swift
//  Find The Imposter
//

import Foundation

/// Runs a nearby game on the host's phone.
///
/// The host deals with the same rules as the pass-the-phone game (`GameViewModel`) and
/// sends every player a snapshot of their own.
@Observable
final class NearbyHostSession {
    private struct Seat {
        /// Known to everyone at the table
        let id: UUID
        /// Known only to this player's phone; nil for the host
        var token: UUID?
        var name: String
        var isConnected: Bool
        /// Left on purpose during a round; the seat goes when the round is over
        var hasLeft = false
        var hasSeenCard = false

        var isHost: Bool { token == nil }
    }

    /// Why a round cannot start yet
    enum BeginIssue: Equatable {
        case notEnoughPlayers
        case disconnected([String])
        case settings(GameViewModel.GameStartValidation)

        var message: String? {
            switch self {
            case .notEnoughPlayers:
                return "You need at least \(Constants.minPlayers) players"
            case .disconnected(let names):
                return "Waiting for \(names.formatted()) to reconnect. Remove them to start now."
            case .settings(let validation):
                return validation.message
            }
        }
    }

    let code: String
    let gameID: String
    private(set) var serviceState: NearbyServiceState = .starting
    private(set) var stage: NearbySnapshot.Stage = .lobby

    private let game: GameViewModel
    private let advertiser: NearbyAdvertiser
    private var seats: [Seat]
    private var round = 0

    /// Connections that have not said hello yet
    @ObservationIgnored private var newLinks: [ObjectIdentifier: NearbyLink] = [:]
    @ObservationIgnored private var links: [UUID: NearbyLink] = [:]

    init(
        game: GameViewModel,
        hostName: String,
        advertiser: NearbyAdvertiser,
        code: String = NearbyProtocol.makeCode(),
        gameID: String = UUID().uuidString
    ) {
        self.game = game
        self.advertiser = advertiser
        self.code = code
        self.gameID = gameID
        seats = [Seat(id: UUID(), token: nil, name: hostName, isConnected: true)]

        advertiser.onStateChange = { [weak self] in self?.serviceState = $0 }
        advertiser.onLink = { [weak self] in self?.accept($0) }
        // Without this, a host who never opened the settings has no category selected
        game.settings.initializeCategoriesIfNeeded(allIds: Set(game.wordDataService.categories.map(\.id)))
        game.imposterCount = 1
        syncPlayers()
        advertise()
    }

    // MARK: - State for the screen

    /// What the host sees as a player
    var snapshot: NearbySnapshot {
        snapshot(for: seats[0])
    }

    var beginIssue: BeginIssue? {
        let present = seats.filter { !$0.hasLeft }
        if present.count < Constants.minPlayers { return .notEnoughPlayers }
        let missing = present.filter { !$0.isConnected }.map(\.name)
        if !missing.isEmpty { return .disconnected(missing) }
        let validation = game.gameStartValidation
        return validation == .ready ? nil : .settings(validation)
    }

    // MARK: - Host actions

    /// Deals new cards, from the lobby or straight after a finished round
    func beginRound() {
        guard stage == .lobby || stage == .wordRevealed else { return }
        seats.removeAll(where: \.hasLeft)
        guard beginIssue == nil else {
            backToLobby()
            return
        }

        syncPlayers()
        game.assignRoles()
        guard !game.selectedWord.isEmpty else {
            backToLobby()
            return
        }
        game.selectStartingPlayer()
        for index in seats.indices {
            seats[index].hasSeenCard = false
        }
        round += 1
        stage = .cards
        broadcast()
    }

    func hostSawCard() {
        markCardSeen(seatID: seats[0].id, round: round)
    }

    /// Starts the round even though someone has not looked at their card
    func startPlaying() {
        guard stage == .cards else { return }
        stage = .playing
        broadcast()
    }

    func endRound() {
        guard stage == .playing else { return }
        stage = .ended
        broadcast()
    }

    func revealImposters() {
        guard stage == .ended else { return }
        stage = .impostersRevealed
        broadcast()
    }

    func revealWord() {
        guard stage == .impostersRevealed else { return }
        stage = .wordRevealed
        broadcast()
    }

    func backToLobby() {
        seats.removeAll(where: \.hasLeft)
        for index in seats.indices {
            seats[index].hasSeenCard = false
        }
        stage = .lobby
        game.clearRound()
        syncPlayers()
        broadcast()
    }

    func removePlayer(id: UUID) {
        guard stage == .lobby, let index = seats.firstIndex(where: { $0.id == id }), !seats[index].isHost else { return }
        if let link = links.removeValue(forKey: id) {
            send(.removed, over: link)
            close(link)
        }
        seats.remove(at: index)
        syncPlayers()
        broadcast()
    }

    /// Sends the imposter count again after the host changes the settings
    func settingsChanged() {
        broadcast()
    }

    /// iOS drops connections while the app is in the background. The game becomes
    /// visible again and the other phones reconnect on their own.
    func resumeFromBackground() {
        let oldLinks = links
        links = [:]
        for seatID in oldLinks.keys {
            setConnected(false, seatID: seatID)
        }
        oldLinks.values.forEach(close)
        advertise()
    }

    func close() {
        advertiser.onStateChange = nil
        advertiser.onLink = nil
        advertiser.stop()
        for link in links.values {
            send(.gameClosed, over: link)
            close(link)
        }
        links = [:]
        newLinks.values.forEach(close)
        newLinks = [:]
    }

    // MARK: - Connections

    private func advertise() {
        advertiser.start(game: NearbyGameListing(id: gameID, hostName: seats[0].name))
    }

    private func accept(_ link: NearbyLink) {
        let linkID = ObjectIdentifier(link)
        newLinks[linkID] = link
        link.onMessage = { [weak self, weak link] data in
            guard let self, let link,
                  case .hello(let version, let code, let token, let name)? = NearbyProtocol.decode(GuestMessage.self, from: data)
            else { return }
            self.newLinks[linkID] = nil
            self.welcome(link, version: version, code: code, token: token, name: name)
        }
        link.onStateChange = { [weak self] state in
            if state != .ready { self?.newLinks[linkID] = nil }
        }
    }

    private func welcome(_ link: NearbyLink, version: Int, code: String, token: UUID, name: String) {
        guard version == NearbyProtocol.version else { return reject(link, .differentVersion) }
        guard code == self.code else { return reject(link, .wrongCode) }

        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= Constants.maxPlayerNameLength else { return reject(link, .invalidName) }

        if let index = seats.firstIndex(where: { $0.token == token }) {
            return takeSeat(at: index, link: link)
        }
        if let index = seats.firstIndex(where: { $0.name.localizedCaseInsensitiveCompare(name) == .orderedSame }) {
            // The app was closed and opened again, so the phone comes back with a new token
            guard !seats[index].isConnected else { return reject(link, .nameTaken) }
            seats[index].token = token
            return takeSeat(at: index, link: link)
        }
        guard stage == .lobby else { return reject(link, .roundInProgress) }
        guard seats.count < Constants.maxPlayers else { return reject(link, .gameFull) }

        seats.append(Seat(id: UUID(), token: token, name: name, isConnected: false))
        takeSeat(at: seats.count - 1, link: link)
        syncPlayers()
    }

    private func takeSeat(at index: Int, link: NearbyLink) {
        let seatID = seats[index].id
        if let oldLink = links[seatID] { close(oldLink) }
        links[seatID] = link
        seats[index].isConnected = true
        seats[index].hasLeft = false

        link.onMessage = { [weak self] data in
            guard let message = NearbyProtocol.decode(GuestMessage.self, from: data) else { return }
            self?.received(message, from: seatID)
        }
        link.onStateChange = { [weak self] state in
            guard let self, state != .ready else { return }
            self.links[seatID] = nil
            self.setConnected(false, seatID: seatID)
            self.broadcast()
        }
        broadcast()
    }

    private func received(_ message: GuestMessage, from seatID: UUID) {
        switch message {
        case .hello:
            break
        case .sawCard(let round):
            markCardSeen(seatID: seatID, round: round)
        case .leave:
            playerLeft(seatID: seatID)
        }
    }

    private func playerLeft(seatID: UUID) {
        guard let index = seats.firstIndex(where: { $0.id == seatID }) else { return }
        if let link = links.removeValue(forKey: seatID) { close(link) }
        if stage == .lobby {
            seats.remove(at: index)
            syncPlayers()
        } else {
            seats[index].isConnected = false
            seats[index].hasLeft = true
        }
        startPlayingIfEveryoneIsReady()
        broadcast()
    }

    private func reject(_ link: NearbyLink, _ reason: NearbyRejection) {
        send(.rejected(reason), over: link)
        close(link)
    }

    /// Closes a connection without reacting to it closing
    private func close(_ link: NearbyLink) {
        link.onMessage = nil
        link.onStateChange = nil
        link.close()
    }

    private func setConnected(_ isConnected: Bool, seatID: UUID) {
        guard let index = seats.firstIndex(where: { $0.id == seatID }) else { return }
        seats[index].isConnected = isConnected
    }

    // MARK: - Round

    private func markCardSeen(seatID: UUID, round: Int) {
        guard stage == .cards, round == self.round,
              let index = seats.firstIndex(where: { $0.id == seatID }) else { return }
        seats[index].hasSeenCard = true
        startPlayingIfEveryoneIsReady()
        broadcast()
    }

    private func startPlayingIfEveryoneIsReady() {
        guard stage == .cards, seats.allSatisfy({ $0.hasSeenCard || $0.hasLeft }) else { return }
        stage = .playing
    }

    /// Keeps the shared game rules (imposter limit, dealing) on the same players as the seats
    private func syncPlayers() {
        game.players = seats.map { Player(id: $0.id, name: $0.name) }
        game.imposterCount = min(game.imposterCount, game.maxImposters)
    }

    // MARK: - Snapshots

    private func broadcast() {
        for seat in seats {
            guard let link = links[seat.id] else { continue }
            send(.snapshot(snapshot(for: seat)), over: link)
        }
    }

    private func send(_ message: HostMessage, over link: NearbyLink) {
        guard let data = NearbyProtocol.encode(message) else { return }
        link.send(data)
    }

    private func snapshot(for seat: Seat) -> NearbySnapshot {
        var snapshot = NearbySnapshot(
            stage: stage,
            round: round,
            you: seat.id,
            members: seats.map {
                NearbySnapshot.Member(
                    id: $0.id,
                    name: $0.name,
                    isHost: $0.isHost,
                    isConnected: $0.isConnected,
                    hasLeft: $0.hasLeft,
                    hasSeenCard: $0.hasSeenCard
                )
            },
            imposterCount: stage == .lobby ? game.imposterCount : game.imposters.count
        )
        guard stage != .lobby, let player = game.players.first(where: { $0.id == seat.id }) else { return snapshot }

        let category = game.selectedCategory.map {
            NearbySnapshot.CategoryLabel(name: $0.name, icon: $0.icon)
        }
        snapshot.card = NearbySnapshot.Card(
            isImposter: player.isImposter,
            word: player.isImposter ? nil : game.selectedWord,
            categoryName: game.shouldShowCategory(to: player) ? category?.name : nil,
            clue: game.shouldShowClue(to: player) ? game.selectedClue : nil
        )
        guard stage != .cards else { return snapshot }

        snapshot.startingPlayerName = game.startingPlayer?.name
        snapshot.publicCategory = game.isCategoryPublic ? category : nil
        if stage == .impostersRevealed || stage == .wordRevealed {
            snapshot.imposterNames = game.imposters.map(\.name)
        }
        if stage == .wordRevealed {
            snapshot.wordReveal = NearbySnapshot.WordReveal(
                word: game.selectedWord,
                category: category,
                clue: game.wasClueShown ? game.selectedClue : nil
            )
        }
        return snapshot
    }
}
