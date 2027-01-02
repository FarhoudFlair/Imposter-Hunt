import XCTest
@testable import Find_The_Imposter

/// Plays over the real Bonjour discovery and connections, within one process
final class NearbyConnectionTests: XCTestCase {
    private var host: NearbyHostSession!
    private var guests: [NearbyGuestSession] = []

    override func tearDown() {
        guests.forEach { $0.leave() }
        host?.close()
        guests = []
        host = nil
        super.tearDown()
    }

    func testPhonesFindJoinPlayAndReconnectOverTheRealNetwork() throws {
        host = makeHost(code: "4821")
        guests = [
            NearbyGuestSession(name: "Blair", browser: BonjourBrowser()),
            NearbyGuestSession(name: "Casey", browser: BonjourBrowser())
        ]
        for guest in guests {
            join(guest, code: "4821")
            wait("\(guest.name) joins") { guest.status == .joined }
        }
        host.setPlayerCount(4)
        guests[1].addPlayer(name: "Dana")
        wait("the host sees four players") { self.host.snapshot.members.count == 4 }

        host.beginRound()
        wait("cards arrive") { self.guests.map { $0.snapshot?.cards.count } == [1, 2] }
        let cards = guests.map { $0.snapshot?.cards }

        host.resumeFromBackground()
        wait("both phones reconnect") {
            self.guests.allSatisfy { $0.status == .joined } && self.host.snapshot.members.allSatisfy(\.isConnected)
        }
        XCTAssertEqual(guests.map { $0.snapshot?.cards }, cards)

        host.snapshot.yours.forEach(host.sawCard)
        for guest in guests {
            guest.snapshot?.yours.forEach(guest.sawCard)
        }
        wait("the debate starts everywhere") { self.guests.allSatisfy { $0.snapshot?.stage == .playing } }

        host.close()
        wait("the end of the game arrives") { self.guests.allSatisfy { $0.status == .browsing && $0.notice != nil } }
    }

    func testTheWrongCodeIsRecognisedOverTheRealNetwork() {
        host = makeHost(code: "4821")
        let guest = NearbyGuestSession(name: "Blair", browser: BonjourBrowser())
        guests = [guest]

        join(guest, code: "1111")
        wait("the wrong code is reported") { guest.status == .browsing }
        XCTAssertEqual(guest.notice, NearbyRejection.wrongCode.message)
        XCTAssertEqual(host.snapshot.members.count, 1)

        join(guest, code: "4821")
        wait("the right code works afterwards") { guest.status == .joined }
    }

    // MARK: - Helpers

    private func makeHost(code: String) -> NearbyHostSession {
        let defaults = makeDefaults()
        let settings = GameSettings(defaults: defaults)
        settings.soundEnabled = false
        settings.hapticsEnabled = false
        let game = GameViewModel(settings: settings, customWordService: CustomWordService(defaults: defaults))
        return NearbyHostSession(game: game, hostName: "Alex", advertiser: BonjourAdvertiser(), code: code)
    }

    /// Joins this test's own game, in case another one is running on the same network
    private func join(_ guest: NearbyGuestSession, code: String) {
        wait("the game is found") { guest.games.contains { $0.id == self.host.gameID } }
        guard let listing = guest.games.first(where: { $0.id == host.gameID }) else { return }
        guest.join(listing, code: code)
    }

    private func wait(_ description: String, until condition: @escaping () -> Bool) {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in condition() },
            object: nil
        )
        expectation.expectationDescription = description
        wait(for: [expectation], timeout: 30)
    }
}
