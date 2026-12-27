//
//  ImposterRevealView.swift
//  Find The Imposter
//
//  Created by Farhoud Talebi on 2025-12-31.
//

import SwiftUI

/// Dramatic imposter reveal animation
struct ImposterRevealView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let imposterNames: [String]
    /// Nil on a phone that waits for the host to reveal the word
    let onContinue: (() -> Void)?

    @State private var hasAppeared = false
    @State private var shakeOffset: CGFloat = 0
    @State private var glowOpacity: Double = 0
    @ScaledMetric(relativeTo: .title) private var nameSize: CGFloat = 32

    var body: some View {
        VStack(spacing: 32) {
            // Dramatic Icon
            ZStack {
                // Pulsing glow
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [.red.opacity(0.5), .clear],
                            center: .center,
                            startRadius: 20,
                            endRadius: 120
                        )
                    )
                    .frame(width: 240, height: 240)
                    .blur(radius: 30)
                    .opacity(glowOpacity)

                Image(systemName: "eye.slash.fill")
                    .font(.system(size: 80))
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.red, .orange],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .shadow(color: .red.opacity(0.7), radius: 20)
                    .offset(x: shakeOffset)
            }
            .scaleEffect(hasAppeared ? 1.0 : 0.3)
            .opacity(hasAppeared ? 1.0 : 0)

            // Text
            VStack(spacing: 16) {
                Text(imposterNames.count > 1 ? "The Imposters were..." : "The Imposter was...")
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.7))

                // Imposter Names
                VStack(spacing: 8) {
                    ForEach(imposterNames, id: \.self) { name in
                        Text(name.isEmpty ? "Unknown" : name)
                            .font(.system(size: min(nameSize, 48), weight: .bold))
                            .multilineTextAlignment(.center)
                            .lineLimit(2)
                            .minimumScaleFactor(0.6)
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [.red, .orange],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                    }
                }
            }
            .opacity(hasAppeared ? 1.0 : 0)
            .offset(y: hasAppeared ? 0 : 20)

            // Continue Button
            if let onContinue {
                PrimaryButton("Reveal the Word", icon: "text.bubble.fill", action: onContinue)
                    .accessibilityIdentifier("reveal-word")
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
            shakeOffset = 0
            glowOpacity = 0.6
            return
        }

        // Initial dramatic entrance
        withAnimation(.spring(response: 0.4, dampingFraction: 0.5).delay(0.1)) {
            hasAppeared = true
        }

        // Shake effect
        withAnimation(.linear(duration: 0.05).repeatCount(8, autoreverses: true).delay(0.1)) {
            shakeOffset = 8
        }

        // Reset shake
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            shakeOffset = 0
        }

        // Pulsing glow
        withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true).delay(0.5)) {
            glowOpacity = 0.8
        }
    }
}

#Preview {
    ZStack {
        AnimatedBackground()
        ImposterRevealView(imposterNames: ["Alex"]) {}
    }
}
