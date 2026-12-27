//
//  NearbyLobbyView.swift
//  Find The Imposter
//

import SwiftUI

/// Who is in the game, with the code on the host's phone. Any phone can add players who share it.
struct NearbyLobbyView: View {
    @Environment(GameViewModel.self) private var viewModel

    let snapshot: NearbySnapshot
    let nearbyGame: NearbyGame

    @State private var isShowingSettings = false
    @State private var isAddingPlayer = false
    /// The owner of a shared phone that the host is about to remove
    @State private var ownerToRemove: NearbySnapshot.Member?

    /// Set on the host's phone
    private var host: NearbyHostSession? { nearbyGame.host }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 24) {
                    if let host {
                        hostHeader(host)
                    } else {
                        Text("\(snapshot.hostName)'s Game")
                            .font(.title)
                            .fontWeight(.bold)
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                    }

                    if let notice = nearbyGame.guest?.notice {
                        WarningLabel(text: notice)
                    }

                    memberList
                }
                .padding(.horizontal, Constants.largePadding)
                .padding(.vertical, 12)
            }
            .scrollIndicators(.hidden)

            VStack(spacing: 12) {
                if let host {
                    hostControls(host)
                } else {
                    WaitingLabel(text: "Waiting for \(snapshot.hostName) to start")
                }
            }
            .padding(.horizontal, Constants.largePadding)
            .padding(.bottom, Constants.largePadding)
        }
        .sheet(isPresented: $isShowingSettings, onDismiss: { host?.settingsChanged() }) {
            settingsSheet
        }
        .sheet(isPresented: $isAddingPlayer) {
            AddPlayerSheet(takenNames: snapshot.members.map(\.name)) { name in
                nearbyGame.addPlayer(name: name)
                viewModel.hapticsService.lightTap()
            }
        }
        .alert(
            "Remove \(ownerToRemove?.name ?? "")'s Phone?",
            isPresented: Binding(get: { ownerToRemove != nil }, set: { if !$0 { ownerToRemove = nil } }),
            presenting: ownerToRemove
        ) { owner in
            Button("Cancel", role: .cancel) {}
            Button("Remove", role: .destructive) {
                nearbyGame.removePlayer(id: owner.id)
            }
        } message: { owner in
            Text("This also removes \(playersSharing(with: owner).map(\.name).formatted()).")
        }
    }

    // MARK: - Host

    @ViewBuilder
    private func hostHeader(_ host: NearbyHostSession) -> some View {
        VStack(spacing: 8) {
            Text("Game Code")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.6))

            Text(host.code)
                .font(.system(size: 56, weight: .black, design: .monospaced))
                .foregroundStyle(.white)
                .accessibilityLabel(host.code.map(String.init).joined(separator: " "))
                .accessibilityIdentifier("nearby-host-code")

            Text("On the other phones, tap Play on Your Own Phones, then Join a Game")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .background(
            RoundedRectangle(cornerRadius: Constants.cornerRadius)
                .fill(Color.elevatedBackground)
        )

        NearbyServiceWarning(state: host.serviceState)
    }

    @ViewBuilder
    private func hostControls(_ host: NearbyHostSession) -> some View {
        if let message = host.beginIssue?.message {
            WarningLabel(text: message)
        }

        PrimaryButton("Begin Game", icon: "play.fill", isDisabled: host.beginIssue != nil) {
            host.beginRound()
        }
        .accessibilityIdentifier("nearby-begin")

        SecondaryButton("Game Settings", icon: "gearshape.fill") {
            isShowingSettings = true
        }
        .accessibilityIdentifier("nearby-settings")
    }

    private var settingsSheet: some View {
        NavigationStack {
            ZStack {
                Color.darkBackground
                    .ignoresSafeArea()
                ScrollView {
                    GameOptionsView()
                        .padding(Constants.largePadding)
                }
            }
            .navigationTitle("Game Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        isShowingSettings = false
                    }
                    .foregroundStyle(.white)
                }
            }
            .toolbarBackground(Color.darkBackground, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
        }
        .environment(viewModel)
    }

    // MARK: - Players

    private var memberList: some View {
        VStack(alignment: .leading, spacing: 12) {
            ViewThatFits(in: .horizontal) {
                HStack {
                    playerCount
                    Spacer()
                    imposterCount
                }
                // For large text sizes
                VStack(alignment: .leading, spacing: 4) {
                    playerCount
                    imposterCount
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white.opacity(0.7))

            ForEach(snapshot.members) { member in
                memberRow(member)
            }

            ForEach(0..<snapshot.openSpots, id: \.self) { index in
                openSpotRow
                    .accessibilityIdentifier("nearby-open-spot-\(index)")
            }
        }
    }

    @ViewBuilder
    private var playerCount: some View {
        if let host {
            playerCountStepper(host)
        } else {
            Text("\(snapshot.members.count) of \(snapshot.members.count + snapshot.openSpots) players")
        }
    }

    private var imposterCount: some View {
        Text("\(snapshot.imposterCount) imposter\(snapshot.imposterCount == 1 ? "" : "s")")
    }

    private func playerCountStepper(_ host: NearbyHostSession) -> some View {
        HStack(spacing: 4) {
            stepButton("minus.circle.fill", label: "Fewer players", isEnabled: host.playerCount > host.playerCountRange.lowerBound) {
                host.setPlayerCount(host.playerCount - 1)
            }
            Text("\(host.playerCount) players")
                .monospacedDigit()
                .accessibilityIdentifier("nearby-player-count")
            stepButton("plus.circle.fill", label: "More players", isEnabled: host.playerCount < host.playerCountRange.upperBound) {
                host.setPlayerCount(host.playerCount + 1)
            }
        }
        // Lines the first button's icon up with the rows below
        .padding(.leading, -8)
    }

    private func stepButton(_ icon: String, label: String, isEnabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            action()
            viewModel.hapticsService.lightTap()
        } label: {
            Image(systemName: icon)
                .font(.title2)
                .foregroundStyle(isEnabled ? .purple : .gray)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .disabled(!isEnabled)
        .accessibilityLabel(label)
    }

    private var openSpotRow: some View {
        Button {
            nearbyGame.guest?.clearNotice()
            isAddingPlayer = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "plus")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.purple)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Open spot")
                        .font(.headline)
                        .foregroundStyle(.white.opacity(0.7))
                    Text("Tap to add someone on this phone")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.5))
                }
                Spacer()
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 56)
            .overlay(
                RoundedRectangle(cornerRadius: Constants.cornerRadius)
                    .strokeBorder(.white.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [6, 5]))
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.bounce)
    }

    private func memberRow(_ member: NearbySnapshot.Member) -> some View {
        HStack(spacing: 12) {
            Image(systemName: member.isHost ? "crown.fill" : member.isOnOwnPhone ? "iphone" : "person.fill")
                .font(.subheadline)
                .foregroundStyle(member.isHost ? .yellow : .purple)
                .frame(width: 28)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(member.name)
                    .font(.headline)
                    .foregroundStyle(.white)
                if let detail = detail(for: member) {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(member.isConnected ? .white.opacity(0.5) : .orange)
                }
            }
            .accessibilityElement(children: .combine)

            Spacer()

            if canRemove(member) {
                Button {
                    if playersSharing(with: member).isEmpty {
                        nearbyGame.removePlayer(id: member.id)
                    } else {
                        ownerToRemove = member
                    }
                    viewModel.hapticsService.mediumTap()
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.white.opacity(0.4))
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Remove \(member.name)")
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, 8)
        .frame(minHeight: 56)
        .background(
            RoundedRectangle(cornerRadius: Constants.cornerRadius)
                .fill(Color.elevatedBackground)
        )
        .opacity(member.isConnected ? 1 : 0.7)
    }

    /// The host can remove anyone else; a joined phone only the players it added
    private func canRemove(_ member: NearbySnapshot.Member) -> Bool {
        if host != nil { return !member.isHost }
        return snapshot.yours.contains(member.id) && !member.isOnOwnPhone
    }

    private func playersSharing(with owner: NearbySnapshot.Member) -> [NearbySnapshot.Member] {
        snapshot.members.filter { $0.phoneOwnerID == owner.id && $0.id != owner.id }
    }

    private func detail(for member: NearbySnapshot.Member) -> String? {
        if !member.isConnected { return "Reconnecting" }
        let isOnThisPhone = snapshot.yours.contains(member.id)
        guard member.isOnOwnPhone else {
            return isOnThisPhone ? "On this phone" : "On \(snapshot.member(member.phoneOwnerID)?.name ?? "")'s phone"
        }
        switch (isOnThisPhone, member.isHost) {
        case (true, true): return "You, host"
        case (true, false): return "You"
        case (false, true): return "Host"
        case (false, false): return nil
        }
    }
}

