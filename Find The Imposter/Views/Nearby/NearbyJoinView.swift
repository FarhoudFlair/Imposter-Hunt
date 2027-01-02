//
//  NearbyJoinView.swift
//  Find The Imposter
//

import SwiftUI

/// Lists nearby games and asks for the code of the chosen one
struct NearbyJoinView: View {
    @Environment(GameViewModel.self) private var viewModel

    let guest: NearbyGuestSession
    let onBack: () -> Void

    @State private var selectedGame: NearbyGameListing?
    @State private var code = ""
    @FocusState private var isCodeFocused: Bool

    /// The chosen game, as long as it is still nearby or being joined
    private var currentGame: NearbyGameListing? {
        guard let selectedGame else { return nil }
        return guest.status == .connecting || guest.games.contains(selectedGame) ? selectedGame : nil
    }

    var body: some View {
        VStack(spacing: 0) {
            Text(currentGame == nil ? "Nearby Games" : "Enter the Code")
                .font(.title)
                .fontWeight(.bold)
                .foregroundStyle(.white)
                .padding(.top, 20)
                .padding(.bottom, 16)

            ScrollView {
                VStack(spacing: 16) {
                    if let notice = guest.notice {
                        WarningLabel(text: notice)
                            .accessibilityIdentifier("nearby-notice")
                    }

                    if let currentGame {
                        codeEntry(for: currentGame)
                    } else {
                        gameList
                    }
                }
                .padding(.horizontal, Constants.largePadding)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)

            SecondaryButton("Back", icon: "arrow.left") {
                if currentGame != nil, guest.status == .browsing {
                    selectedGame = nil
                    code = ""
                    guest.clearNotice()
                } else {
                    onBack()
                }
            }
            .padding(.horizontal, Constants.largePadding)
            .padding(.bottom, Constants.largePadding)
        }
        .onChange(of: guest.status) { _, status in
            // Back on the code screen after a failed try: start with an empty field
            if status == .browsing {
                code = ""
                isCodeFocused = true
                viewModel.hapticsService.warning()
            }
        }
    }

    // MARK: - Games

    @ViewBuilder
    private var gameList: some View {
        ForEach(guest.games) { game in
            Button {
                selectedGame = game
                code = ""
                guest.clearNotice()
                isCodeFocused = true
                viewModel.hapticsService.lightTap()
            } label: {
                HStack(spacing: 16) {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                        .font(.title3)
                        .foregroundStyle(.purple)
                    Text("\(game.hostName)'s game")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.4))
                }
                .padding(20)
                .background(
                    RoundedRectangle(cornerRadius: Constants.cornerRadius)
                        .fill(Color.elevatedBackground)
                )
            }
            .buttonStyle(.bounce)
            .accessibilityIdentifier("nearby-game")
        }

        if guest.serviceState == .starting || guest.serviceState == .ready {
            WaitingLabel(text: guest.games.isEmpty
                         ? "Looking for games. Ask the host to open theirs."
                         : "Looking for more games")
        } else {
            NearbyServiceWarning(state: guest.serviceState)
        }
    }

    // MARK: - Code

    private func codeEntry(for game: NearbyGameListing) -> some View {
        VStack(spacing: 20) {
            Text("It is on \(game.hostName)'s screen")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)

            TextField(
                String(repeating: "0", count: NearbyProtocol.codeLength),
                text: Binding(
                    get: { code },
                    set: { codeChanged($0, game: game) }
                )
            )
            .font(.system(size: 48, weight: .bold, design: .monospaced))
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .keyboardType(.numberPad)
            .focused($isCodeFocused)
            .disabled(guest.status != .browsing)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: Constants.cornerRadius)
                    .fill(Color.elevatedBackground)
            )
            .accessibilityLabel("Game code")
            .accessibilityIdentifier("nearby-code")

            if guest.status == .connecting {
                WaitingLabel(text: "Joining \(game.hostName)'s game")
            }
        }
        .onAppear { isCodeFocused = true }
    }

    private func codeChanged(_ text: String, game: NearbyGameListing) {
        // ASCII digits only, so a code typed on an Arabic keyboard is converted too
        let digits = text.compactMap(\.wholeNumberValue).filter { (0...9).contains($0) }
        code = digits.prefix(NearbyProtocol.codeLength).map(String.init).joined()
        guard code.count == NearbyProtocol.codeLength else { return }
        isCodeFocused = false
        guest.join(game, code: code)
        if guest.status == .browsing {
            // The game is gone, so there was nothing to try the code on
            code = ""
        }
    }
}
