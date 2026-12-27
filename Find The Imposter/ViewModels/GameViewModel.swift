//
//  GameViewModel.swift
//  Find The Imposter
//
//  Created by Farhoud Talebi on 2025-12-31.
//

import SwiftUI

/// Central state manager for the game
@Observable
class GameViewModel {
    enum PlayerSetupValidation: Equatable {
        case valid
        case notEnoughPlayers
        case blankName
        case duplicateName
        case nameTooLong

        var message: String? {
            switch self {
            case .valid:
                return nil
            case .notEnoughPlayers:
                return "Add at least \(Constants.minPlayers) players"
            case .blankName:
                return "Enter a name for every player"
            case .duplicateName:
                return "Player names must be unique"
            case .nameTooLong:
                return "Keep names to \(Constants.maxPlayerNameLength) characters or fewer"
            }
        }
    }

    /// Validation for a single name typed on the pass-phone screen
    enum NameEntryValidation: Equatable {
        case valid
        case blank
        case tooLong
        case duplicate

        var message: String? {
            switch self {
            case .valid:
                return nil
            case .blank:
                return "Enter your name"
            case .tooLong:
                return "Keep names to \(Constants.maxPlayerNameLength) characters or fewer"
            case .duplicate:
                return "Another player already has that name"
            }
        }
    }

    enum GameStartValidation: Equatable {
        case ready
        case noDifficulty
        case noCategory
        case noAvailableWords

        var message: String? {
            switch self {
            case .ready:
                return nil
            case .noDifficulty:
                return "Select at least one difficulty"
            case .noCategory:
                return "Select at least one category"
            case .noAvailableWords:
                return "No words match the selected settings"
            }
        }
    }

    // MARK: - Game State

    var gamePhase: GamePhase = .home
    var players: [Player] = []
    var imposterCount: Int = 1
    var currentRevealIndex: Int = 0
    var selectedWord: String = ""
    var selectedCategory: Category?
    var selectedClue: String?
    var startingPlayerIndex: Int = 0

    // MARK: - UI State

    var showSettings: Bool = false
    var isCardFlipped: Bool = false
    var showPassPhoneScreen: Bool = true
    var showImposterReveal: Bool = false
    var showWordReveal: Bool = false
    var cameFromEndGame: Bool = false

    // MARK: - Nearby Play

    /// Set while players use their own phones instead of passing this one
    private(set) var nearbyGame: NearbyGame?
    /// This player's name for nearby games; kept in memory only
    var nearbyPlayerName: String = ""

    // MARK: - Dependencies

    let settings: GameSettings
    let wordDataService: WordDataService
    let audioService: AudioService
    let hapticsService: HapticsService
    let customWordService: CustomWordService

    // MARK: - Initialization

    init(
        settings: GameSettings = GameSettings(),
        wordDataService: WordDataService = WordDataService(),
        audioService: AudioService = AudioService(),
        hapticsService: HapticsService = HapticsService(),
        customWordService: CustomWordService = CustomWordService()
    ) {
        self.settings = settings
        self.wordDataService = wordDataService
        self.audioService = audioService
        self.hapticsService = hapticsService
        self.customWordService = customWordService
        syncSettingsToServices()
    }

    // MARK: - Computed Properties

    var currentPlayer: Player? {
        guard currentRevealIndex < players.count else { return nil }
        return players[currentRevealIndex]
    }

    var allPlayersRevealed: Bool {
        currentRevealIndex >= players.count
    }

    var imposters: [Player] {
        players.filter { $0.isImposter }
    }

    var nonImposters: [Player] {
        players.filter { !$0.isImposter }
    }

    var startingPlayer: Player? {
        guard startingPlayerIndex < players.count else { return nil }
        return players[startingPlayerIndex]
    }

    var playerSetupValidation: PlayerSetupValidation {
        guard players.count >= Constants.minPlayers else { return .notEnoughPlayers }

        // When names are entered while passing, blank names are filled in later
        let enteredNames = players.map(\.trimmedName)
        guard settings.enterNamesWhilePassing || enteredNames.allSatisfy({ !$0.isEmpty }) else { return .blankName }
        let names = enteredNames.filter { !$0.isEmpty }
        guard names.allSatisfy({ $0.count <= Constants.maxPlayerNameLength }) else { return .nameTooLong }

        for (index, name) in names.enumerated() {
            let hasDuplicate = names[..<index].contains {
                $0.localizedCaseInsensitiveCompare(name) == .orderedSame
            }
            if hasDuplicate {
                return .duplicateName
            }
        }

        return .valid
    }

