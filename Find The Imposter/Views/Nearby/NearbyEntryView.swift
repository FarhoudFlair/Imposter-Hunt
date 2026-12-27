//
//  NearbyEntryView.swift
//  Find The Imposter
//

import SwiftUI

/// First step of a nearby game: a name, then host or join
struct NearbyEntryView: View {
    @Environment(GameViewModel.self) private var viewModel

    let nearbyGame: NearbyGame

    @FocusState private var isNameFocused: Bool

    private var trimmedName: String {
        viewModel.nearbyPlayerName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 24) {
                    VStack(spacing: 8) {
                        Text("Play on Your Own Phones")
                            .font(.title)
                            .fontWeight(.bold)
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)

                        Text("One player hosts and the others join. Players can also share a phone and pass it around.")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.6))
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 20)

                    NearbyNameField(
                        title: "Your name",
                        text: Bindable(viewModel).nearbyPlayerName,
                        isFocused: $isNameFocused
                    )
                    .accessibilityIdentifier("nearby-name")

                    VStack(alignment: .leading, spacing: 14) {
                        requirement("iphone", "Each phone needs Imposter Hunt. Anyone without one can share")
                        requirement("wifi", "Keep Wi-Fi on. You don't need internet or a network")
                        requirement("person.3.fill", "With more than 8 players, join the same Wi-Fi network or hotspot")
                    }
                    .padding(20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: Constants.cornerRadius)
                            .fill(Color.elevatedBackground)
                    )
                }
                .padding(.horizontal, Constants.largePadding)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)

            VStack(spacing: 12) {
                PrimaryButton("Host a Game", icon: "antenna.radiowaves.left.and.right", isDisabled: trimmedName.isEmpty) {
                    isNameFocused = false
                    nearbyGame.hostGame(name: trimmedName)
                }
                .accessibilityIdentifier("nearby-host")

                PrimaryButton("Join a Game", icon: "person.badge.plus", isDisabled: trimmedName.isEmpty) {
                    isNameFocused = false
                    nearbyGame.findGames(name: trimmedName)
                }
                .accessibilityIdentifier("nearby-join")

                SecondaryButton("Back", icon: "arrow.left") {
                    viewModel.returnHome()
                }
            }
            .padding(.horizontal, Constants.largePadding)
            .padding(.bottom, Constants.largePadding)
        }
    }

    private func requirement(_ icon: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: icon)
                .font(.subheadline)
                .foregroundStyle(.purple)
                .frame(width: 28)
                .accessibilityHidden(true)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// A large field for a player's name, cut off at the longest name the game allows
struct NearbyNameField: View {
    let title: String
    @Binding var text: String
    var isFocused: FocusState<Bool>.Binding

    var body: some View {
        TextField(
            title,
            text: Binding(
                get: { text },
                set: { text = String($0.prefix(Constants.maxPlayerNameLength)) }
            )
        )
        .font(.title2.weight(.semibold))
        .foregroundStyle(.white)
        .multilineTextAlignment(.center)
        .autocorrectionDisabled()
        .textInputAutocapitalization(.words)
        .submitLabel(.done)
        .focused(isFocused)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(
            RoundedRectangle(cornerRadius: Constants.cornerRadius)
                .fill(Color.elevatedBackground)
                .overlay(
                    RoundedRectangle(cornerRadius: Constants.cornerRadius)
                        .strokeBorder(
                            isFocused.wrappedValue ? Color.purple.opacity(0.5) : Color.white.opacity(0.1),
                            lineWidth: isFocused.wrappedValue ? 2 : 1
                        )
                )
        )
    }
}

#Preview {
    let viewModel = GameViewModel()
    ZStack {
        AnimatedBackground()
        NearbyEntryView(nearbyGame: NearbyGame(game: viewModel))
    }
    .environment(viewModel)
}
