//
//  NearbyGameView.swift
//  Find The Imposter
//

import SwiftUI

/// Moves between the steps of a game over several phones
struct NearbyGameView: View {
    @Environment(GameViewModel.self) private var viewModel
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let nearbyGame: NearbyGame

    @State private var isConfirmingLeave = false

    var body: some View {
        VStack(spacing: 0) {
            if let snapshot = nearbyGame.snapshot {
                topBar
                stageView(snapshot)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let guest = nearbyGame.guest {
                NearbyJoinView(guest: guest) {
                    viewModel.returnHome()
                }
            } else {
                NearbyEntryView(nearbyGame: nearbyGame)
            }
        }
        .animation(
            reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.8),
            value: nearbyGame.snapshot?.stage
        )
        .onChange(of: nearbyGame.snapshot?.stage) { _, stage in
            playEffects(for: stage)
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .background: nearbyGame.enteredBackground()
            case .active: nearbyGame.becameActive()
            default: break
            }
        }
        // A locked phone drops out of the game, so keep the screen on
        .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .alert(isHost ? "End the Game?" : "Leave the Game?", isPresented: $isConfirmingLeave) {
            Button("Keep Playing", role: .cancel) {}
            Button(isHost ? "End Game" : "Leave", role: .destructive) {
                viewModel.returnHome()
            }
        } message: {
            Text(isHost
                 ? "You are the host, so the game ends for everyone."
                 : "You can join again with the same code.")
        }
    }

    private var isHost: Bool {
        nearbyGame.host != nil
    }

    private var topBar: some View {
        HStack {
            Button {
                isConfirmingLeave = true
            } label: {
                Label(isHost ? "End Game" : "Leave", systemImage: "xmark")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.vertical, 12)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("nearby-leave")

            Spacer()

            if nearbyGame.isReconnecting {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(.orange)
                    Text("Reconnecting...")
                        .font(.subheadline)
                        .foregroundStyle(.orange)
                }
                .accessibilityElement(children: .combine)
            } else if let host = nearbyGame.host, host.stage != .lobby {
                // A player whose app was closed needs it to come back during the round
                Text("Code \(host.code)")
                    .font(.subheadline.weight(.medium).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.7))
                    .accessibilityLabel("Game code \(host.code.map(String.init).joined(separator: " "))")
                    .accessibilityIdentifier("nearby-round-code")
            }
        }
        .padding(.horizontal, Constants.largePadding)
    }

    @ViewBuilder
    private func stageView(_ snapshot: NearbySnapshot) -> some View {
        switch snapshot.stage {
        case .lobby:
            NearbyLobbyView(snapshot: snapshot, nearbyGame: nearbyGame)
        case .cards:
            NearbyCardView(snapshot: snapshot, host: nearbyGame.host) { playerID in
                nearbyGame.sawCard(playerID: playerID)
            }
            .id(snapshot.round)
        case .playing:
            NearbyPlayingView(snapshot: snapshot, host: nearbyGame.host)
        case .ended, .impostersRevealed, .wordRevealed:
            NearbyRevealView(snapshot: snapshot, host: nearbyGame.host)
        }
    }

    private func playEffects(for stage: NearbySnapshot.Stage?) {
        switch stage {
        case .cards:
            viewModel.audioService.play(.whoosh)
            viewModel.hapticsService.mediumTap()
        case .playing:
            viewModel.audioService.play(.reveal)
            viewModel.hapticsService.success()
        case .ended:
            viewModel.audioService.play(.reveal)
            viewModel.hapticsService.warning()
        case .impostersRevealed:
            viewModel.audioService.play(.imposterReveal)
            viewModel.hapticsService.heavyTap()
        case .wordRevealed:
            viewModel.audioService.play(.victory)
            viewModel.hapticsService.success()
        case .lobby, nil:
            viewModel.hapticsService.lightTap()
        }
    }
}

/// Shown on a joined phone while only the host can continue
struct WaitingLabel: View {
    let text: String

    var body: some View {
        HStack(spacing: 10) {
            ProgressView()
                .tint(.white.opacity(0.6))
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.leading)
        }
        .padding(.vertical, 16)
        .accessibilityElement(children: .combine)
    }
}

/// An orange line that explains why something is not possible yet
struct WarningLabel: View {
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill")
            Text(text)
                .font(.caption)
        }
        .foregroundStyle(.orange)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.orange.opacity(0.15))
        )
        .accessibilityElement(children: .combine)
    }
}

/// Explains why no phones can be found and links to the setting that fixes it
struct NearbyServiceWarning: View {
    let state: NearbyServiceState

    var body: some View {
        switch state {
        case .permissionDenied:
            VStack(spacing: 12) {
                WarningLabel(text: "Turn on Local Network for Imposter Hunt in Settings, so the phones can find each other.")
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    Link("Open Settings", destination: url)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                }
            }
        case .failed:
            WarningLabel(text: "Can't reach other phones. Check that Wi-Fi is on.")
        case .starting, .ready:
            EmptyView()
        }
    }
}
