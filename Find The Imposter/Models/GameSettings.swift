//
//  GameSettings.swift
//  Find The Imposter
//
//  Created by Farhoud Talebi on 2025-12-31.
//

import SwiftUI

/// Persisted game settings using UserDefaults with in-memory backing for SwiftUI reactivity
@Observable
class GameSettings {
    private let defaults: UserDefaults

    // MARK: - Hint Mode Enums

    /// Who sees the category of the secret word
    enum CategoryMode: String, CaseIterable {
        case off
        case imposters
        case imposterIfStarts
        case everyone

        var displayName: String {
            switch self {
            case .off: return "Off"
            case .imposters: return "Imposters"
            case .imposterIfStarts: return "If Starts"
            case .everyone: return "Everyone"
            }
        }

        var description: String {
            switch self {
            case .off: return "Nobody sees the category."
            case .imposters: return "Imposters see the category of the secret word."
            case .imposterIfStarts: return "An imposter sees the category only if they are picked to go first."
            case .everyone: return "Everyone sees the category, and it is shown when the round starts."
            }
        }
    }

    /// Which imposters get a clue word loosely related to the secret word
    enum ClueMode: String, CaseIterable {
        case off
        case imposters
        case imposterIfStarts

        var displayName: String {
            switch self {
            case .off: return "Off"
            case .imposters: return "Imposters"
            case .imposterIfStarts: return "If Starts"
            }
        }

        var description: String {
            switch self {
            case .off: return "Imposters get no clue word."
            case .imposters: return "Imposters get a clue: a word loosely related to the secret word."
            case .imposterIfStarts: return "An imposter gets a clue word only if they are picked to go first."
            }
        }
    }

    // MARK: - In-Memory Backing Storage (tracked by @Observable)

    private var _selectedDifficulties: Set<Difficulty>
    private var _selectedCategoryIds: Set<String>
    private var _categoryMode: CategoryMode
    private var _clueMode: ClueMode
    private var _soundEnabled: Bool
    private var _hapticsEnabled: Bool
    private var _hasSeenOnboarding: Bool
    private var _enterNamesWhilePassing: Bool

