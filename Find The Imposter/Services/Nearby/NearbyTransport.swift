//
//  NearbyTransport.swift
//  Find The Imposter
//

import Foundation

enum NearbyLinkState: Equatable {
    case ready
    case closed
}

/// A two-way connection between the host and one phone.
/// Callbacks arrive on the main queue.
protocol NearbyLink: AnyObject {
    var onStateChange: ((NearbyLinkState) -> Void)? { get set }
    var onMessage: ((Data) -> Void)? { get set }
    func start()
    func send(_ message: Data)
    /// Closes the connection after everything already sent has gone out
    func close()
}

enum NearbyServiceState: Equatable {
    case starting
    case ready
    /// Local Network access is turned off for the app in iOS Settings
    case permissionDenied
    case failed
}

/// Makes a hosted game visible to nearby phones and accepts their connections
protocol NearbyAdvertiser: AnyObject {
    var onStateChange: ((NearbyServiceState) -> Void)? { get set }
    /// Called with each new connection once it is ready
    var onLink: ((NearbyLink) -> Void)? { get set }
    func start(game: NearbyGameListing)
    func stop()
}

/// Finds nearby games
protocol NearbyBrowser: AnyObject {
    var onStateChange: ((NearbyServiceState) -> Void)? { get set }
    var onGamesChange: (([NearbyGameListing]) -> Void)? { get set }
    func start()
    func stop()
    /// Nil when the game is no longer visible
    func makeLink(to gameID: String) -> NearbyLink?
}

/// A game as other phones see it before joining
struct NearbyGameListing: Identifiable, Hashable {
    let id: String
    let hostName: String
}

/// Runs work after a delay; tests pass their own
typealias NearbyScheduler = (TimeInterval, @escaping () -> Void) -> Void

enum NearbyTimer {
    static let mainQueue: NearbyScheduler = { delay, work in
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }
}
