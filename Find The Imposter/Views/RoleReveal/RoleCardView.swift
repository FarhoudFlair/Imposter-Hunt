//
//  RoleCardView.swift
//  Find The Imposter
//
//  Created by Farhoud Talebi on 2025-12-31.
//

import SwiftUI

/// The front of the role card showing the player's role
struct RoleCardView: View {
    let isImposter: Bool
    let word: String
    /// Category to show this player, or nil when the category setting hides it from them
    let categoryName: String?
    /// Clue word to show this imposter, or nil when they get no clue
    let clue: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var roleIconSize: CGFloat = 70
    @ScaledMetric(relativeTo: .title) private var secretWordSize: CGFloat = 32


    @State private var hasAppeared = false

    var body: some View {
        ZStack {
            // Card background
            RoundedRectangle(cornerRadius: Constants.cardCornerRadius)
                .fill(backgroundColor)

            // Subtle pattern overlay
            GeometryReader { geometry in
                ForEach(0..<3, id: \.self) { i in
                    Circle()
                        .fill(patternColor)
                        .frame(width: 200, height: 200)
                        .blur(radius: 60)
                        .offset(
                            x: CGFloat(i) * 100 - 100,
                            y: CGFloat(i) * 150 - 150
                        )
                }
            }
            .mask(RoundedRectangle(cornerRadius: Constants.cardCornerRadius))

            // Keep the role summary first and allow all details to remain reachable.
            ScrollView(.vertical) {
                VStack(spacing: 20) {
                    // Role Text
                    VStack(spacing: 8) {
                        Text("You are")
                            .font(.title3)
                            .foregroundStyle(.white.opacity(0.8))

                        Text(isImposter ? "THE IMPOSTER" : "NOT the Imposter")
                            .font(.title)
                            .fontWeight(.heavy)
                            .foregroundStyle(textColor)
                            .multilineTextAlignment(.center)
                    }
                    .scaleEffect(hasAppeared ? 1.0 : 0.8)
                    .opacity(hasAppeared ? 1.0 : 0.0)

                    // Role Icon
                    ZStack {
                        Circle()
                            .fill(iconGlowColor)
                            .frame(width: iconGlowSize, height: iconGlowSize)
                            .blur(radius: 30)

                        Image(systemName: roleIcon)
                            .font(.system(size: cappedRoleIconSize))
                            .foregroundStyle(iconColor)
                            .scaleEffect(hasAppeared ? 1.0 : 0.5)
                            .opacity(hasAppeared ? 1.0 : 0.0)
                    }
                    // The glow may spill past the icon; only the icon takes layout space,
                    // so a category and a clue both fit without scrolling
                    .frame(height: cappedRoleIconSize + 16)

                    // Word or Hint Section
                    VStack(spacing: 12) {
                        if isImposter {
                            imposterContent
                        } else {
                            nonImposterContent
                        }
                    }
                    .padding(.horizontal, 20)
                    .scaleEffect(hasAppeared ? 1.0 : 0.8)
                    .opacity(hasAppeared ? 1.0 : 0.0)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
            }
            .scrollIndicators(.hidden)

            // Border
            RoundedRectangle(cornerRadius: Constants.cardCornerRadius)
                .strokeBorder(borderGradient, lineWidth: 3)
                .allowsHitTesting(false)
        }
        .clipShape(RoundedRectangle(cornerRadius: Constants.cardCornerRadius))
        .onAppear {
            revealContent()
        }
        .onChange(of: reduceMotion) { _, shouldReduceMotion in
            if shouldReduceMotion {
                hasAppeared = true
            }
        }
    }

    private func revealContent() {
        guard !reduceMotion else {
            hasAppeared = true
            return
        }

        withAnimation(.spring(response: 0.5, dampingFraction: 0.7).delay(0.1)) {
            hasAppeared = true
        }
    }

    // MARK: - Imposter Content

    @ViewBuilder
    private var imposterContent: some View {
        if categoryName != nil || clue != nil {
            VStack(spacing: 12) {
                if let categoryName {
                    hintChip(title: "Category", icon: "tag.fill", text: categoryName)
                }
                if let clue {
                    hintChip(title: "Clue", icon: "lightbulb.fill", text: clue)
                }
            }
        } else {
            VStack(spacing: 8) {
                Image(systemName: "eye.slash.fill")
                    .font(.title2)
                    .foregroundStyle(.white.opacity(0.4))

                Text("No hint for you...")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.5))
                    .italic()
            }
            .padding(.vertical, 20)
        }
    }

    private func hintChip(title: LocalizedStringKey, icon: String, text: String) -> some View {
        VStack(spacing: 8) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.6))

            HStack(spacing: 8) {
                Image(systemName: icon)
                Text(text)
                    .font(.title3)
                    .fontWeight(.semibold)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.white.opacity(0.15))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(Color.white.opacity(0.2), lineWidth: 1)
                    )
            )
        }
    }

    // MARK: - Non-Imposter Content

    @ViewBuilder
    private var nonImposterContent: some View {
        VStack(spacing: 8) {
            Text("The secret word is")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))

            Text(word)
                .font(.system(size: cappedSecretWordSize, weight: .heavy))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.5)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.white.opacity(0.15))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .strokeBorder(Color.white.opacity(0.2), lineWidth: 1)
                        )
                )

            if let categoryName {
                Label(categoryName, systemImage: "tag.fill")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.5))
                    .padding(.top, 4)
            }
        }
    }

    private var cappedRoleIconSize: CGFloat {
        min(roleIconSize, 96)
    }

    private var iconGlowSize: CGFloat {
        min(cappedRoleIconSize * 2, 168)
    }

    private var cappedSecretWordSize: CGFloat {
        min(secretWordSize, 44)
    }

    // MARK: - Styling Properties

    // Both roles share one look so nobody can read a role from the card's color
    // while the phone is passed around. Only the text and icon differ.

    private var backgroundColor: LinearGradient {
        LinearGradient(
            colors: [
                Color(red: 0.2, green: 0.12, blue: 0.35),
                Color(red: 0.14, green: 0.09, blue: 0.28),
                Color(red: 0.1, green: 0.08, blue: 0.22)
            ],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    private var patternColor: Color {
        .purple.opacity(0.1)
    }

    private var roleIcon: String {
        isImposter ? "eye.slash.fill" : "checkmark.shield.fill"
    }

    private var iconColor: Color {
        .white
    }

    private var iconGlowColor: Color {
        .purple.opacity(0.3)
    }

    private var textColor: Color {
        .white
    }

    private var borderGradient: LinearGradient {
        LinearGradient(
            colors: [.purple.opacity(0.6), .indigo.opacity(0.4)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

#Preview("Imposter with Category and Clue") {
    RoleCardView(
        isImposter: true,
        word: "Elephant",
        categoryName: "Animals",
        clue: "Memory"
    )
    .frame(width: 280, height: 420)
    .padding()
    .background(Color.darkBackground)
}

#Preview("Imposter without Hint") {
    RoleCardView(
        isImposter: true,
        word: "Elephant",
        categoryName: nil,
        clue: nil
    )
    .frame(width: 280, height: 420)
    .padding()
    .background(Color.darkBackground)
}

#Preview("Non-Imposter") {
    RoleCardView(
        isImposter: false,
        word: "Elephant",
        categoryName: "Animals",
        clue: nil
    )
    .frame(width: 280, height: 420)
    .padding()
    .background(Color.darkBackground)
}

#Preview("Non-Imposter Long Word") {
    RoleCardView(
        isImposter: false,
        word: "Tyrannosaurus Rex",
        categoryName: nil,
        clue: nil
    )
    .frame(width: 280, height: 420)
    .padding()
    .background(Color.darkBackground)
}
