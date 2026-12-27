//
//  NearbyRoundViews.swift
//  Find The Imposter
//

import SwiftUI

/// The debate: who starts, and another look at your own card
struct NearbyPlayingView: View {
    let snapshot: NearbySnapshot
    /// Set on the host's phone
    let host: NearbyHostSession?

    @State private var isShowingCard = false

    var body: some View {
        RoundStartView(
            startingPlayerName: snapshot.startingPlayerName ?? "Someone",
            categoryName: snapshot.publicCategory?.name,
            categoryIcon: snapshot.publicCategory?.icon
        ) {
            SecondaryButton("Check My Card", icon: "eye.fill") {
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
            if let card = snapshot.card {
                NearbyCardSheet(card: card)
            }
        }
    }
}

/// Opens face down, so nobody next to the player sees the card by accident
private struct NearbyCardSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    let card: NearbySnapshot.Card

    @State private var isFlipped = false

    var body: some View {
        ZStack {
            Color.darkBackground
                .ignoresSafeArea()

            VStack(spacing: 0) {
                NearbyFlippableCard(card: card, isFlipped: $isFlipped)

                VStack(spacing: 12) {
                    if !isFlipped {
                        PrimaryButton("Reveal Role", icon: "eye.fill") {
                            isFlipped = true
                        }
                        .accessibilityIdentifier("nearby-reveal-role")
                    }
                    SecondaryButton("Hide Card", icon: "eye.slash.fill") {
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
