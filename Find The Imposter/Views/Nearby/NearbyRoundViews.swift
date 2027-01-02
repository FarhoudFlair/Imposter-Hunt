//
//  NearbyRoundViews.swift
//  Find The Imposter
//

import SwiftUI

/// The debate: who starts, and another look at the cards on this phone
struct NearbyPlayingView: View {
    let snapshot: NearbySnapshot
    /// Set on the host's phone
    let host: NearbyHostSession?

    @State private var isShowingCard = false

    private var leaverNames: [String] {
        snapshot.members.filter(\.hasLeft).map(\.name)
    }

    var body: some View {
        RoundStartView(
            startingPlayerName: snapshot.startingPlayerName ?? "Someone",
            categoryName: snapshot.publicCategory?.name,
            categoryIcon: snapshot.publicCategory?.icon
        ) {
            if !leaverNames.isEmpty {
                Text("\(leaverNames.formatted()) left the game")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
            }

            SecondaryButton(snapshot.isPhoneShared ? "Check a Card" : "Check My Card", icon: "eye.fill") {
                isShowingCard = true
            }
            .accessibilityIdentifier("nearby-check-card")

            if let host {
                PrimaryButton("End Round", icon: "flag.fill", isDestructive: true) {
                    host.endRound()
                }
                .accessibilityIdentifier("nearby-end-round")
            }
        }
        .sheet(isPresented: $isShowingCard) {
            NearbyCardSheet(snapshot: snapshot)
        }
    }
}

/// Asks whose card it is on a shared phone. The card opens face down, so nobody next to
/// the player sees it by accident.
private struct NearbyCardSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    let snapshot: NearbySnapshot

    @State private var chosenID: UUID?
    /// Whose card is face up. The players on this phone can change while the sheet is open,
    /// and then the next card must not be face up already.
    @State private var flippedID: UUID?

    private var playerID: UUID? {
        guard snapshot.isPhoneShared else { return snapshot.yours.first }
        return snapshot.yours.first { $0 == chosenID }
    }

    private var isFlipped: Binding<Bool> {
        Binding(
            get: { playerID != nil && flippedID == playerID },
            set: { flippedID = $0 ? playerID : nil }
        )
    }

    var body: some View {
        ZStack {
            Color.darkBackground
                .ignoresSafeArea()

            VStack(spacing: 0) {
                if let playerID, let card = snapshot.card(for: playerID) {
                    if snapshot.isPhoneShared {
                        sheetTitle("\(snapshot.member(playerID)?.name ?? "")'s Card")
                    }
                    NearbyFlippableCard(card: card, isFlipped: isFlipped)
                        .id(playerID)
                } else {
                    sheetTitle("Whose Card?")
                    playerList
                }

                VStack(spacing: 12) {
                    if playerID != nil, !isFlipped.wrappedValue {
                        PrimaryButton("Reveal Role", icon: "eye.fill") {
                            flippedID = playerID
                        }
                        .accessibilityIdentifier("nearby-reveal-role")
                    }
                    SecondaryButton(playerID == nil ? "Close" : "Hide Card", icon: playerID == nil ? "xmark" : "eye.slash.fill") {
                        dismiss()
                    }
                    .accessibilityIdentifier("nearby-hide-card")
                }
                .padding(.horizontal, Constants.largePadding)
                .padding(.bottom, Constants.largePadding)
            }
        }
        // A sheet sits above the app's privacy shield, so it needs its own cover in the app switcher
        .overlay {
            if scenePhase != .active {
                Color.darkBackground
                    .ignoresSafeArea()
            }
        }
    }

    private func sheetTitle(_ text: String) -> some View {
        Text(text)
            .font(.title2)
            .fontWeight(.bold)
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .padding(.top, 28)
            .padding(.horizontal, Constants.largePadding)
    }

    private var playerList: some View {
        ScrollView {
            VStack(spacing: 12) {
                ForEach(snapshot.ownMembers) { member in
                    SecondaryButton(member.name, icon: "person.fill") {
                        chosenID = member.id
                    }
                    .accessibilityIdentifier("nearby-card-of-\(member.name)")
                }
            }
            .padding(Constants.largePadding)
        }
        .scrollIndicators(.hidden)
    }
}

/// The reveals after a round. Only the host moves on; every phone follows.
struct NearbyRevealView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let snapshot: NearbySnapshot
    /// Set on the host's phone
    let host: NearbyHostSession?

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 24)
                    reveal
                    Spacer(minLength: 28)
                    footer
                        .padding(.horizontal, Constants.largePadding)
                        .padding(.bottom, Constants.largePadding)
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: geometry.size.height)
            }
            .scrollIndicators(.hidden)
        }
        .animation(
            reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.8),
            value: snapshot.stage
        )
    }

    @ViewBuilder
    private var reveal: some View {
        if let wordReveal = snapshot.wordReveal {
            WordRevealView(
                word: wordReveal.word,
                categoryName: wordReveal.category?.name,
                categoryIcon: wordReveal.category?.icon,
                clue: wordReveal.clue,
                playerCount: snapshot.members.count,
                imposterCount: snapshot.imposterCount
            )
        } else if let imposterNames = snapshot.imposterNames {
            ImposterRevealView(imposterNames: imposterNames, onContinue: host.map { host in { host.revealWord() } })
        } else {
            ReadyToRevealView(
                hasMultipleImposters: snapshot.imposterCount > 1,
                onReveal: host.map { host in { host.revealImposters() } }
            )
        }
    }

    @ViewBuilder
    private var footer: some View {
        if let host {
            if snapshot.stage == .wordRevealed {
                VStack(spacing: 12) {
                    PrimaryButton("Play Again", icon: "arrow.counterclockwise") {
                        host.beginRound()
                    }
                    .accessibilityIdentifier("nearby-play-again")

                    SecondaryButton("Back to Lobby", icon: "person.3.fill") {
                        host.backToLobby()
                    }
                    .accessibilityIdentifier("nearby-back-to-lobby")
                }
            }
        } else {
            WaitingLabel(text: snapshot.stage == .wordRevealed
                         ? "Waiting for \(snapshot.hostName) to start the next round"
                         : "\(snapshot.hostName) is about to reveal more")
        }
    }
}
