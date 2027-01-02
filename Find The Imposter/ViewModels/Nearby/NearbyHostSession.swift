//
//  NearbyHostSession.swift
//  Find The Imposter
//

import Foundation

/// Runs a nearby game on the host's phone.
///
/// The host deals with the same rules as the pass-the-phone game (`GameViewModel`) and
/// sends every phone a snapshot of its own. A phone holds one player or several who pass it around.
@Observable
final class NearbyHostSession {
    private struct Phone {
        let id: UUID
        /// Known only to this phone; nil for the host's
        var token: UUID?
        var isConnected: Bool

        var isHost: Bool { token == nil }
    }

    private struct Seat {
        /// Known to everyone at the table
        let id: UUID
        /// The first seat with a phone's ID belongs to its owner, the others share it
        var phoneID: UUID
        var name: String
        /// Left on purpose during a round; the seat goes when the round is over
        var hasLeft = false
        var hasSeenCard = false
    }

    /// Why a round cannot start yet
    enum BeginIssue: Equatable {
        case openSpots(Int)
        case disconnected([String])
        case settings(GameViewModel.GameStartValidation)

        var message: String? {
            switch self {
            case .openSpots(let count):
                return count == 1 ? "1 spot is still open" : "\(count) spots are still open"
            case .disconnected(let names):
                return "Waiting for \(names.formatted()) to reconnect. Remove them to start now."
            case .settings(let validation):
                return validation.message
            }
        }
    }

    /// The code has only four digits, so nobody may try them all
    static let maxWrongCodesPerMinute = 10
    /// A phone says hello as soon as it is connected
    static let maxSilentLinks = 24
    static let helloTimeout: TimeInterval = 10

    let code: String
    let gameID: String
    private(set) var serviceState: NearbyServiceState = .starting
    private(set) var stage: NearbySnapshot.Stage = .lobby
    /// How many players the host expects, joined or not
    private(set) var playerCount = Constants.minPlayers
    /// Why the last player the host tried to add is not in the game
    private(set) var notice: String?

    private let game: GameViewModel
    private let advertiser: NearbyAdvertiser
    private let now: () -> Date
    private let schedule: NearbyScheduler
    private var phones: [Phone]
    private var seats: [Seat]
    private var round = 0

    /// Connections that have not said hello yet
    @ObservationIgnored private var newLinks: [ObjectIdentifier: NearbyLink] = [:]
    /// By phone ID
    @ObservationIgnored private var links: [UUID: NearbyLink] = [:]
    /// When phones sent a wrong code in the last minute
    @ObservationIgnored private var wrongCodeTimes: [Date] = []

    init(
        game: GameViewModel,
        hostName: String,
        advertiser: NearbyAdvertiser,
        code: String = NearbyProtocol.makeCode(),
        gameID: String = UUID().uuidString,
        now: @escaping () -> Date = { Date() },
        schedule: @escaping NearbyScheduler = NearbyTimer.mainQueue
    ) {
        self.game = game
        self.advertiser = advertiser
        self.code = code
        self.gameID = gameID
        self.now = now
        self.schedule = schedule
        let phone = Phone(id: UUID(), token: nil, isConnected: true)
        phones = [phone]
        seats = [Seat(id: UUID(), phoneID: phone.id, name: hostName)]

        advertiser.onStateChange = { [weak self] in self?.serviceState = $0 }
        advertiser.onLink = { [weak self] in self?.accept($0) }
        // Without this, a host who never opened the settings has no category selected
        game.settings.initializeCategoriesIfNeeded(allIds: Set(game.wordDataService.categories.map(\.id)))
        game.imposterCount = 1
        syncPlayers()
        advertise()
    }

    // MARK: - State for the screen

    /// What the host's phone shows
    var snapshot: NearbySnapshot {
        snapshot(for: phones[0])
    }

    /// The host cannot expect fewer players than there already are
    var playerCountRange: ClosedRange<Int> {
        max(Constants.minPlayers, seats.count)...Constants.maxPlayers
    }

    private var openSpots: Int {
        max(0, playerCount - seats.count)
    }

