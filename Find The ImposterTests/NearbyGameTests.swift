import XCTest
@testable import Find_The_Imposter

final class NearbyGameTests: XCTestCase {
    private var network: FakeNearbyNetwork!
    private var scheduler: FakeScheduler!
    private var game: GameViewModel!

    override func setUp() {
        super.setUp()
        network = FakeNearbyNetwork()
        scheduler = FakeScheduler()
        game = makeGame()
    }

    override func tearDown() {
        network = nil
        scheduler = nil
        game = nil
        super.tearDown()
    }

    // MARK: - Joining

    func testAFreshInstallCanHostWithoutOpeningTheSettings() {
        XCTAssertTrue(game.settings.selectedCategoryIds.isEmpty)
        let host = makeHost()
        let guests = [join("Blair"), join("Casey")]

        XCTAssertNil(host.beginIssue)
        XCTAssertEqual(guests.map(\.status), [.joined, .joined])
        XCTAssertEqual(host.snapshot.members.map(\.name), ["Alex", "Blair", "Casey"])
        XCTAssertEqual(guests[0].snapshot?.members, host.snapshot.members)
    }

    func testTheWrongCodeKeepsThePlayerOutAndCanBeCorrected() {
        let host = makeHost()
        let guest = makeGuest("Blair")
        let listing = guest.games[0]

        guest.join(listing, code: "0000")
        XCTAssertEqual(guest.status, .browsing)
        XCTAssertEqual(guest.notice, NearbyRejection.wrongCode.message)
        XCTAssertEqual(guest.games, [listing])
        XCTAssertEqual(host.snapshot.members.count, 1)

        guest.join(listing, code: host.code)
        XCTAssertEqual(guest.status, .joined)
        XCTAssertNil(guest.notice)
    }

    func testTakenNamesAreRejectedWhateverTheirCase() {
        let host = makeHost()
        let guest = join(" aLEX ")

        XCTAssertEqual(guest.status, .browsing)
        XCTAssertEqual(guest.notice, NearbyRejection.nameTaken.message)
        XCTAssertEqual(host.snapshot.members.count, 1)
    }

    func testTheHostChecksCodesNamesAndVersionsItself() {
        let host = makeHost()
        let tooLong = String(repeating: "a", count: Constants.maxPlayerNameLength + 1)

        XCTAssertEqual(hello(name: "Blair", code: ""), .rejected(.wrongCode))
        XCTAssertEqual(hello(name: "  "), .rejected(.invalidName))
        XCTAssertEqual(hello(name: tooLong), .rejected(.invalidName))
        XCTAssertEqual(hello(name: "Blair", version: NearbyProtocol.version + 1), .rejected(.differentVersion))
        XCTAssertEqual(host.snapshot.members.count, 1)
    }

    func testTheGameStopsAtTwelvePlayers() {
        let host = makeHost()
        let guests = (2...Constants.maxPlayers).map { join("Player \($0)") }
        XCTAssertTrue(guests.allSatisfy { $0.status == .joined })

        let extra = join("One Too Many")
        XCTAssertEqual(extra.notice, NearbyRejection.gameFull.message)
        XCTAssertEqual(host.snapshot.members.count, Constants.maxPlayers)
    }

    func testNobodyNewJoinsDuringARound() {
        let (host, _) = startRound()
        let late = join("Late")

        XCTAssertEqual(late.notice, NearbyRejection.roundInProgress.message)
        XCTAssertEqual(host.snapshot.members.count, 3)
    }

    func testTheHostCanRemoveAPlayerInTheLobby() throws {
        let host = makeHost()
        let guest = join("Blair")
        let seat = try XCTUnwrap(guest.snapshot?.you)

        host.removePlayer(id: seat)
        XCTAssertEqual(guest.status, .browsing)
        XCTAssertNil(guest.snapshot)
        XCTAssertNotNil(guest.notice)
        XCTAssertEqual(host.snapshot.members.map(\.name), ["Alex"])
    }

    func testBeginningNeedsThreeConnectedPlayers() {
        let host = makeHost()
        join("Blair")
        XCTAssertEqual(host.beginIssue, .notEnoughPlayers)
        host.beginRound()
        XCTAssertEqual(host.stage, .lobby)

        join("Casey")
        XCTAssertNil(host.beginIssue)

        network.hostLinks[1].drop()
        XCTAssertEqual(host.beginIssue, .disconnected(["Casey"]))
    }

