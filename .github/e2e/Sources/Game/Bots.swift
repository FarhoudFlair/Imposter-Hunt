import Foundation

private var keep: [Any] = []

private func poll(_ work: @escaping () -> Void) {
    keep.append(Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in work() })
}

private func follow(_ guest: NearbyGuestSession, code: @escaping () -> String?) {
    var lastLine = ""
    var tapped = 0
    poll {
        let line = "\(guest.name): \(guest.status) service=\(guest.serviceState) games=\(guest.games.count) stage=\(guest.snapshot?.stage.rawValue ?? "-") card=\(String(describing: guest.snapshot?.card)) notice=\(guest.notice ?? "-")"
        if line != lastLine { print(line); lastLine = line }
        if guest.status == .browsing, let game = guest.games.first, let code = code() { guest.join(game, code: code) }
        if let snapshot = guest.snapshot, snapshot.stage == .cards, tapped != snapshot.round {
            tapped = snapshot.round
            DispatchQueue.main.asyncAfter(deadline: .now() + (guest.name == "Casey" ? 12 : 3)) { guest.sawCard() }
        }
    }
}

/// Two players for a game that the simulator hosts
public func runGuestBots() {
    for name in ["Blair", "Casey"] {
        let guest = NearbyGuestSession(name: name, browser: BonjourBrowser())
        keep.append(guest)
        follow(guest) {
            (try? String(contentsOfFile: "/tmp/e2e/code", encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}

/// A host and one player for a game that the simulator joins
public func runHostBot() {
    let game = GameViewModel()
    game.settings.categoryMode = .everyone
    game.settings.clueMode = .imposters
    let host = NearbyHostSession(game: game, hostName: "Morgan", advertiser: BonjourAdvertiser(), code: "4821")
    let guest = NearbyGuestSession(name: "Casey", browser: BonjourBrowser())
    keep += [host, guest]
    follow(guest) { "4821" }

    var last: NearbySnapshot.Stage?
    poll {
        let stage = host.stage
        guard stage != last || stage == .lobby else { return }
        if stage != last { print("host: \(stage) service=\(host.serviceState)") }
        last = stage
        let later: (Double, @escaping () -> Void) -> Void = { DispatchQueue.main.asyncAfter(deadline: .now() + $0, execute: $1) }
        switch stage {
        case .lobby: if host.beginIssue == nil { later(6) { host.beginRound() } }
        case .cards: later(1) { host.hostSawCard() }
        case .playing: later(30) { host.endRound() }
        case .ended: later(8) { host.revealImposters() }
        case .impostersRevealed: later(8) { host.revealWord() }
        case .wordRevealed: later(12) { host.close(); print("host: closed") }
        }
    }
}