    var beginIssue: BeginIssue? {
        if openSpots > 0 { return .openSpots(openSpots) }
        let missing = seats.filter { !$0.hasLeft && !isConnected($0) }.map(\.name)
        if !missing.isEmpty { return .disconnected(missing) }
        let validation = game.gameStartValidation
        return validation == .ready ? nil : .settings(validation)
    }

    // MARK: - Host actions

    /// Deals new cards, from the lobby or straight after a finished round
    func beginRound() {
        guard stage == .lobby || stage == .wordRevealed else { return }
        removeSeatsOfLeavers()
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
        notice = nil
        stage = .cards
        broadcast()
    }

    /// A player on the host's phone has looked at their card
    func sawCard(playerID: UUID) {
        markCardSeen(seatID: playerID, phoneID: phones[0].id, round: round)
    }

    /// Starts the round even though someone has not looked at their card
    func startPlaying() {
        guard stage == .cards else { return }
        startDebate()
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
        removeSeatsOfLeavers()
        for index in seats.indices {
            seats[index].hasSeenCard = false
        }
        stage = .lobby
        game.clearRound()
        syncPlayers()
        broadcast()
    }

    func setPlayerCount(_ count: Int) {
        guard stage == .lobby else { return }
        playerCount = min(max(count, playerCountRange.lowerBound), playerCountRange.upperBound)
        syncPlayers()
        broadcast()
    }

    /// Adds a player who shares the host's phone
    func addPlayer(name: String) {
        notice = addPlayer(name: name, phoneID: phones[0].id)?.message
    }

    func clearNotice() {
        notice = nil
    }

