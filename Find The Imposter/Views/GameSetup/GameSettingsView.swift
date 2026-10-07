//
//  GameSettingsView.swift
//  Find The Imposter
//
//  Created by Farhoud Talebi on 2025-12-31.
//

import SwiftUI

/// Pre-game configuration screen
struct GameSettingsView: View {
    @Environment(GameViewModel.self) private var viewModel
    @State private var isManagingCustomWords = false

    var body: some View {
        VStack(spacing: 0) {
            // Header
            Text("Game Settings")
                .font(.title)
                .fontWeight(.bold)
                .foregroundStyle(.white)
                .padding(.top, 20)
                .padding(.bottom, 16)

            ScrollView {
                VStack(spacing: 24) {
                    // Imposter Count Section
                    SettingsSection(title: "Number of Imposters", icon: "eye.slash.fill") {
                        CountPicker(
                            count: Binding(
                                get: { viewModel.imposterCount },
                                set: { viewModel.imposterCount = $0 }
                            ),
                            range: 1...viewModel.maxImposters,
                            accessibilityNoun: "imposter count"
                        )
                    }

                    // Category Visibility Section
                    SettingsSection(title: "Show Category", icon: "tag.fill") {
                        ModePicker(
                            title: "Show Category",
                            selection: Binding(
                                get: { viewModel.settings.categoryMode },
                                set: { viewModel.settings.categoryMode = $0 }
                            ),
                            displayName: \.displayName,
                            description: \.description
                        )
                    }

                    // Imposter Clue Section
                    SettingsSection(title: "Imposter Clue", icon: "lightbulb.fill") {
                        ModePicker(
                            title: "Imposter Clue",
                            selection: Binding(
                                get: { viewModel.settings.clueMode },
                                set: { viewModel.settings.clueMode = $0 }
                            ),
                            displayName: \.displayName,
                            description: \.description
                        )
                    }

                    // Difficulty Section
                    SettingsSection(title: "Word Difficulty", icon: "flame.fill") {
                        DifficultyPickerView()
                    }

                    // Categories Section
                    SettingsSection(title: "Categories", icon: "square.grid.2x2.fill") {
                        CategoryPickerView()
                    }

                    SettingsSection(title: "Custom Words", icon: "heart.text.square") {
                        Button {
                            isManagingCustomWords = true
                            viewModel.hapticsService.lightTap()
                        } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Manage Custom Words")
                                        .font(.body)
                                        .fontWeight(.medium)
                                    Text(customWordCountText)
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.5))
                                }

                                Spacer()

                                Image(systemName: "chevron.right")
                                    .font(.caption)
                                    .foregroundStyle(.white.opacity(0.4))
                            }
                            .foregroundStyle(.white)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, Constants.largePadding)
                .padding(.bottom, 120)
            }

            Spacer()

            // Bottom Buttons
            VStack(spacing: 12) {
                // Warning if can't start
                if let validationMessage = viewModel.gameStartValidation.message {
                    HStack(spacing: 8) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text(validationMessage)
                            .font(.caption)
                            .foregroundStyle(.orange)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(Color.orange.opacity(0.15))
                    )
                }

                PrimaryButton(
                    "Begin Game",
                    icon: "play.fill",
                    isDisabled: !viewModel.canStartGame
                ) {
                    viewModel.beginRoleReveal()
                }
                .accessibilityIdentifier("game-settings-begin")

                SecondaryButton("Back", icon: "arrow.left") {
                    viewModel.goBackFromSettings()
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
        .sheet(isPresented: $isManagingCustomWords) {
            CustomWordsView()
        }
    }

    private var customWordCountText: String {
        let count = viewModel.customWordService.wordCount
        return "\(count) word\(count == 1 ? "" : "s")"
    }

}

/// A section container for settings
struct SettingsSection<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // Section Header
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.subheadline)
                    .foregroundStyle(.purple)
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(.white.opacity(0.7))
            }

            // Section Content
            content()
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: Constants.cornerRadius)
                        .fill(Color.elevatedBackground)
                )
        }
    }
}

/// Segmented picker with a caption explaining the selected mode
struct ModePicker<Mode: Hashable & CaseIterable>: View where Mode.AllCases: RandomAccessCollection {
    let title: String
    @Binding var selection: Mode
    let displayName: (Mode) -> String
    let description: (Mode) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker(title, selection: $selection) {
                ForEach(Mode.allCases, id: \.self) { mode in
                    Text(displayName(mode)).tag(mode)
                }
            }
            .pickerStyle(.segmented)

            Text(description(selection))
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Minus / count / plus stepper used for imposters and player count
struct CountPicker: View {
    @Binding var count: Int
    let range: ClosedRange<Int>
    let accessibilityNoun: String

    var body: some View {
        HStack(spacing: 16) {
            // Decrease Button
            Button {
                if count > range.lowerBound {
                    count -= 1
                }
            } label: {
                Image(systemName: "minus.circle.fill")
                    .font(.title)
                    .foregroundStyle(count > range.lowerBound ? .purple : .gray)
            }
            .disabled(count <= range.lowerBound)
            .accessibilityLabel("Decrease \(accessibilityNoun)")

            // Count Display
            Text("\(count)")
                .font(.system(size: 48, weight: .bold))
                .foregroundStyle(.white)
                .frame(minWidth: 80)

            // Increase Button
            Button {
                if count < range.upperBound {
                    count += 1
                }
            } label: {
                Image(systemName: "plus.circle.fill")
                    .font(.title)
                    .foregroundStyle(count < range.upperBound ? .purple : .gray)
            }
            .disabled(count >= range.upperBound)
            .accessibilityLabel("Increase \(accessibilityNoun)")
        }
        .frame(maxWidth: .infinity)
    }
}

#Preview {
    ZStack {
        AnimatedBackground()
        GameSettingsView()
    }
    .environment(GameViewModel())
}
