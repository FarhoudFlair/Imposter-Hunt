//
//  PlayerSetupView.swift
//  Find The Imposter
//
//  Created by Farhoud Talebi on 2025-12-31.
//

import SwiftUI

/// Screen for entering player names
struct PlayerSetupView: View {
    @Environment(GameViewModel.self) private var viewModel
    @FocusState private var focusedPlayerIndex: Int?

    /// Computed property to force SwiftUI to observe all player names
    /// This creates a dependency that triggers view updates when any name changes
    private var allPlayerNamesHash: Int {
        viewModel.players.map { $0.name }.joined().hashValue
    }

    var body: some View {
        // Access hash to establish dependency on all player names
        let _ = allPlayerNamesHash

        VStack(spacing: 0) {
            // Header
            VStack(spacing: 8) {
                Text("Who's Playing?")
                    .font(.title)
                    .fontWeight(.bold)
                    .foregroundStyle(.white)

                Text("\(viewModel.players.count) players")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.6))
            }
            .padding(.top, 20)
            .padding(.bottom, 16)

            Picker("Name entry", selection: Binding(
                get: { viewModel.settings.enterNamesWhilePassing },
                set: { enterWhilePassing in
                    focusedPlayerIndex = nil
                    viewModel.settings.enterNamesWhilePassing = enterWhilePassing
                }
            )) {
                Text("Enter Names Now").tag(false)
                Text("Names as We Go").tag(true)
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, Constants.largePadding)
            .padding(.bottom, 16)

            if viewModel.settings.enterNamesWhilePassing {
                playerCountSection
            } else {
                playerList
            }

            Spacer()

            // Bottom Buttons
            VStack(spacing: 12) {
                if let validationMessage = viewModel.playerSetupValidation.message {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                        Text(validationMessage)
                            .font(.caption)
                    }
                    .foregroundStyle(.orange)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.orange.opacity(0.15))
                    )
                }

                PrimaryButton(
                    "Next",
                    icon: "arrow.right",
                    isDisabled: !viewModel.canProceedToGameSettings
                ) {
                    focusedPlayerIndex = nil
                    viewModel.proceedToSettings()
                }
                .accessibilityIdentifier("player-setup-next")

                SecondaryButton("Back", icon: "arrow.left") {
                    viewModel.returnHome()
                }
            }
            .padding(.horizontal, Constants.largePadding)
            .padding(.bottom, Constants.largePadding)
            .background(
                LinearGradient(
                    colors: [.clear, Color.darkBackground],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 100)
                .offset(y: -50)
            )
        }
    }

    // MARK: - Sections

    /// Names as We Go: only the table size is set here; names come on the pass-phone screen
    private var playerCountSection: some View {
        VStack(spacing: 16) {
            CountPicker(
                count: Binding(
                    get: { viewModel.players.count },
                    set: { viewModel.setPlayerCount($0) }
                ),
                range: Constants.minPlayers...Constants.maxPlayers,
                accessibilityNoun: "player count"
            )

            Text("Each player types their name when the phone reaches them, right before they see their card.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: Constants.cornerRadius)
                .fill(Color.elevatedBackground)
        )
        .padding(.horizontal, Constants.largePadding)
    }

    @ViewBuilder
    private var playerList: some View {
        // Player List (at most 12 rows, so a plain VStack keeps every row focusable)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 12) {
                    ForEach(viewModel.players.indices, id: \.self) { index in
                        PlayerRowView(
                            playerNumber: index + 1,
                            // A focused field still reads its name while its row animates away
                            name: Binding(
                                get: { viewModel.players.indices.contains(index) ? viewModel.players[index].name : "" },
                                set: { viewModel.updatePlayerName(at: index, name: $0) }
                            ),
                            canRemove: viewModel.players.count > Constants.minPlayers,
                            isFocused: focusedPlayerIndex == index,
                            onRemove: {
                                withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                    viewModel.removePlayer(at: index)
                                }
                            },
                            onSubmit: {
                                if index < viewModel.players.count - 1 {
                                    focusedPlayerIndex = index + 1
                                } else {
                                    focusedPlayerIndex = nil
                                }
                            }
                        )
                        .focused($focusedPlayerIndex, equals: index)
                        .staggeredAnimation(index: index)
                        .id(index)
                    }

                    // Add Player Button
                    if viewModel.players.count < Constants.maxPlayers {
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                viewModel.addPlayer()
                            }
                            // Bring the new row into view, then focus it once it has been inserted
                            let newIndex = viewModel.players.count - 1
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                                withAnimation { proxy.scrollTo(newIndex, anchor: .center) }
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                focusedPlayerIndex = newIndex
                            }
                        } label: {
                            HStack {
                                Image(systemName: "plus.circle.fill")
                                    .font(.title2)
                                Text("Add Player")
                                    .font(.headline)
                            }
                            .foregroundStyle(.purple)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(
                                RoundedRectangle(cornerRadius: Constants.cornerRadius)
                                    .fill(Color.purple.opacity(0.1))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: Constants.cornerRadius)
                                            .strokeBorder(Color.purple.opacity(0.3), style: StrokeStyle(lineWidth: 2, dash: [8]))
                                    )
                            )
                        }
                        .buttonStyle(.bounce)
                        .padding(.top, 8)
                    }
                }
                .padding(.horizontal, Constants.largePadding)
                .padding(.bottom, 100)
            }
        }
    }
}

#Preview {
    ZStack {
        AnimatedBackground()
        PlayerSetupView()
    }
    .environment(GameViewModel())
}
