//
//  NearbyCardView.swift
//  Find The Imposter
//

import SwiftUI

/// The player's own secret card at the start of a round
struct NearbyCardView: View {
    @Environment(GameViewModel.self) private var viewModel

    let snapshot: NearbySnapshot
    /// Set on the host's phone
    let host: NearbyHostSession?
    let onReady: () -> Void

    @State private var isFlipped = false

    private var presentMembers: [NearbySnapshot.Member] {
        snapshot.members.filter { !$0.hasLeft }
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(snapshot.hasSeenOwnCard ? "Waiting for the others" : "Your Card")
                .font(.title2)
                .fontWeight(.bold)
                .foregroundStyle(.white)

            Text("\(presentMembers.count - snapshot.playersStillLooking.count) of \(presentMembers.count) players ready")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))
                .padding(.top, 4)

            if snapshot.hasSeenOwnCard {
                // The card comes back with Check My Card once the debate starts
                readinessList
            } else if let card = snapshot.card {
                NearbyFlippableCard(card: card, isFlipped: $isFlipped)
            }

            VStack(spacing: 12) {
                controls
            }
            .padding(.horizontal, Constants.largePadding)
            .padding(.bottom, Constants.largePadding)
        }
    }

    private var readinessList: some View {
        ScrollView {
            VStack(spacing: 8) {
                ForEach(presentMembers) { member in
                    HStack(spacing: 12) {
                        Image(systemName: member.hasSeenCard ? "checkmark.circle.fill" : "hourglass")
                            .foregroundStyle(member.hasSeenCard ? .green : .white.opacity(0.5))
                            .frame(width: 28)
                        Text(member.name)
                            .font(.headline)
                            .foregroundStyle(.white)
                        Spacer()
                        if !member.isConnected {
                            Text("Reconnecting")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 52)
                    .background(
                        RoundedRectangle(cornerRadius: Constants.cornerRadius)
                            .fill(Color.elevatedBackground)
                    )
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(member.hasSeenCard ? "Ready" : "Still looking")
                }
            }
            .padding(.horizontal, Constants.largePadding)
            .padding(.vertical, 20)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private var controls: some View {
        if snapshot.hasSeenOwnCard {
            if let host {
                SecondaryButton("Start Without Waiting", icon: "forward.fill") {
                    host.startPlaying()
                }
                .accessibilityIdentifier("nearby-start-anyway")
            }
        } else if isFlipped {
            PrimaryButton("Hide Card, I'm Ready", icon: "checkmark") {
                isFlipped = false
                viewModel.hapticsService.lightTap()
                onReady()
            }
            .accessibilityIdentifier("nearby-ready")
        } else {
            PrimaryButton("Reveal Role", icon: "eye.fill") {
                isFlipped = true
                viewModel.audioService.play(.cardFlip)
                viewModel.hapticsService.mediumTap()
            }
            .accessibilityIdentifier("nearby-reveal-role")
        }
    }
}

/// The same card as in a pass-the-phone game, drawn from a snapshot
struct NearbyFlippableCard: View {
    @Environment(GameViewModel.self) private var viewModel

    let card: NearbySnapshot.Card
    @Binding var isFlipped: Bool

    @AccessibilityFocusState private var isSummaryFocused: Bool

    var body: some View {
        FlippableCardView(
            front: RoleCardView(
                isImposter: card.isImposter,
                word: card.word ?? "",
                categoryName: card.categoryName,
                clue: card.clue
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(card.spokenSummary)
            .accessibilityFocused($isSummaryFocused),
            back: CardBackView(),
            isFlipped: $isFlipped,
            onFlip: {
                viewModel.audioService.play(.cardFlip)
                viewModel.hapticsService.mediumTap()
            }
        )
        .frame(maxWidth: Constants.cardMaxWidth, maxHeight: Constants.cardMaxHeight)
        .frame(maxHeight: .infinity)
        .onChange(of: isFlipped) { _, isFlipped in
            isSummaryFocused = isFlipped
        }
    }
}

extension NearbySnapshot.Card {
    /// What VoiceOver reads for the front of the card
    var spokenSummary: String {
        var sentences: [String]
        if isImposter {
            sentences = ["You are the Imposter."]
        } else {
            sentences = ["You are not the Imposter.", "The secret word is \(word ?? "")."]
        }
        if let categoryName { sentences.append("Category: \(categoryName).") }
        if let clue { sentences.append("Clue: \(clue).") }
        if isImposter, categoryName == nil, clue == nil { sentences.append("No hint.") }
        return sentences.joined(separator: " ")
    }
}
