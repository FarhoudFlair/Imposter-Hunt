//
//  NearbyCardView.swift
//  Find The Imposter
//

import SwiftUI

/// The secret cards of the players on this phone at the start of a round. A shared phone
/// is passed around, with a screen in between that shows nothing secret.
struct NearbyCardView: View {
    @Environment(GameViewModel.self) private var viewModel

    let snapshot: NearbySnapshot
    /// Set on the host's phone
    let host: NearbyHostSession?
    /// Called with the player who has looked at their card
    let onReady: (UUID) -> Void

    /// The player who confirmed that they hold a shared phone
    @State private var holderID: UUID?
    @State private var isFlipped = false

    private var presentMembers: [NearbySnapshot.Member] {
        snapshot.members.filter { !$0.hasLeft }
    }

    private var player: NearbySnapshot.Member? {
        snapshot.nextOwnPlayer
    }

    private func needsPassing(to player: NearbySnapshot.Member) -> Bool {
        snapshot.isPhoneShared && holderID != player.id
    }

    private var title: String {
        guard let player else { return "Waiting for the others" }
        if needsPassing(to: player) { return "Pass the Phone" }
        return snapshot.isPhoneShared ? "\(player.name)'s Card" : "Your Card"
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(title)
                .font(.title2)
                .fontWeight(.bold)
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)

            Text("\(presentMembers.count - snapshot.playersStillLooking.count) of \(presentMembers.count) players ready")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))
                .padding(.top, 4)

            if let player {
                if needsPassing(to: player) {
                    passScreen(to: player)
                } else if let card = snapshot.card(for: player.id) {
                    NearbyFlippableCard(card: card, isFlipped: $isFlipped)
                        // A new card view for each player, so no card turns back in view of the next one
                        .id(player.id)
                }
            } else {
                // The cards come back with Check My Card once the debate starts
                readinessList
            }

            VStack(spacing: 12) {
                controls
            }
            .padding(.horizontal, Constants.largePadding)
            .padding(.bottom, Constants.largePadding)
        }
    }

    private func passScreen(to player: NearbySnapshot.Member) -> some View {
        VStack(spacing: 24) {
            Image(systemName: "iphone.gen3")
                .font(.system(size: 80))
                .foregroundStyle(.white)
                .shadow(color: .purple.opacity(0.5), radius: 10)
                .accessibilityHidden(true)

            VStack(spacing: 8) {
                Text("This card is for")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.7))
                Text(player.name)
                    .font(.largeTitle)
                    .fontWeight(.bold)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("nearby-pass-name")
            }
            .accessibilityElement(children: .combine)
        }
        .padding(.horizontal, Constants.largePadding)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
        if let player {
            if needsPassing(to: player) {
                PrimaryButton("I'm \(player.name)", icon: "hand.tap.fill") {
                    isFlipped = false
                    holderID = player.id
                    viewModel.hapticsService.lightTap()
                }
                .accessibilityIdentifier("nearby-holding-phone")
            } else if isFlipped {
                PrimaryButton("Hide Card, I'm Ready", icon: "checkmark") {
                    isFlipped = false
                    viewModel.hapticsService.lightTap()
                    onReady(player.id)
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
        } else if let host {
            SecondaryButton("Start Without Waiting", icon: "forward.fill") {
                host.startPlaying()
            }
            .accessibilityIdentifier("nearby-start-anyway")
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