    /// Removing a phone's owner removes the phone, with everyone on it. Players whose phone
    /// is gone are not waited for any more, so the game can start without them.
    func removePlayer(id: UUID) {
        guard stage == .lobby, let seat = seats.first(where: { $0.id == id }), seat.id != seats[0].id else { return }
        let wasConnected = isConnected(seat)
        let seatCount = seats.count
        if isPhoneOwner(seat) {
            if let link = links.removeValue(forKey: seat.phoneID) {
                send(.removed, over: link)
                close(link)
            }
            removePhone(id: seat.phoneID)
        } else {
            seats.removeAll { $0.id == id }
        }
        if !wasConnected {
            playerCount = max(Constants.minPlayers, playerCount - (seatCount - seats.count))
        }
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
        for phoneID in oldLinks.keys {
            setConnected(false, phoneID: phoneID)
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
        guard newLinks.count < Self.maxSilentLinks else { return close(link) }
        let linkID = ObjectIdentifier(link)
        newLinks[linkID] = link
        schedule(Self.helloTimeout) { [weak self, weak link] in
            guard let self, let link, self.newLinks[linkID] === link else { return }
            self.newLinks[linkID] = nil
            self.close(link)
        }
        link.onMessage = { [weak self, weak link] data in
            guard let self, let link,
                  case .hello(let version, let code, let token, let name, let isReconnecting)?
                    = NearbyProtocol.decode(GuestMessage.self, from: data)
            else { return }
            self.newLinks[linkID] = nil
            guard version == NearbyProtocol.version else { return self.reject(link, .differentVersion) }
            self.welcome(link, code: code, token: token, name: name, isReconnecting: isReconnecting)
        }
        link.onStateChange = { [weak self] state in
            if state != .ready { self?.newLinks[linkID] = nil }
        }
    }

    private func welcome(_ link: NearbyLink, code: String, token: UUID, name: String, isReconnecting: Bool) {
        if let phone = phones.first(where: { $0.token == token }) {
            return connect(phoneID: phone.id, over: link)
        }
        if let rejection = check(code) { return reject(link, rejection) }
        // The host removed this phone while it was away. Its player can still join again.
        guard !isReconnecting else {
            send(.removed, over: link)
            return close(link)
        }

        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard isValidName(name) else { return reject(link, .invalidName) }

        if let index = seats.firstIndex(where: { isSameName($0.name, name) }) {
            return claimSeat(at: index, token: token, link: link)
        }
        guard stage == .lobby else { return reject(link, .roundInProgress) }
        guard seats.count < Constants.maxPlayers else { return reject(link, .gameFull) }

        let phone = Phone(id: UUID(), token: token, isConnected: true)
        phones.append(phone)
        seats.append(Seat(id: UUID(), phoneID: phone.id, name: name))
        // One more phone than the host expected is welcome too
        playerCount = max(playerCount, seats.count)
        syncPlayers()
        connect(phoneID: phone.id, over: link)
    }

    private func check(_ code: String) -> NearbyRejection? {
        let time = now()
        wrongCodeTimes.removeAll { time.timeIntervalSince($0) >= 60 }
        guard wrongCodeTimes.count < Self.maxWrongCodesPerMinute else { return .tooManyWrongCodes }
        guard code != self.code else { return nil }
        wrongCodeTimes.append(time)
        return .wrongCode
    }

    /// A phone the host does not know asks for a name that is already in the game
    private func claimSeat(at index: Int, token: UUID, link: NearbyLink) {
        let seat = seats[index]
        guard let phoneIndex = phones.firstIndex(where: { $0.id == seat.phoneID }) else { return }
        let isConnected = phones[phoneIndex].isConnected

        if isPhoneOwner(seat) {
            // The app was closed and opened again, so the phone comes back with a new token
            guard !isConnected else { return reject(link, .nameTaken) }
            phones[phoneIndex].token = token
            connect(phoneID: seat.phoneID, over: link)
        } else {
            // Someone who shared a phone has their own now. During a round their card is on
            // the shared phone, so they can only take it along once that phone is gone.
            guard stage == .lobby || !isConnected else { return reject(link, .nameTaken) }
            let phone = Phone(id: UUID(), token: token, isConnected: true)
            phones.append(phone)
            seats[index].phoneID = phone.id
            connect(phoneID: phone.id, over: link)
        }
    }

    private func connect(phoneID: UUID, over link: NearbyLink) {
        if let oldLink = links[phoneID] { close(oldLink) }
        links[phoneID] = link
        setConnected(true, phoneID: phoneID)
        for index in seats.indices where seats[index].phoneID == phoneID {
            seats[index].hasLeft = false
        }

        link.onMessage = { [weak self] data in
            guard let message = NearbyProtocol.decode(GuestMessage.self, from: data) else { return }
            self?.received(message, from: phoneID)
        }
        link.onStateChange = { [weak self] state in
            guard let self, state != .ready else { return }
            self.links[phoneID] = nil
            self.setConnected(false, phoneID: phoneID)
            self.broadcast()
        }
        broadcast()
    }

    private func received(_ message: GuestMessage, from phoneID: UUID) {
        switch message {
        case .hello:
            break
        case .addPlayer(let name):
            if let problem = addPlayer(name: name, phoneID: phoneID), let link = links[phoneID] {
                send(.playerNotAdded(problem), over: link)
            }
        case .removePlayer(let id):
            guard let seat = seats.first(where: { $0.id == id }), seat.phoneID == phoneID, !isPhoneOwner(seat) else { return }
            removePlayer(id: id)
        case .sawCard(let round, let playerID):
            markCardSeen(seatID: playerID, phoneID: phoneID, round: round)
        case .leave:
            phoneLeft(phoneID: phoneID)
        }
    }

    private func phoneLeft(phoneID: UUID) {
        if let link = links.removeValue(forKey: phoneID) { close(link) }
        if stage == .lobby {
            removePhone(id: phoneID)
            syncPlayers()
        } else {
            setConnected(false, phoneID: phoneID)
            for index in seats.indices where seats[index].phoneID == phoneID {
                seats[index].hasLeft = true
            }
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

    private func setConnected(_ isConnected: Bool, phoneID: UUID) {
        guard let index = phones.firstIndex(where: { $0.id == phoneID }) else { return }
        phones[index].isConnected = isConnected
    }

    private func isConnected(_ seat: Seat) -> Bool {
        phones.first { $0.id == seat.phoneID }?.isConnected ?? false
    }

    // MARK: - Seats

    /// Returns why the player could not be added, or nil
    @discardableResult
    private func addPlayer(name: String, phoneID: UUID) -> NearbyRejection? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard stage == .lobby else { return .roundInProgress }
        guard isValidName(name) else { return .invalidName }
        guard !seats.contains(where: { isSameName($0.name, name) }) else { return .nameTaken }
        guard openSpots > 0 else { return .noOpenSpot }

        seats.append(Seat(id: UUID(), phoneID: phoneID, name: name))
        syncPlayers()
        broadcast()
        return nil
    }

    private func removePhone(id: UUID) {
        seats.removeAll { $0.phoneID == id }
        phones.removeAll { $0.id == id }
    }

    /// The next round goes on with fewer players instead of waiting for someone who left
    private func removeSeatsOfLeavers() {
        let leavers = seats.filter(\.hasLeft)
        guard !leavers.isEmpty else { return }
        for seat in leavers {
            removePhone(id: seat.phoneID)
        }
        playerCount = max(Constants.minPlayers, playerCount - leavers.count)
    }

    private func isPhoneOwner(_ seat: Seat) -> Bool {
        seats.first { $0.phoneID == seat.phoneID }?.id == seat.id
    }

    private func isValidName(_ name: String) -> Bool {
        !name.isEmpty && name.count <= Constants.maxPlayerNameLength
    }

    private func isSameName(_ first: String, _ second: String) -> Bool {
        first.localizedCaseInsensitiveCompare(second) == .orderedSame
    }

    // MARK: - Round

    private func markCardSeen(seatID: UUID, phoneID: UUID, round: Int) {
        guard stage == .cards, round == self.round,
              let index = seats.firstIndex(where: { $0.id == seatID && $0.phoneID == phoneID }) else { return }
        seats[index].hasSeenCard = true
        startPlayingIfEveryoneIsReady()
        broadcast()
    }

    private func startPlayingIfEveryoneIsReady() {
        guard stage == .cards, seats.allSatisfy({ $0.hasSeenCard || $0.hasLeft }) else { return }
        startDebate()
    }

    private func startDebate() {
        // The starting player was drawn with the cards and may have left since
        let present = seats.indices.filter { !seats[$0].hasLeft }
        if !present.contains(game.startingPlayerIndex), let index = present.randomElement() {
            game.startingPlayerIndex = index
        }
        stage = .playing
    }

    /// Keeps the shared game rules (imposter limit, dealing) on the same players as the seats.
    /// Open spots count for the imposter limit; a round only starts once there are none.
    private func syncPlayers() {
        game.players = seats.map { Player(id: $0.id, name: $0.name) }
            + (0..<openSpots).map { _ in Player(name: "") }
        game.imposterCount = min(game.imposterCount, game.maxImposters)
    }

    // MARK: - Snapshots

    private func broadcast() {
        for phone in phones {
            guard let link = links[phone.id] else { continue }
            send(.snapshot(snapshot(for: phone)), over: link)
        }
    }

    private func member(for seat: Seat) -> NearbySnapshot.Member {
        let owner = seats.first { $0.phoneID == seat.phoneID }
        return NearbySnapshot.Member(
            id: seat.id,
            name: seat.name,
            isHost: seat.id == seats[0].id,
            phoneOwnerID: owner?.id ?? seat.id,
            isConnected: isConnected(seat),
            hasLeft: seat.hasLeft,
            hasSeenCard: seat.hasSeenCard
        )
    }

    private func send(_ message: HostMessage, over link: NearbyLink) {
        guard let data = NearbyProtocol.encode(message) else { return }
        link.send(data)
    }

    private func snapshot(for phone: Phone) -> NearbySnapshot {
        var snapshot = NearbySnapshot(
            stage: stage,
            round: round,
            yours: seats.filter { $0.phoneID == phone.id }.map(\.id),
            members: seats.map(member(for:)),
            openSpots: stage == .lobby ? openSpots : 0,
            imposterCount: stage == .lobby ? game.imposterCount : game.imposters.count
        )
        guard stage != .lobby else { return snapshot }

        let category = game.selectedCategory.map {
            NearbySnapshot.CategoryLabel(name: $0.name, icon: $0.icon)
        }
        snapshot.cards = game.players.filter { snapshot.yours.contains($0.id) }.map { player in
            NearbySnapshot.Card(
                playerID: player.id,
                isImposter: player.isImposter,
                word: player.isImposter ? nil : game.selectedWord,
                categoryName: game.shouldShowCategory(to: player) ? category?.name : nil,
                clue: game.shouldShowClue(to: player) ? game.selectedClue : nil
            )
        }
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
