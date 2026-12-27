//
//  StartGameView.swift
//  Find The Imposter
//
//  Created by Farhoud Talebi on 2025-12-31.
//

import SwiftUI

/// Screen shown after all players have revealed, indicating who starts
struct StartGameView: View {
    @Environment(GameViewModel.self) private var viewModel

    var body: some View {
        RoundStartView(
            startingPlayerName: startingPlayerName,
            categoryName: viewModel.isCategoryPublic ? viewModel.selectedCategory?.name : nil,
            categoryIcon: viewModel.selectedCategory?.icon
        ) {
            PrimaryButton("End Game", icon: "flag.fill", isDestructive: true) {
                viewModel.endGame()
            }
        }
    }

    private var startingPlayerName: String {
        guard let player = viewModel.startingPlayer else { return "Someone" }
        return player.name.isEmpty ? "Player \(viewModel.startingPlayerIndex + 1)" : player.name
    }
}

/// Who starts and how to play, with the buttons that fit the kind of game
struct RoundStartView<Actions: View>: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let startingPlayerName: String
    /// Set only when the category is announced to the whole table
    let categoryName: String?
    let categoryIcon: String?
    @ViewBuilder let actions: () -> Actions

    @State private var iconScale: CGFloat = 0.5
    @State private var iconOpacity: Double = 0
    @State private var textOpacity: Double = 0
    @State private var textOffset: CGFloat = 20
    @State private var instructionsOpacity: Double = 0
    @State private var buttonOpacity: Double = 0
    @ScaledMetric(relativeTo: .title) private var nameSize: CGFloat = 32

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    Spacer(minLength: 24)

                    // Starting Player Announcement
                    VStack(spacing: 24) {
                        // Icon
                        ZStack {
                            Circle()
                                .fill(
                                    RadialGradient(
                                        colors: [.green.opacity(0.3), .clear],
                                        center: .center,
                                        startRadius: 20,
                                        endRadius: 100
                                    )
                                )
                                .frame(width: 180, height: 180)
                                .blur(radius: 25)

                            Image(systemName: "hand.point.up.fill")
                                .font(.system(size: 70))
                                .foregroundStyle(
                                    LinearGradient(
                                        colors: [.green, .mint],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )
                                )
                                .shadow(color: .green.opacity(0.5), radius: 15)
                        }
                        .scaleEffect(iconScale)
                        .opacity(iconOpacity)

                        // Text
                        VStack(spacing: 12) {
                            Text("Let's Play!")
                                .font(.title3)
                                .foregroundStyle(.white.opacity(0.7))

                            Text("\(startingPlayerName) starts!")
                                .font(.system(size: min(nameSize, 48), weight: .bold))
                                .foregroundStyle(.white)
                                .multilineTextAlignment(.center)

                            if let categoryName {
                                Label("Category: \(categoryName)", systemImage: categoryIcon ?? "tag.fill")
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 8)
                                    .background(Capsule().fill(Color.white.opacity(0.12)))
                                    .padding(.top, 4)
                            }
                        }
                        .offset(y: textOffset)
                        .opacity(textOpacity)
                    }

                    Spacer(minLength: 28)

                    // Instructions
                    VStack(spacing: 16) {
                        Text("How to Play")
                            .font(.headline)
                            .foregroundStyle(.white.opacity(0.8))

                        VStack(alignment: .leading, spacing: 12) {
                            InstructionRow(number: 1, text: "Take turns describing the word without saying it")
                            InstructionRow(number: 2, text: "The imposter must blend in without knowing the word")
                            InstructionRow(number: 3, text: "Discuss and vote on who you think is the imposter")
                        }
                        .padding(20)
                        .background(
                            RoundedRectangle(cornerRadius: Constants.cornerRadius)
                                .fill(Color.elevatedBackground)
                        )
                    }
                    .padding(.horizontal, Constants.largePadding)
                    .opacity(instructionsOpacity)

                    Spacer(minLength: 28)

                    VStack(spacing: 12) {
                        actions()
                    }
                    .padding(.horizontal, Constants.largePadding)
                    .padding(.bottom, 24)
                    .opacity(buttonOpacity)
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: geometry.size.height)
            }
            .scrollIndicators(.hidden)
        }
        .onAppear {
            animateIn()
        }
        .onChange(of: reduceMotion) { _, _ in
            animateIn()
        }
    }

    private func animateIn() {
        guard !reduceMotion else {
            iconScale = 1.0
            iconOpacity = 1.0
            textOffset = 0
            textOpacity = 1.0
            instructionsOpacity = 1.0
            buttonOpacity = 1.0
            return
        }

        withAnimation(.spring(response: 0.6, dampingFraction: 0.7).delay(0.1)) {
            iconScale = 1.0
            iconOpacity = 1.0
        }

        withAnimation(.spring(response: 0.5, dampingFraction: 0.8).delay(0.3)) {
            textOffset = 0
            textOpacity = 1.0
        }

        withAnimation(.easeOut(duration: 0.4).delay(0.5)) {
            instructionsOpacity = 1.0
        }

        withAnimation(.easeOut(duration: 0.4).delay(0.6)) {
            buttonOpacity = 1.0
        }
    }
}

/// A single instruction row
struct InstructionRow: View {
    let number: Int
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.caption)
                .fontWeight(.bold)
                .foregroundStyle(.white)
                .frame(width: 24, height: 24)
                .background(
                    Circle()
                        .fill(Color.purple)
                )

            Text(text)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)

            Spacer()
        }
    }
}

#Preview {
    ZStack {
        AnimatedBackground()
        StartGameView()
    }
    .environment(GameViewModel())
}
