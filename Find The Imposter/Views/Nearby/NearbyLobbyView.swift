//
//  NearbyLobbyView.swift
//  Find The Imposter
//

import SwiftUI

/// Who is in the game, with the code on the host's phone
struct NearbyLobbyView: View {
    @Environment(GameViewModel.self) private var viewModel

    let snapshot: NearbySnapshot
    /// Set on the host's phone
    let host: NearbyHostSession?

    @State private var isShowingSettings = false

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
            HStack {
                Text("\(snapshot.members.count) of \(Constants.maxPlayers) players")
                Spacer()
                Text("\(snapshot.imposterCount) imposter\(snapshot.imposterCount == 1 ? "" : "s")")
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white.opacity(0.7))

            ForEach(snapshot.members) { member in
                memberRow(member)
            }
        }
    }

    private func memberRow(_ member: NearbySnapshot.Member) -> some View {
        HStack(spacing: 12) {
            Image(systemName: member.isHost ? "crown.fill" : "person.fill")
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

            if let host, !member.isHost {
                Button {
                    host.removePlayer(id: member.id)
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

    private func detail(for member: NearbySnapshot.Member) -> String? {
        if !member.isConnected { return "Reconnecting" }
        switch (member.id == snapshot.you, member.isHost) {
        case (true, true): return "You, host"
        case (true, false): return "You"
        case (false, true): return "Host"
        case (false, false): return nil
        }
    }
}