    // MARK: - Dealing

    func testEveryPhoneGetsItsOwnCardAndOneSharedWord() {
        let (host, guests) = startRound()
        let cards = [host.snapshot.card] + guests.map { $0.snapshot?.card }

        XCTAssertEqual(cards.compactMap { $0 }.count, 3)
        XCTAssertEqual(cards.filter { $0?.isImposter == true }.count, 1)
        let words = cards.filter { $0?.isImposter == false }.map { $0?.word }
        XCTAssertEqual(words, [game.selectedWord, game.selectedWord])
        XCTAssertNil(cards.first { $0?.isImposter == true }??.word)
    }

    /// The word must not be on an imposter's phone at all, not just hidden on its screen
    func testNothingSentToAnImposterHoldsTheWordBeforeTheReveal() throws {
        game.settings.clueMode = .imposters
        game.settings.categoryMode = .everyone
        for _ in 0..<20 {
            network = FakeNearbyNetwork()
            game = makeGame()
            let (host, guests) = startRound()
            finishLooking(host, guests)
            host.endRound()
            host.revealImposters()

            for (guest, link) in zip(guests, network.hostLinks) where guest.snapshot?.card?.isImposter == true {
                let snapshots = link.sent.compactMap { data -> NearbySnapshot? in
                    guard case .snapshot(let snapshot)? = NearbyProtocol.decode(HostMessage.self, from: data) else { return nil }
                    return snapshot
                }
                XCTAssertFalse(snapshots.isEmpty)
                XCTAssertTrue(snapshots.allSatisfy { $0.card?.word == nil && $0.wordReveal == nil })
                XCTAssertTrue(snapshots.filter { $0.stage == .cards || $0.stage == .playing }.allSatisfy { $0.imposterNames == nil })
            }

            host.revealWord()
            for guest in guests {
                XCTAssertEqual(guest.snapshot?.wordReveal?.word, game.selectedWord)
            }
            host.close()
        }
    }

    func testHintsFollowTheHostsSettings() throws {
        game.settings.clueMode = .imposters
        game.settings.categoryMode = .everyone
        let (host, guests) = startRound()
        let snapshots = [host.snapshot] + guests.compactMap(\.snapshot)
        let category = try XCTUnwrap(game.selectedCategory)

        for snapshot in snapshots {
            let card = try XCTUnwrap(snapshot.card)
            XCTAssertEqual(card.categoryName, category.name)
            XCTAssertEqual(card.clue, card.isImposter ? game.selectedClue : nil)
            XCTAssertNil(snapshot.startingPlayerName, "Who starts is announced after the cards")
        }

        finishLooking(host, guests)
        XCTAssertEqual(guests[0].snapshot?.publicCategory?.name, category.name)
        XCTAssertEqual(guests[0].snapshot?.startingPlayerName, game.startingPlayer?.name)
    }

    func testTheDebateStartsOnceEveryoneHasSeenTheirCard() {
        let (host, guests) = startRound()

        host.hostSawCard()
        guests[0].sawCard()
        XCTAssertEqual(host.stage, .cards)
        XCTAssertEqual(host.snapshot.playersStillLooking.map(\.name), ["Casey"])

        guests[1].sawCard()
        XCTAssertEqual(host.stage, .playing)
        XCTAssertEqual(guests.map { $0.snapshot?.stage }, [.playing, .playing])
    }

    func testEveryPhoneFollowsTheRevealsAndTheNextRound() {
        let (host, guests) = startRound()
        finishLooking(host, guests)

        host.revealWord()
        XCTAssertEqual(host.stage, .playing, "Reveals happen in order")

        host.endRound()
        XCTAssertEqual(guests[0].snapshot?.stage, .ended)
        XCTAssertNil(guests[0].snapshot?.imposterNames)

        host.revealImposters()
        XCTAssertEqual(guests[0].snapshot?.imposterNames, game.imposters.map(\.name))
        XCTAssertNil(guests[0].snapshot?.wordReveal)

        host.revealWord()
        host.beginRound()
        XCTAssertEqual(guests.map { $0.snapshot?.stage }, [.cards, .cards])
        XCTAssertEqual(guests.map { $0.snapshot?.round }, [2, 2])
        XCTAssertEqual(guests.map { $0.snapshot?.hasSeenOwnCard }, [false, false])
    }

