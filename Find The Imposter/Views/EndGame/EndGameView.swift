//
//  EndGameView.swift
//  Find The Imposter
//
//  Created by Farhoud Talebi on 2025-12-31.
//

import SwiftUI

/// End game screen with sequential reveals
struct EndGameView: View {
    @Environment(GameViewModel.self) private var viewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion


    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                content
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: geometry.size.height)
            }
            .scrollIndicators(.hidden)
        }
    }

    // Scrolls so long imposter lists and large text sizes never push the buttons off screen
    private var content: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)

            // Content based on reveal state
            if !viewModel.showImposterReveal {
                // Initial state - ready to reveal
                ReadyToRevealView(hasMultipleImposters: viewModel.imposters.count > 1) {
                    viewModel.revealImposters()
                }
            } else if !viewModel.showWordReveal {
                // Imposter revealed, word pending
                ImposterRevealView(imposterNames: viewModel.imposters.map(\.name)) {
                    viewModel.revealWord()
                }
            } else {
                // Both revealed
                WordRevealView(
                    word: viewModel.selectedWord,
                    categoryName: viewModel.selectedCategory?.name,
                    categoryIcon: viewModel.selectedCategory?.icon,
                    clue: viewModel.wasClueShown ? viewModel.selectedClue : nil,
                    playerCount: viewModel.players.count,
                    imposterCount: viewModel.imposters.count
                )
            }

            Spacer(minLength: 28)

            // Bottom buttons (only show after word reveal)
            if viewModel.showWordReveal {
                VStack(spacing: 12) {
                    PrimaryButton("Play Again", icon: "arrow.counterclockwise") {
                        viewModel.playAgain()
                    }

                    SecondaryButton("Change Settings", icon: "gearshape.fill") {
                        viewModel.changeSettings()
                    }

                    SecondaryButton("Home", icon: "house.fill") {
                        viewModel.returnHome()
                    }
                }
                .padding(.horizontal, Constants.largePadding)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }

            Spacer()
                .frame(height: 24)
        }
        .animation(
            reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.8),
            value: viewModel.showImposterReveal
        )
        .animation(
            reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.8),
            value: viewModel.showWordReveal
        )
    }
}

/// Initial state before any reveals
struct ReadyToRevealView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let hasMultipleImposters: Bool
    /// Nil on a phone that waits for the host to reveal
    let onReveal: (() -> Void)?

    @State private var hasAppeared = false
    @State private var pulseScale: CGFloat = 1.0
    @ScaledMetric(relativeTo: .largeTitle) private var titleSize: CGFloat = 36

    var body: some View {
        VStack(spacing: 32) {
            // Icon
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [.orange.opacity(0.3), .clear],
                            center: .center,
                            startRadius: 20,
                            endRadius: 100
                        )
                    )
                    .frame(width: 180, height: 180)
                    .blur(radius: 25)

                Image(systemName: "questionmark.circle.fill")
                    .font(.system(size: 80))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.orange, .yellow],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .scaleEffect(pulseScale)
                    .shadow(color: .orange.opacity(0.5), radius: 15)
            }
            .scaleEffect(hasAppeared ? 1.0 : 0.5)
            .opacity(hasAppeared ? 1.0 : 0)

            // Text
            VStack(spacing: 12) {
                Text("Game Over!")
                    .font(.system(size: min(titleSize, 52), weight: .bold))
                    .foregroundStyle(.white)

                Text(hasMultipleImposters
                     ? "Ready to see who the imposters were?"
                     : "Ready to see who the imposter was?")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center)
            }
            .opacity(hasAppeared ? 1.0 : 0)
            .offset(y: hasAppeared ? 0 : 20)

            // Reveal Button
            if let onReveal {
                PrimaryButton(
                    hasMultipleImposters ? "Reveal Imposters" : "Reveal Imposter",
                    icon: "eye.fill",
                    action: onReveal
                )
                .accessibilityIdentifier("reveal-imposters")
                .padding(.horizontal, 40)
                .opacity(hasAppeared ? 1.0 : 0)
                .offset(y: hasAppeared ? 0 : 30)
            }
        }
        .onAppear {
            startAnimations()
        }
        .onChange(of: reduceMotion) { _, _ in
            startAnimations()
        }
    }

    private func startAnimations() {
        guard !reduceMotion else {
            hasAppeared = true
            pulseScale = 1.0
            return
        }

        withAnimation(.spring(response: 0.6, dampingFraction: 0.7).delay(0.1)) {
            hasAppeared = true
        }

        withAnimation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true)) {
            pulseScale = 1.1
        }
    }
}

#Preview {
    ZStack {
        AnimatedBackground()
        EndGameView()
    }
    .environment(GameViewModel())
}