/// Asks for the name of someone who shares this phone
private struct AddPlayerSheet: View {
    @Environment(\.dismiss) private var dismiss

    let takenNames: [String]
    let onAdd: (String) -> Void

    @State private var name = ""
    @FocusState private var isNameFocused: Bool

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isTaken: Bool {
        takenNames.contains { $0.localizedCaseInsensitiveCompare(trimmedName) == .orderedSame }
    }

    var body: some View {
        ZStack {
            Color.darkBackground
                .ignoresSafeArea()

            VStack(spacing: 20) {
                VStack(spacing: 8) {
                    Text("Who Shares This Phone?")
                        .font(.title2)
                        .fontWeight(.bold)
                        .foregroundStyle(.white)
                    Text("You pass the phone around to look at your cards.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.6))
                }
                .multilineTextAlignment(.center)
                // The keyboard leaves little room, and a squeezed title would be cut off
                .fixedSize(horizontal: false, vertical: true)

                NearbyNameField(title: "Their name", text: $name, isFocused: $isNameFocused)
                    .onSubmit(add)
                    .accessibilityIdentifier("nearby-shared-name")

                if isTaken {
                    WarningLabel(text: NearbyRejection.nameTaken.message)
                }

                VStack(spacing: 12) {
                    PrimaryButton("Add Player", icon: "person.badge.plus", isDisabled: trimmedName.isEmpty || isTaken, action: add)
                        .accessibilityIdentifier("nearby-add-player")
                    SecondaryButton("Cancel", icon: "xmark") {
                        dismiss()
                    }
                }
            }
            .padding(Constants.largePadding)
        }
        .presentationDetents([.medium, .large])
        .onAppear { isNameFocused = true }
    }

    private func add() {
        guard !trimmedName.isEmpty, !isTaken else { return }
        onAdd(trimmedName)
        dismiss()
    }
}