    func testGoingBackToTheLobbyClearsTheSecret() {
        let (host, guests) = startRound()
        finishLooking(host, guests)
        host.endRound()
        host.revealImposters()
        host.revealWord()

        host.backToLobby()
        XCTAssertEqual(game.selectedWord, "")
        XCTAssertNil(guests[0].snapshot?.card)
        XCTAssertNil(guests[0].snapshot?.wordReveal)
        XCTAssertEqual(join("Dana").status, .joined)
    }

    // MARK: - Dropped connections

    func testADroppedPhoneGetsItsSeatAndCardBack() throws {
        let (host, guests) = startRound()
        let before = try XCTUnwrap(guests[0].snapshot)

        network.hostLinks[0].drop()
        XCTAssertFalse(host.snapshot.members[1].isConnected)
        network.guestLinks[0].drop()
        scheduler.runAll()

        XCTAssertEqual(guests[0].status, .joined)
        XCTAssertEqual(guests[0].snapshot?.you, before.you)
        XCTAssertEqual(guests[0].snapshot?.card, before.card)
        XCTAssertTrue(host.snapshot.members[1].isConnected)
        XCTAssertEqual(host.snapshot.members.count, 3)
    }

    func testReadyTappedWhileDisconnectedStillCounts() {
        let (host, guests) = startRound()
        host.hostSawCard()
        guests[1].sawCard()

        network.advertised = nil
        network.guestLinks[0].drop()
        network.hostLinks[0].drop()
        XCTAssertEqual(guests[0].status, .reconnecting)
        guests[0].sawCard()
        XCTAssertEqual(guests[0].snapshot?.hasSeenOwnCard, true)
        XCTAssertEqual(host.stage, .cards)

        host.resumeFromBackground()
        scheduler.runAll()
        XCTAssertEqual(host.stage, .playing)
        XCTAssertEqual(guests[0].snapshot?.stage, .playing)
    }

    func testEveryoneReconnectsAfterTheHostReturnsFromTheBackground() {
        let (host, guests) = startRound()
        host.resumeFromBackground()
        scheduler.runAll()

        XCTAssertEqual(guests.map(\.status), [.joined, .joined])
        XCTAssertTrue(host.snapshot.members.allSatisfy(\.isConnected))
        finishLooking(host, guests)
        XCTAssertEqual(host.stage, .playing)
    }

    func testAPlayerWhoReopensTheAppTakesTheirSeatBack() {
        let (host, guests) = startRound()
        let card = guests[0].snapshot?.card
        network.hostLinks[0].drop()

        let reopened = join("blair")
        XCTAssertEqual(reopened.status, .joined)
        XCTAssertEqual(reopened.snapshot?.card, card)
        XCTAssertEqual(host.snapshot.members.count, 3)
    }

    func testAPlayerWhoLeavesDoesNotHoldUpTheRound() {
        let host = makeHost()
        let guests = ["Blair", "Casey", "Dana"].map { join($0) }
        host.beginRound()
        host.hostSawCard()
        guests[0].sawCard()
        guests[1].sawCard()
        XCTAssertEqual(host.stage, .cards)

        guests[2].leave()
        XCTAssertEqual(host.stage, .playing)
        XCTAssertEqual(host.snapshot.members.count, 4, "The seat stays until the round is over")

        host.endRound()
        host.revealImposters()
        host.revealWord()
        host.beginRound()
        XCTAssertEqual(host.stage, .cards)
        XCTAssertEqual(host.snapshot.members.map(\.name), ["Alex", "Blair", "Casey"])
    }

    func testPlayAgainWithTooFewPlayersReturnsToTheLobby() {
        let (host, guests) = startRound()
        finishLooking(host, guests)
        host.endRound()
        host.revealImposters()
        host.revealWord()
        guests[1].leave()

        host.beginRound()
        XCTAssertEqual(host.stage, .lobby)
        XCTAssertEqual(guests[0].snapshot?.stage, .lobby)
        XCTAssertEqual(host.beginIssue, .notEnoughPlayers)
    }

