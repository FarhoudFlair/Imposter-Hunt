import Foundation
import XCTest
@testable import Find_The_Imposter

/// One end of an in-memory connection. Everything is delivered immediately.
final class FakeLink: NearbyLink {
    var onStateChange: ((NearbyLinkState) -> Void)?
    var onMessage: ((Data) -> Void)?
    var onStart: (() -> Void)?
    fileprivate(set) weak var peer: FakeLink?
    private(set) var sent: [Data] = []
    private(set) var isClosed = false

    static func makePair() -> (FakeLink, FakeLink) {
        let first = FakeLink()
        let second = FakeLink()
        first.peer = second
        second.peer = first
        return (first, second)
    }

    func start() { onStart?() }

    func send(_ message: Data) {
        guard !isClosed else { return }
        sent.append(message)
        peer?.receive(message)
    }

    func close() {
        guard !isClosed else { return }
        isClosed = true
        peer?.drop()
    }

    /// The connection breaks without either side closing it
    func drop() {
        guard !isClosed else { return }
        isClosed = true
        onStateChange?(.closed)
    }

    private func receive(_ message: Data) {
        guard !isClosed else { return }
        onMessage?(message)
    }
}

/// Stands in for the local network: one advertised game that any browser can see
final class FakeNearbyNetwork {
    var advertised: NearbyGameListing?
    fileprivate var onLink: ((NearbyLink) -> Void)?
    fileprivate var browsers: [FakeBrowser] = []
    fileprivate var pairs: [(guest: FakeLink, host: FakeLink)] = []

    var guestLinks: [FakeLink] { pairs.map(\.guest) }
    var hostLinks: [FakeLink] { pairs.map(\.host) }

    func makeAdvertiser() -> FakeAdvertiser { FakeAdvertiser(network: self) }

    func makeBrowser() -> FakeBrowser {
        let browser = FakeBrowser(network: self)
        browsers.append(browser)
        return browser
    }

    /// Opens a connection without a guest session, to send whatever a test needs
    func connect() -> FakeLink {
        let (guest, host) = FakeLink.makePair()
        pairs.append((guest, host))
        onLink?(host)
        return guest
    }

    fileprivate func changed() {
        browsers.forEach { $0.update() }
    }
}

final class FakeAdvertiser: NearbyAdvertiser {
    var onStateChange: ((NearbyServiceState) -> Void)?
    var onLink: ((NearbyLink) -> Void)?
    private let network: FakeNearbyNetwork

    init(network: FakeNearbyNetwork) { self.network = network }

    func start(game: NearbyGameListing) {
        network.advertised = game
        network.onLink = { [weak self] in self?.onLink?($0) }
        onStateChange?(.ready)
        network.changed()
    }

    func stop() {
        network.advertised = nil
        network.onLink = nil
        network.changed()
    }
}

final class FakeBrowser: NearbyBrowser {
    var onStateChange: ((NearbyServiceState) -> Void)?
    var onGamesChange: (([NearbyGameListing]) -> Void)?
    private(set) var isRunning = false
    private unowned let network: FakeNearbyNetwork
    private var reported: [NearbyGameListing] = []

    init(network: FakeNearbyNetwork) { self.network = network }

    func start() {
        isRunning = true
        reported = []
        onStateChange?(.ready)
        update()
    }

    func stop() { isRunning = false }

    func update() {
        guard isRunning else { return }
        let games = network.advertised.map { [$0] } ?? []
        // Like the real one, a browser that finds nothing after its start does not say so
        guard games != reported else { return }
        reported = games
        onGamesChange?(games)
    }

    func makeLink(to gameID: String) -> NearbyLink? {
        guard isRunning, network.advertised?.id == gameID else { return nil }
        let (guest, host) = FakeLink.makePair()
        network.pairs.append((guest, host))
        guest.onStart = { [weak network, weak guest] in
            guard let network, let guest else { return }
            network.onLink?(host)
            guest.onStateChange?(.ready)
        }
        return guest
    }
}

/// Holds delayed work until a test runs it
final class FakeScheduler {
    private var work: [() -> Void] = []

    func schedule(_ delay: TimeInterval, _ work: @escaping () -> Void) {
        self.work.append(work)
    }

    func runAll() {
        let due = work
        work = []
        due.forEach { $0() }
    }
}