    var canProceedToGameSettings: Bool {
        playerSetupValidation == .valid
    }

    /// At most a third of the table, so the crew always outnumbers the imposters
    var maxImposters: Int {
        max(1, players.count / 3)
    }

    /// The current player still has to type a name before seeing their card
    var currentPlayerNeedsName: Bool {
        currentPlayer?.trimmedName.isEmpty ?? false
    }

    func nameEntryValidation(_ name: String) -> NameEntryValidation {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .blank }
        guard trimmed.count <= Constants.maxPlayerNameLength else { return .tooLong }
        let isTaken = players.indices.contains { index in
            index != currentRevealIndex
                && players[index].trimmedName.localizedCaseInsensitiveCompare(trimmed) == .orderedSame
        }
        return isTaken ? .duplicate : .valid
    }

    /// Saves the name typed on the pass-phone screen; returns false when it is not usable
    @discardableResult
    func confirmCurrentPlayerName(_ name: String) -> Bool {
        guard currentPlayer != nil, nameEntryValidation(name) == .valid else { return false }
        players[currentRevealIndex].name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return true
    }

    /// Whether the category setting lets this player see the category, ignoring the current word
    func playerGetsCategory(_ player: Player) -> Bool {
        switch settings.categoryMode {
        case .off:
            return false
        case .everyone:
            return true
        case .imposters:
            return player.isImposter
        case .imposterIfStarts:
            return player.isImposter && isStartingPlayer(player)
        }
    }

    /// Whether the clue setting gives this imposter a clue, ignoring the current word
    func imposterGetsClue(_ player: Player) -> Bool {
        guard player.isImposter else { return false }

        switch settings.clueMode {
        case .off:
            return false
        case .imposters:
            return true
        case .imposterIfStarts:
            return isStartingPlayer(player)
        }
    }

    /// A category is displayable only when the current word has a real built-in category.
    func shouldShowCategory(to player: Player) -> Bool {
        selectedCategory != nil && playerGetsCategory(player)
    }

    /// A clue is displayable only when the current word has one.
    func shouldShowClue(to player: Player) -> Bool {
        selectedClue != nil && imposterGetsClue(player)
    }

    /// Whether any imposter was shown the clue this round
    var wasClueShown: Bool {
        imposters.contains { shouldShowClue(to: $0) }
    }

    /// The category is announced to the whole table when the round starts
    var isCategoryPublic: Bool {
        settings.categoryMode == .everyone && selectedCategory != nil
    }

    private func isStartingPlayer(_ player: Player) -> Bool {
        startingPlayer?.id == player.id
    }

    var gameStartValidation: GameStartValidation {
        guard settings.hasDifficultySelected else { return .noDifficulty }
        guard settings.hasCategorySelected else { return .noCategory }
        guard availableWordCount() > 0 else { return .noAvailableWords }
        return .ready
    }

    var canStartGame: Bool {
        gameStartValidation == .ready
    }

    /// Deprecated: Use canStartGame instead
    var hasValidCategorySelection: Bool {
        canStartGame
    }

    /// Total words available for the current category + difficulty selection (includes My Words)
    func availableWordCount() -> Int {
        guard !settings.selectedDifficulties.isEmpty else { return 0 }
        guard !settings.selectedCategoryIds.isEmpty else { return 0 }

        let customId = CustomWordService.customCategoryId
        let regularCategoryIds = settings.selectedCategoryIds.filter { $0 != customId }

        var count = 0
        if !regularCategoryIds.isEmpty {
            count += wordDataService.totalWordCount(
                categoryIds: regularCategoryIds,
                difficulties: settings.selectedDifficulties
            )
        }

        if settings.selectedCategoryIds.contains(customId) {
            count += customWordService.wordStrings(for: settings.selectedDifficulties).count
        }

        return count
    }

    // MARK: - Player Management

    func addPlayer() {
        guard players.count < Constants.maxPlayers else { return }
        players.append(Player(name: ""))
        hapticsService.lightTap()
    }

    func removePlayer(at index: Int) {
        guard players.count > Constants.minPlayers, index < players.count else { return }
        players.remove(at: index)
        // Adjust imposter count if needed
        if imposterCount > maxImposters {
            imposterCount = maxImposters
        }
        hapticsService.mediumTap()
    }

    /// Sets the table size when names are entered while passing
    func setPlayerCount(_ count: Int) {
        let target = min(max(count, Constants.minPlayers), Constants.maxPlayers)
        if target > players.count {
            players.append(contentsOf: (players.count..<target).map { _ in Player(name: "") })
        } else if target < players.count {
            players.removeLast(players.count - target)
        }
        imposterCount = min(imposterCount, maxImposters)
    }

    func updatePlayerName(at index: Int, name: String) {
        guard index < players.count else { return }
        players[index].name = name
    }

    // MARK: - Game Flow

    func startNewGame() {
        players = (0..<Constants.defaultPlayerCount).map { _ in Player(name: "") }
        imposterCount = 1
        gamePhase = .playerSetup
        audioService.play(.buttonTap)
        hapticsService.mediumTap()
    }

    func startNearbyGame() {
        nearbyGame = NearbyGame(game: self)
        gamePhase = .nearby
        audioService.play(.buttonTap)
        hapticsService.mediumTap()
    }

    func proceedToSettings() {
        guard canProceedToGameSettings else { return }
        for index in players.indices {
            players[index].name = players[index].trimmedName
        }
        imposterCount = min(imposterCount, maxImposters)
        gamePhase = .gameSettings
        audioService.play(.buttonTap)
        hapticsService.lightTap()
    }

    func goBackToPlayerSetup() {
        gamePhase = .playerSetup
        audioService.play(.buttonTap)
        hapticsService.lightTap()
    }

    func beginRoleReveal() {
        guard canStartGame else {
            hapticsService.warning()
            return
        }

        assignRoles()

        // Do not enter reveal if no word could be selected
        guard !selectedWord.isEmpty else {
            hapticsService.warning()
            return
        }

        selectStartingPlayer()
        currentRevealIndex = 0
        showPassPhoneScreen = true
        isCardFlipped = false
        gamePhase = .roleReveal
        audioService.play(.whoosh)
        hapticsService.mediumTap()
    }

    func assignRoles() {
        // Reset all players to non-imposter
        for i in players.indices {
            players[i].isImposter = false
            players[i].hasRevealedRole = false
        }

        // Shuffle and select imposters
        let shuffledIndices = players.indices.shuffled()
        let actualImposterCount = min(imposterCount, maxImposters)
        for i in 0..<actualImposterCount {
            players[shuffledIndices[i]].isImposter = true
        }

        // Build word pool from selected categories + difficulties (including My Words)
        let customCategoryId = CustomWordService.customCategoryId
        let hasCustomSelected = settings.selectedCategoryIds.contains(customCategoryId)
        let regularCategoryIds = settings.selectedCategoryIds.filter { $0 != customCategoryId }

        var wordPool: [(word: String, category: Category?, clue: String?)] = []

        if !regularCategoryIds.isEmpty {
            let filteredCategories = wordDataService.categories.filter { regularCategoryIds.contains($0.id) }
            for category in filteredCategories {
                for difficulty in settings.selectedDifficulties {
                    for word in category.words(for: difficulty) {
                        wordPool.append((word: word, category: category, clue: category.clue(for: word)))
                    }
                }
            }
        }

        if hasCustomSelected {
            // Tag-driven category: a custom word reveals its own category, never "My Words",
            // which would tell the imposter the answer is in the user's short custom list.
            // Untagged words carry a nil category, so nobody sees a category for them.
            for custom in customWordService.words(for: settings.selectedDifficulties) {
                let taggedCategory = custom.categoryId.flatMap { id in
                    wordDataService.categories.first { $0.id == id }
                }
                wordPool.append((word: custom.word, category: taggedCategory, clue: custom.clue))
            }
        }

        if let selected = wordPool.randomElement() {
            selectedWord = selected.word
            selectedCategory = selected.category
            selectedClue = selected.clue
        } else {
            selectedWord = ""
            selectedCategory = nil
            selectedClue = nil
        }
    }

    func selectStartingPlayer() {
        var generator = SystemRandomNumberGenerator()
        selectStartingPlayer(using: &generator)
    }

    func selectStartingPlayer<R: RandomNumberGenerator>(using generator: inout R) {
        guard !players.isEmpty else {
            startingPlayerIndex = 0
            return
        }
        startingPlayerIndex = Int.random(in: players.indices, using: &generator)
    }

    func cancelRoleReveal() {
        clearRound()
        gamePhase = .gameSettings
    }

    /// Clears the roles and the secret word, keeping the players and settings
    func clearRound() {
        for index in players.indices {
            players[index].isImposter = false
            players[index].hasRevealedRole = false
        }
        currentRevealIndex = 0
        selectedWord = ""
        selectedCategory = nil
        selectedClue = nil
        startingPlayerIndex = 0
        isCardFlipped = false
        showPassPhoneScreen = true
        showImposterReveal = false
        showWordReveal = false
        cameFromEndGame = false
    }

    func playerReady() {
        showPassPhoneScreen = false
        audioService.play(.buttonTap)
        hapticsService.lightTap()
    }

    func flipCard() {
        guard !isCardFlipped else { return }
        isCardFlipped = true
        players[currentRevealIndex].hasRevealedRole = true
        audioService.play(.cardFlip)
        hapticsService.mediumTap()
    }

    func moveToNextPlayer() {
        currentRevealIndex += 1
        isCardFlipped = false
        showPassPhoneScreen = true

        if allPlayersRevealed {
            gamePhase = .playing
            audioService.play(.reveal)
            hapticsService.success()
        } else {
            audioService.play(.whoosh)
            hapticsService.lightTap()
        }
    }

    func endGame() {
        gamePhase = .endGame
        showImposterReveal = false
        showWordReveal = false
        audioService.play(.reveal)
        hapticsService.warning()
    }

    func revealImposters() {
        showImposterReveal = true
        audioService.play(.imposterReveal)
        hapticsService.heavyTap()
    }

    func revealWord() {
        showWordReveal = true
        audioService.play(.victory)
        hapticsService.success()
    }

    func playAgain() {
        // Settings no longer yield a word (e.g. My Words emptied): show settings with the reason
        guard canStartGame else {
            hapticsService.warning()
            changeSettings()
            return
        }

        // Keep same players, reassign roles
        showImposterReveal = false
        showWordReveal = false
        cameFromEndGame = false
        beginRoleReveal()
    }

    func changeSettings() {
        // Go to settings while keeping players
        showImposterReveal = false
        showWordReveal = false
        cameFromEndGame = true
        gamePhase = .gameSettings
        audioService.play(.buttonTap)
        hapticsService.lightTap()
    }

    func goBackFromSettings() {
        if cameFromEndGame {
            // Return to end game with reveals ready to show again
            cameFromEndGame = false
            gamePhase = .endGame
            showImposterReveal = false
            showWordReveal = false
        } else {
            gamePhase = .playerSetup
        }
        audioService.play(.buttonTap)
        hapticsService.lightTap()
    }

    func returnHome() {
        nearbyGame?.leave()
        nearbyGame = nil
        resetGame()
        gamePhase = .home
        audioService.play(.buttonTap)
        hapticsService.lightTap()
    }

    func resetGame() {
        players = []
        imposterCount = 1
        currentRevealIndex = 0
        selectedWord = ""
        selectedCategory = nil
        selectedClue = nil
        startingPlayerIndex = 0
        showPassPhoneScreen = true
        isCardFlipped = false
        showImposterReveal = false
        showWordReveal = false
        cameFromEndGame = false
    }

    // MARK: - Settings Sync

    func syncSettingsToServices() {
        audioService.isEnabled = settings.soundEnabled
        hapticsService.isEnabled = settings.hapticsEnabled
    }

    func toggleSound() {
        settings.soundEnabled.toggle()
        audioService.isEnabled = settings.soundEnabled
        if settings.soundEnabled {
            audioService.play(.buttonTap)
        }
        hapticsService.selection()
    }

    func toggleHaptics() {
        settings.hapticsEnabled.toggle()
        hapticsService.isEnabled = settings.hapticsEnabled
        hapticsService.selection()
    }
}