    // MARK: - Initialization

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // Load from UserDefaults into in-memory storage
        _selectedDifficulties = Self.loadDifficulties(from: defaults)
        _selectedCategoryIds = Self.loadCategoryIds(from: defaults)
        _categoryMode = Self.loadCategoryMode(from: defaults)
        _clueMode = defaults.string(forKey: "clueMode").flatMap(ClueMode.init(rawValue:)) ?? .off
        _soundEnabled = defaults.object(forKey: "soundEnabled") as? Bool ?? true
        _hapticsEnabled = defaults.object(forKey: "hapticsEnabled") as? Bool ?? true
        _hasSeenOnboarding = defaults.bool(forKey: "hasSeenOnboarding")
        _enterNamesWhilePassing = defaults.bool(forKey: "enterNamesWhilePassing")
    }

    // MARK: - Game Settings Properties

    var categoryMode: CategoryMode {
        get { _categoryMode }
        set {
            _categoryMode = newValue
            defaults.set(newValue.rawValue, forKey: "categoryMode")
        }
    }

    var clueMode: ClueMode {
        get { _clueMode }
        set {
            _clueMode = newValue
            defaults.set(newValue.rawValue, forKey: "clueMode")
        }
    }

    /// Each player types their name on the pass-phone screen instead of during setup
    var enterNamesWhilePassing: Bool {
        get { _enterNamesWhilePassing }
        set {
            _enterNamesWhilePassing = newValue
            defaults.set(newValue, forKey: "enterNamesWhilePassing")
        }
    }

    var selectedDifficulties: Set<Difficulty> {
        get { _selectedDifficulties }
        set {
            _selectedDifficulties = newValue
            saveDifficulties(newValue)
        }
    }

    var selectedCategoryIds: Set<String> {
        get { _selectedCategoryIds }
        set {
            _selectedCategoryIds = newValue
            saveCategoryIds(newValue)
        }
    }

    // MARK: - App Settings Properties

    var soundEnabled: Bool {
        get { _soundEnabled }
        set {
            _soundEnabled = newValue
            defaults.set(newValue, forKey: "soundEnabled")
        }
    }

    var hapticsEnabled: Bool {
        get { _hapticsEnabled }
        set {
            _hapticsEnabled = newValue
            defaults.set(newValue, forKey: "hapticsEnabled")
        }
    }

    var hasSeenOnboarding: Bool {
        get { _hasSeenOnboarding }
        set {
            _hasSeenOnboarding = newValue
            defaults.set(newValue, forKey: "hasSeenOnboarding")
        }
    }

    // MARK: - Static Load Methods

    private static func loadDifficulties(from defaults: UserDefaults) -> Set<Difficulty> {
        guard let data = defaults.data(forKey: "selectedDifficulties"),
              let rawValues = try? JSONDecoder().decode(Set<String>.self, from: data) else {
            return Set(Difficulty.allCases) // Default: all difficulties
        }
        return Set(rawValues.compactMap { Difficulty(rawValue: $0) })
    }

    private static func loadCategoryIds(from defaults: UserDefaults) -> Set<String> {
        guard let data = defaults.data(forKey: "selectedCategoryIds"),
              let ids = try? JSONDecoder().decode(Set<String>.self, from: data) else {
            return [] // Will be initialized with all categories on first use
        }
        return ids
    }

    private static func loadCategoryMode(from defaults: UserDefaults) -> CategoryMode {
        if let rawValue = defaults.string(forKey: "categoryMode"),
           let mode = CategoryMode(rawValue: rawValue) {
            return mode
        }
        // Migrate from the earlier hintMode setting, which only covered imposters
        switch defaults.string(forKey: "hintMode") {
        case "off": return .off
        case "always": return .imposters
        case "onlyIfStarts": return .imposterIfStarts
        default: break
        }
        // Migrate from the original boolean setting
        if defaults.object(forKey: "imposterHintsEnabled") != nil {
            return defaults.bool(forKey: "imposterHintsEnabled") ? .imposters : .imposterIfStarts
        }
        return .imposterIfStarts // Default
    }

    // MARK: - Save Methods

    private func saveDifficulties(_ difficulties: Set<Difficulty>) {
        let rawValues = Set(difficulties.map { $0.rawValue })
        if let data = try? JSONEncoder().encode(rawValues) {
            defaults.set(data, forKey: "selectedDifficulties")
        }
    }

    private func saveCategoryIds(_ ids: Set<String>) {
        if let data = try? JSONEncoder().encode(ids) {
            defaults.set(data, forKey: "selectedCategoryIds")
        }
    }

    // MARK: - Category Initialization

    /// Initialize categories with all IDs if not yet set
    func initializeCategoriesIfNeeded(allIds: Set<String>) {
        if _selectedCategoryIds.isEmpty && defaults.data(forKey: "selectedCategoryIds") == nil {
            selectedCategoryIds = allIds
        }
    }

    // MARK: - Computed Helpers

    var allDifficultiesSelected: Bool {
        _selectedDifficulties.count == Difficulty.allCases.count
    }

    func allCategoriesSelected(totalCount: Int) -> Bool {
        _selectedCategoryIds.count == totalCount
    }

    var hasDifficultySelected: Bool {
        !_selectedDifficulties.isEmpty
    }

    var hasCategorySelected: Bool {
        !_selectedCategoryIds.isEmpty
    }

    // MARK: - Toggle Methods

    func toggleDifficulty(_ difficulty: Difficulty) {
        if _selectedDifficulties.contains(difficulty) {
            _selectedDifficulties.remove(difficulty)
        } else {
            _selectedDifficulties.insert(difficulty)
        }
        saveDifficulties(_selectedDifficulties)
    }

    func toggleCategory(_ categoryId: String) {
        if _selectedCategoryIds.contains(categoryId) {
            _selectedCategoryIds.remove(categoryId)
        } else {
            _selectedCategoryIds.insert(categoryId)
        }
        saveCategoryIds(_selectedCategoryIds)
    }

    // MARK: - Select All Methods

    func selectAllCategories(allIds: Set<String>) {
        selectedCategoryIds = allIds
    }

    func selectAllDifficulties() {
        selectedDifficulties = Set(Difficulty.allCases)
    }
}
