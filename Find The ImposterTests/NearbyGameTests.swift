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

    func testNobodyCanTryAllTheCodes() {
        var now = Date(timeIntervalSince1970: 0)
        let host = NearbyHostSession(
            game: game, hostName: "Alex", advertiser: network.makeAdvertiser(), code: "4821", now: { now }
        )
        let blair = join("Blair")
        for number in 0..<NearbyHostSession.maxWrongCodesPerMinute {
            XCTAssertEqual(hello(name: "Casey", code: "000\(number)"), .rejected(.wrongCode))
        }
        XCTAssertEqual(hello(name: "Casey"), .rejected(.tooManyWrongCodes), "Not even the right code works now")

        network.guestLinks[0].drop()
        network.hostLinks[0].drop()
        scheduler.runAll()
        XCTAssertEqual(blair.status, .joined, "A phone that is in the game still gets back in")

        now += 60
        XCTAssertEqual(join("Casey").status, .joined)
        XCTAssertEqual(host.snapshot.members.count, 3)
    }

    func testConnectionsThatNeverSayHelloAreClosed() {
        let host = makeHost()
        let silent = (0..<NearbyHostSession.maxSilentLinks).map { _ in network.connect() }
        XCTAssertTrue(silent.allSatisfy { !$0.isClosed })
        XCTAssertTrue(network.connect().isClosed, "One too many")

        scheduler.runAll()
        XCTAssertTrue(silent.allSatisfy(\.isClosed))
        let blair = join("Blair")
        scheduler.runAll()
        XCTAssertEqual(blair.status, .joined, "Whoever said hello stays")
        XCTAssertEqual(host.snapshot.members.count, 2)
    }

    func testAGameThatEndedMeanwhileIsNotListedAfterTheBackground() {
        let host = makeHost()
        let browser = network.makeBrowser()
        let guest = NearbyGuestSession(name: "Blair", browser: browser, schedule: scheduler.schedule)
        XCTAssertEqual(guest.games.count, 1)

        browser.stop()
        host.close()
        guest.resumeFromBackground()
        XCTAssertEqual(guest.games, [])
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
        let seat = try XCTUnwrap(guest.snapshot?.yours.first)

        host.removePlayer(id: seat)
        XCTAssertEqual(guest.status, .browsing)
        XCTAssertNil(guest.snapshot)
        XCTAssertNotNil(guest.notice)
        XCTAssertEqual(host.snapshot.members.map(\.name), ["Alex"])
    }

    func testBeginningNeedsThreeConnectedPlayers() {
        let host = makeHost()
        XCTAssertEqual(host.beginIssue, .openSpots(2))
        join("Blair")
        XCTAssertEqual(host.beginIssue, .openSpots(1))
        host.beginRound()
        XCTAssertEqual(host.stage, .lobby)

        join("Casey")
        XCTAssertNil(host.beginIssue)

        network.hostLinks[1].drop()
        XCTAssertEqual(host.beginIssue, .disconnected(["Casey"]))
    }

    func testAMissingPlayerCanBeRemovedToStartWithoutThem() throws {
        let host = makeHost()
        host.setPlayerCount(5)
        let guests = [join("Blair"), join("Casey")]
        guests[0].addPlayer(name: "Eli")
        host.addPlayer(name: "Dana")

        network.hostLinks[1].drop()
        XCTAssertEqual(host.beginIssue, .disconnected(["Casey"]))
        host.removePlayer(id: try XCTUnwrap(host.snapshot.members.first { $0.name == "Casey" }).id)
        XCTAssertEqual(host.playerCount, 4)
        XCTAssertNil(host.beginIssue)
    }

    func testAPhoneRemovedWhileItWasAwayDoesNotComeBackByItself() throws {
        let host = makeHost()
        let guests = [join("Blair"), join("Casey")]
        let listing = try XCTUnwrap(network.advertised)
        network.advertised = nil
        network.guestLinks[0].drop()
        network.hostLinks[0].drop()
        host.removePlayer(id: try XCTUnwrap(host.snapshot.members.first { $0.name == "Blair" }).id)

        network.advertised = listing
        guests[0].resumeFromBackground()
        XCTAssertEqual(guests[0].status, .browsing)
        XCTAssertEqual(guests[0].notice, "The host removed you from the game.")
        XCTAssertEqual(host.snapshot.members.map(\.name), ["Alex", "Casey"])

        guests[0].join(listing, code: host.code)
        XCTAssertEqual(guests[0].status, .joined, "Joining again on purpose works")
    }

    // MARK: - Dealing

    func testEveryPhoneGetsItsOwnCardAndOneSharedWord() {
        let (host, guests) = startRound()
        let cards = [host.snapshot.cards.first] + guests.map { $0.snapshot?.cards.first }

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

            for (guest, link) in zip(guests, network.hostLinks) where guest.snapshot?.cards.first?.isImposter == true {
                let snapshots = link.sent.compactMap { data -> NearbySnapshot? in
                    guard case .snapshot(let snapshot)? = NearbyProtocol.decode(HostMessage.self, from: data) else { return nil }
                    return snapshot
                }
                XCTAssertFalse(snapshots.isEmpty)
                XCTAssertTrue(snapshots.allSatisfy { $0.cards.allSatisfy { $0.word == nil } && $0.wordReveal == nil })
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
            let card = try XCTUnwrap(snapshot.cards.first)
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

        look(host)
        look(guests[0])
        XCTAssertEqual(host.stage, .cards)
        XCTAssertEqual(host.snapshot.playersStillLooking.map(\.name), ["Casey"])

        look(guests[1])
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
        XCTAssertEqual(guests.map { $0.snapshot?.nextOwnPlayer?.name }, ["Blair", "Casey"])
    }

    func testGoingBackToTheLobbyClearsTheSecret() {
        let (host, guests) = startRound()
        finishLooking(host, guests)
        host.endRound()
        host.revealImposters()
        host.revealWord()

        host.backToLobby()
        XCTAssertEqual(game.selectedWord, "")
        XCTAssertEqual(guests[0].snapshot?.cards, [])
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
        XCTAssertEqual(guests[0].snapshot?.yours, before.yours)
        XCTAssertEqual(guests[0].snapshot?.cards, before.cards)
        XCTAssertTrue(host.snapshot.members[1].isConnected)
        XCTAssertEqual(host.snapshot.members.count, 3)
    }

    func testReadyTappedWhileDisconnectedStillCounts() {
        let (host, guests) = startRound()
        look(host)
        look(guests[1])

        network.advertised = nil
        network.guestLinks[0].drop()
        network.hostLinks[0].drop()
        XCTAssertEqual(guests[0].status, .reconnecting)
        look(guests[0])
        XCTAssertEqual(guests[0].snapshot?.nextOwnPlayer, nil)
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
        let cards = guests[0].snapshot?.cards
        network.hostLinks[0].drop()

        let reopened = join("blair")
        XCTAssertEqual(reopened.status, .joined)
        XCTAssertEqual(reopened.snapshot?.cards, cards)
        XCTAssertEqual(host.snapshot.members.count, 3)
    }

    func testAPlayerWhoLeavesDoesNotHoldUpTheRound() {
        let host = makeHost()
        let guests = ["Blair", "Casey", "Dana"].map { join($0) }
        host.beginRound()
        look(host)
        look(guests[0])
        look(guests[1])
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

    func testAPlayerWhoLeftBeforeTheDebateDoesNotStartIt() throws {
        let host = makeHost()
        let guests = (2...4).map { join("Player \($0)") }
        host.setPlayerCount(4)
        host.beginRound()
        game.startingPlayerIndex = 3
        guests[2].leave()
        look(host)
        guests.prefix(2).forEach(look)

        XCTAssertEqual(host.stage, .playing)
        XCTAssertTrue(["Alex", "Player 2", "Player 3"].contains(try XCTUnwrap(host.snapshot.startingPlayerName)))
        XCTAssertEqual(host.snapshot.members.filter(\.hasLeft).map(\.name), ["Player 4"])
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
        XCTAssertEqual(host.beginIssue, .openSpots(1))
    }

    func testFewerPlayersLowerTheImposterCount() {
        let host = makeHost()
        let guests = (2...6).map { join("Player \($0)") }
        game.imposterCount = 2
        host.settingsChanged()
        XCTAssertEqual(guests[0].snapshot?.imposterCount, 2)

        guests[4].leave()
        XCTAssertEqual(game.imposterCount, 2, "The host still expects six players")
        host.setPlayerCount(5)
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

    // MARK: - Shared phones

    func testOpenSpotsAreFilledFromAnyPhone() {
        let host = makeHost()
        host.setPlayerCount(6)
        let guests = [join("Blair"), join("Casey")]
        XCTAssertEqual(guests[0].snapshot?.openSpots, 3)
        XCTAssertEqual(host.beginIssue, .openSpots(3))

        host.addPlayer(name: "Dana")
        guests[0].addPlayer(name: " Eli ")
        guests[0].addPlayer(name: "Finn")
        XCTAssertNil(host.beginIssue)
        XCTAssertEqual(host.snapshot.ownMembers.map(\.name), ["Alex", "Dana"])
        XCTAssertEqual(guests[0].snapshot?.ownMembers.map(\.name), ["Blair", "Eli", "Finn"])
        XCTAssertEqual(guests[1].snapshot?.ownMembers.map(\.name), ["Casey"])
        XCTAssertEqual(guests[1].snapshot?.members.map(\.name), ["Alex", "Blair", "Casey", "Dana", "Eli", "Finn"])
        XCTAssertEqual(guests[1].snapshot?.members.map(\.isOnOwnPhone), [true, true, true, false, false, false])
    }

    func testOnePhoneCanHoldEveryone() {
        let host = makeHost()
        host.addPlayer(name: "Blair")
        host.addPlayer(name: "Casey")
        host.beginRound()

        XCTAssertEqual(host.snapshot.cards.count, 3)
        look(host)
        XCTAssertEqual(host.stage, .playing)
    }

    func testAPlayerWhoDoesNotFitIsNotAdded() {
        let host = makeHost()
        let guest = join("Blair")

        guest.addPlayer(name: "alex")
        XCTAssertEqual(guest.notice, NearbyRejection.nameTaken.message)
        guest.addPlayer(name: " ")
        XCTAssertEqual(guest.notice, NearbyRejection.invalidName.message)

        host.addPlayer(name: "Casey")
        guest.addPlayer(name: "Dana")
        XCTAssertEqual(guest.notice, NearbyRejection.noOpenSpot.message)
        XCTAssertEqual(guest.status, .joined)
        XCTAssertEqual(host.snapshot.members.map(\.name), ["Alex", "Blair", "Casey"])

        host.setPlayerCount(4)
        guest.addPlayer(name: "Dana")
        XCTAssertNil(guest.notice)
        XCTAssertEqual(guest.snapshot?.ownMembers.map(\.name), ["Blair", "Dana"])
    }

    func testTheHostHearsThatTheLastSpotWasTaken() {
        let host = makeHost()
        let guest = join("Blair")
        guest.addPlayer(name: "Eli")
        host.addPlayer(name: "Dana")
        XCTAssertEqual(host.notice, NearbyRejection.noOpenSpot.message)

        host.setPlayerCount(4)
        host.addPlayer(name: "Dana")
        XCTAssertNil(host.notice)
    }

    func testPlayersAddedDuringADroppedConnectionAreNotLost() throws {
        let host = makeHost()
        host.setPlayerCount(4)
        let guest = join("Blair")
        // The host is already out of reach, but neither phone has noticed
        network.hostLinks[0].onMessage = nil
        guest.addPlayer(name: "Casey")

        let listing = network.advertised
        network.advertised = nil
        network.guestLinks[0].drop()
        network.hostLinks[0].drop()
        XCTAssertEqual(guest.status, .reconnecting)
        guest.addPlayer(name: "Dana")
        guest.removePlayer(id: try XCTUnwrap(guest.snapshot?.yours.first))
        XCTAssertNotNil(guest.notice)

        network.advertised = listing
        guest.resumeFromBackground()
        XCTAssertEqual(guest.status, .joined)
        XCTAssertNil(guest.notice)
        XCTAssertEqual(host.snapshot.members.map(\.name), ["Alex", "Blair", "Casey", "Dana"])
    }

    func testThePlayerCountStaysBetweenThePlayersInTheGameAndTwelve() {
        let host = makeHost()
        (2...4).forEach { join("Player \($0)") }
        XCTAssertEqual(host.playerCount, 4, "An extra phone raises the count by itself")

        host.setPlayerCount(2)
        XCTAssertEqual(host.playerCount, 4)
        host.setPlayerCount(20)
        XCTAssertEqual(host.playerCount, Constants.maxPlayers)
        XCTAssertEqual(host.snapshot.openSpots, 8)
    }

    func testOpenSpotsCountForTheImposterLimit() {
        let host = makeHost()
        XCTAssertEqual(game.maxImposters, 1)
        host.setPlayerCount(6)
        XCTAssertEqual(game.maxImposters, 2)
    }

    func testASharedPhoneGetsOnlyItsOwnPlayersCards() throws {
        let (host, guests) = startSharedRound()
        let phones = [host.snapshot] + guests.compactMap(\.snapshot)

        for phone in phones {
            XCTAssertEqual(phone.cards.map(\.playerID), phone.yours)
        }
        let cards = phones.flatMap(\.cards)
        XCTAssertEqual(cards.count, 5)
        XCTAssertEqual(cards.filter(\.isImposter).count, 1)
        XCTAssertTrue(cards.allSatisfy { $0.word == ($0.isImposter ? nil : game.selectedWord) })
    }

    func testTheDebateWaitsForEveryPlayerOnASharedPhone() throws {
        let (host, guests) = startSharedRound()
        look(host)
        look(guests[1])
        XCTAssertEqual(host.snapshot.playersStillLooking.map(\.name), ["Blair", "Eli"])

        let blair = try XCTUnwrap(guests[0].snapshot?.nextOwnPlayer)
        guests[0].sawCard(playerID: blair.id)
        XCTAssertEqual(guests[0].snapshot?.nextOwnPlayer?.name, "Eli")
        XCTAssertEqual(host.stage, .cards)

        look(guests[0])
        XCTAssertEqual(host.stage, .playing)
    }

    func testAPhoneCannotAnswerForPlayersOnOtherPhones() throws {
        let (host, _) = startSharedRound()
        let alex = try XCTUnwrap(host.snapshot.yours.first)
        let message = try XCTUnwrap(NearbyProtocol.encode(GuestMessage.sawCard(round: 1, playerID: alex)))
        network.guestLinks[0].send(message)
        XCTAssertFalse(try XCTUnwrap(host.snapshot.member(alex)).hasSeenCard)

        host.startPlaying()
        host.endRound()
        host.revealImposters()
        host.revealWord()
        host.backToLobby()
        for id in host.snapshot.yours {
            network.guestLinks[0].send(try XCTUnwrap(NearbyProtocol.encode(GuestMessage.removePlayer(id: id))))
        }
        XCTAssertEqual(host.snapshot.members.count, 5)
    }

    func testASharedPhoneKeepsItsPlayersAfterADroppedConnection() throws {
        let (host, guests) = startSharedRound()
        let cards = try XCTUnwrap(guests[0].snapshot?.cards)
        look(host)
        look(guests[1])

        network.advertised = nil
        network.guestLinks[0].drop()
        network.hostLinks[0].drop()
        XCTAssertEqual(host.snapshot.members.filter { !$0.isConnected }.map(\.name), ["Blair", "Eli"])
        look(guests[0])
        XCTAssertNil(guests[0].snapshot?.nextOwnPlayer)

        host.resumeFromBackground()
        scheduler.runAll()
        XCTAssertEqual(guests[0].snapshot?.cards, cards)
        XCTAssertEqual(host.stage, .playing, "Both cards looked at while offline count")
    }

    func testPlayersLeaveWithTheirSharedPhone() {
        let (host, guests) = startSharedRound()
        look(host)
        look(guests[1])
        guests[0].leave()
        XCTAssertEqual(host.stage, .playing)

        host.endRound()
        host.revealImposters()
        host.revealWord()
        host.beginRound()
        XCTAssertEqual(host.stage, .cards)
        XCTAssertEqual(host.snapshot.members.map(\.name), ["Alex", "Casey", "Dana"])
        XCTAssertEqual(host.playerCount, 3)
    }

    func testSharedPlayersAreRemovedByTheirPhoneOrTheHost() throws {
        let host = makeHost()
        host.setPlayerCount(5)
        let guests = [join("Blair"), join("Casey")]
        guests[0].addPlayer(name: "Dana")
        guests[0].addPlayer(name: "Eli")

        guests[0].removePlayer(id: try XCTUnwrap(guests[0].snapshot?.yours[1]))
        XCTAssertEqual(host.snapshot.members.map(\.name), ["Alex", "Blair", "Casey", "Eli"])
        XCTAssertEqual(host.snapshot.openSpots, 1)

        host.removePlayer(id: try XCTUnwrap(guests[0].snapshot?.yours[1]))
        XCTAssertEqual(guests[0].status, .joined)
        XCTAssertEqual(guests[0].snapshot?.ownMembers.map(\.name), ["Blair"])

        guests[0].addPlayer(name: "Dana")
        host.removePlayer(id: try XCTUnwrap(guests[0].snapshot?.yours[0]))
        XCTAssertEqual(guests[0].status, .browsing)
        XCTAssertEqual(host.snapshot.members.map(\.name), ["Alex", "Casey"])
    }

    func testASharedPlayerCanMoveToTheirOwnPhone() {
        let host = makeHost()
        host.addPlayer(name: "Blair")
        join("Casey")

        let blair = join("blair")
        XCTAssertEqual(blair.status, .joined)
        XCTAssertEqual(host.snapshot.ownMembers.map(\.name), ["Alex"])
        XCTAssertEqual(blair.snapshot?.ownMembers.map(\.name), ["Blair"])
        XCTAssertEqual(host.snapshot.members.count, 3)
        XCTAssertNil(host.beginIssue)
    }

    /// Otherwise anyone with the code could read a card by typing its player's name
    func testNobodyTakesASharedPlayersCardDuringARound() {
        let (host, guests) = startSharedRound()
        XCTAssertEqual(join("Dana").notice, NearbyRejection.nameTaken.message)
        XCTAssertEqual(join("Eli").notice, NearbyRejection.nameTaken.message)

        let cards = guests[0].snapshot?.cards
        network.hostLinks[0].drop()
        let eli = join("Eli")
        XCTAssertEqual(eli.snapshot?.cards, cards.map { [$0[1]] }, "The shared phone is gone, so Eli continues on another")
        XCTAssertEqual(host.snapshot.members.count, 5)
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
        NearbyHostSession(
            game: game, hostName: "Alex", advertiser: network.makeAdvertiser(), code: "4821", schedule: scheduler.schedule
        )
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

    /// Alex and Dana share the host's phone, Blair and Eli share a joined one, Casey has their own
    private func startSharedRound() -> (NearbyHostSession, [NearbyGuestSession]) {
        let host = makeHost()
        host.setPlayerCount(5)
        let guests = [join("Blair"), join("Casey")]
        host.addPlayer(name: "Dana")
        guests[0].addPlayer(name: "Eli")
        host.beginRound()
        XCTAssertEqual(host.stage, .cards)
        return (host, guests)
    }

    /// Every player on the phone looks at their card
    private func look(_ host: NearbyHostSession) {
        while host.stage == .cards, let player = host.snapshot.nextOwnPlayer {
            host.sawCard(playerID: player.id)
        }
    }

    private func look(_ guest: NearbyGuestSession) {
        while guest.snapshot?.stage == .cards, let player = guest.snapshot?.nextOwnPlayer {
            guest.sawCard(playerID: player.id)
        }
    }

    private func finishLooking(_ host: NearbyHostSession, _ guests: [NearbyGuestSession]) {
        look(host)
        guests.forEach(look)
    }

    /// Says hello over a bare connection and returns the host's answer
    private func hello(name: String, code: String = "4821", version: Int = NearbyProtocol.version) -> HostMessage? {
        let link = network.connect()
        var answer: HostMessage?
        link.onMessage = { answer = NearbyProtocol.decode(HostMessage.self, from: $0) }
        if let data = NearbyProtocol.encode(GuestMessage.hello(version: version, code: code, token: UUID(), name: name, isReconnecting: false)) {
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