    func testFewerPlayersLowerTheImposterCount() {
        let host = makeHost()
        let guests = (2...6).map { join("Player \($0)") }
        game.imposterCount = 2
        host.settingsChanged()
        XCTAssertEqual(guests[0].snapshot?.imposterCount, 2)

        guests[4].leave()
        XCTAssertEqual(game.imposterCount, 1)
        XCTAssertEqual(guests[0].snapshot?.imposterCount, 1)
    }

    func testTheHostEndingTheGameTellsEveryone() {
        let (host, guests) = startRound()
        host.close()

        XCTAssertEqual(guests.map(\.status), [.browsing, .browsing])
        XCTAssertTrue(guests.allSatisfy { $0.snapshot == nil && $0.notice != nil && $0.games.isEmpty })
    }

    func testReturningHomeEndsTheNearbyGame() {
        game.startNearbyGame()
        XCTAssertEqual(game.gamePhase, .nearby)
        XCTAssertNotNil(game.nearbyGame)

        game.returnHome()
        XCTAssertEqual(game.gamePhase, .home)
        XCTAssertNil(game.nearbyGame)
        XCTAssertTrue(game.players.isEmpty)
    }

    // MARK: - Message framing

    func testMessagesSurviveBeingSplitAndJoinedInTransit() {
        let messages = [Data("one".utf8), Data(), Data(repeating: 7, count: 5000)]
        let stream = messages.map(NearbyFrameBuffer.frame).reduce(Data(), +)

        for chunkSize in [1, 3, 1000, stream.count] {
            var buffer = NearbyFrameBuffer()
            var received: [Data] = []
            for start in stride(from: 0, to: stream.count, by: chunkSize) {
                received += buffer.append(stream[start..<min(start + chunkSize, stream.count)]) ?? []
            }
            XCTAssertEqual(received, messages, "chunks of \(chunkSize)")
        }
    }

    func testAnOversizedMessageIsRefused() {
        var buffer = NearbyFrameBuffer()
        XCTAssertNil(buffer.append(Data([0xFF, 0xFF, 0xFF, 0xFF, 0])))
    }

    // MARK: - Helpers

    private func makeHost() -> NearbyHostSession {
        NearbyHostSession(game: game, hostName: "Alex", advertiser: network.makeAdvertiser(), code: "4821")
    }

    private func makeGuest(_ name: String) -> NearbyGuestSession {
        NearbyGuestSession(name: name, browser: network.makeBrowser(), schedule: scheduler.schedule)
    }

    @discardableResult
    private func join(_ name: String) -> NearbyGuestSession {
        let guest = makeGuest(name)
        if let listing = guest.games.first {
            guest.join(listing, code: "4821")
        } else {
            XCTFail("No game is visible to \(name)")
        }
        return guest
    }

    private func startRound() -> (NearbyHostSession, [NearbyGuestSession]) {
        let host = makeHost()
        let guests = [join("Blair"), join("Casey")]
        host.beginRound()
        XCTAssertEqual(host.stage, .cards)
        return (host, guests)
    }

    private func finishLooking(_ host: NearbyHostSession, _ guests: [NearbyGuestSession]) {
        host.hostSawCard()
        guests.forEach { $0.sawCard() }
    }

    /// Says hello over a bare connection and returns the host's answer
    private func hello(name: String, code: String = "4821", version: Int = NearbyProtocol.version) -> HostMessage? {
        let link = network.connect()
        var answer: HostMessage?
        link.onMessage = { answer = NearbyProtocol.decode(HostMessage.self, from: $0) }
        if let data = NearbyProtocol.encode(GuestMessage.hello(version: version, code: code, token: UUID(), name: name)) {
            link.send(data)
        }
        return answer
    }

    private func makeGame() -> GameViewModel {
        let defaults = makeDefaults()
        let settings = GameSettings(defaults: defaults)
        settings.soundEnabled = false
        settings.hapticsEnabled = false
        return GameViewModel(settings: settings, customWordService: CustomWordService(defaults: defaults))
    }
}
