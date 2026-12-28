# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Build Commands

```bash
# Run the full unit and UI test suite with the shared scheme
xcodebuild test -project "Find The Imposter.xcodeproj" -scheme "Find The Imposter" -destination "platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5" -derivedDataPath /tmp/imposter-hunt-final-tests-20260716

# Build the unsigned Release configuration
xcodebuild build -project "Find The Imposter.xcodeproj" -scheme "Find The Imposter" -configuration Release -destination "generic/platform=iOS" -derivedDataPath /tmp/imposter-hunt-final-release-20260716 CODE_SIGNING_ALLOWED=NO
# Convert audio files to iOS-optimal format
afconvert input.wav -o output.m4a -f m4af -d aac -b 128000
```

## CI
`.github/workflows/ios-tests.yml` runs the unit and UI tests and a Release build on every pull request that changes the app.

## Architecture

### Release Scope and Shared Tests
- The product name is Imposter Hunt. Keep the technical project, module, and shared scheme names as `Find The Imposter`.
- The App Store release supports iOS 17.0 or later on iPhone only in portrait orientation. Do not add iPad or landscape release support.
- The shared `Find The Imposter` scheme includes the app target, the `Find The ImposterTests` unit-test target, and the `Find The ImposterUITests` UI-test target. Use the shared scheme for all test and Release builds.
- Shared unit and UI tests exercise injected UserDefaults defaults, CustomWord optional categoryId handling, and the corrected uniform starting-player selection rule.

### MVVM with Environment Injection
- **Single ViewModel:** `GameViewModel` manages all game state and is injected via `.environment()` at the app root
- **Dependencies:** The `GameViewModel` initializer accepts `GameSettings`, `WordDataService`, `AudioService`, `HapticsService`, and `CustomWordService`; production uses their default instances
- **Game phases:** Controlled by `GamePhase` enum, navigation handled in `ContentView`

`GameSettings` and `CustomWordService` use **in-memory backing storage** with UserDefaults sync. Each initializer accepts `defaults: UserDefaults = .standard`; tests inject an isolated suite-specific `UserDefaults` instance. `@Observable` only tracks stored property mutations, so computed properties that serialize directly through UserDefaults do not trigger view updates.

```swift
// CORRECT pattern used in this codebase:
private var _selectedDifficulties: Set<Difficulty>
var selectedDifficulties: Set<Difficulty> {
    get { _selectedDifficulties }
    set {
        _selectedDifficulties = newValue  // Triggers @Observable
        saveDifficulties(newValue)         // Persists to UserDefaults
    }
}
```

### Key Files
| File | Purpose |
|------|---------|
| `GameViewModel.swift` | Central state: players, roles, word selection, phase transitions |
| `GameSettings.swift` | Persisted settings with in-memory backing + CategoryMode/ClueMode enums + hasSeenOnboarding |
| `CustomWordService.swift` | User-created words with UserDefaults persistence |
| `FlippableCardView.swift` | Gesture-controlled 3D card flip animation |
| `NearbyHostSession.swift`, `NearbyGuestSession.swift` | The two sides of a game on own phones |
| `WordDataService.swift` | Loads `WordData.json`, random word selection by category/difficulty |

### Game Flow
Home → Player Setup (3-12 names) → Game Settings → Role Reveal (pass phone) → Start Game → End Game (reveal imposters, then word)

- Player Setup has two modes, persisted as `enterNamesWhilePassing`: enter all names up front, or set a player count and have each player type a required name on the pass-phone screen. A name is asked for only while it is blank, so names carry into Play Again and later rounds.
- Imposters are capped at `max(1, players / 3)` so the crew always outnumbers them.
- Role cards look identical for both roles (same color, border, and glow); only the text and icon differ, so the role can't be read from across the table.

### Playing on Own Phones (nearby games)
Every phone in the game holds one or more players, so own phones and shared phones mix. The host sets the number of players; anyone can fill an open spot with someone who shares their phone.
Home → "Play on Your Own Phones" → host or join → lobby → cards → debate → reveals. `gamePhase` stays `.nearby`; `GameViewModel.nearbyGame` holds the steps.
- **The host's phone runs the game.** `NearbyHostSession` keeps the phones (`Phone`) and the players on them (`Seat`), and deals with the same `GameViewModel` rules (`assignRoles`, `shouldShowCategory`, `shouldShowClue`, `maxImposters`). Do not copy those rules.
- **Each phone gets its own `NearbySnapshot`** after every change and draws only from that. It holds the cards of the players on that phone and nobody else's, and an imposter's card has no word, so a phone with only imposters on it gets no word before the reveal (`testNothingSentToAnImposterHoldsTheWordBeforeTheReveal`).
- `NearbyGuestSession` finds, joins and follows a game, and takes its players back after a dropped connection. They belong to a random token sent in `hello`. During a round, a name typed on another phone takes over a player only once the phone that held them is disconnected; otherwise anyone with the code could read their card. A phone the host removed does not come back by itself (`isReconnecting` in `hello`); its player has to join again.
- `BonjourTransport.swift` is the only file that uses the Network framework (Bonjour, peer-to-peer Wi-Fi, TLS keyed on the game's public ID; the host checks the game code in `hello`). MultipeerConnectivity is deprecated in Xcode 27; do not use it. Tests use the fakes in `NearbyTestSupport.swift`; `NearbyConnectionTests` uses the real network.
- Raise `NearbyProtocol.version` when a message changes in a way older versions cannot read.
- The Bonjour service type is in two places that must match: `NearbyNetwork.serviceType` and `NSBonjourServices` in `Imposter-Hunt-Info.plist`. That file holds only the keys Xcode cannot generate.
- `RoundStartView`, `ReadyToRevealView`, `ImposterRevealView`, `WordRevealView` and `GameOptionsView` are shared by both ways to play, so they take values instead of reading game state (`GameOptionsView` excepted).

### Category and Clue Modes
```swift
enum CategoryMode { case off, imposters, imposterIfStarts, everyone }
enum ClueMode { case off, imposters, imposterIfStarts }
```
- Category: `off` shows it to nobody; `imposters` to all imposters; `imposterIfStarts` only to an imposter who is the starting player; `everyone` to every card plus the Start screen. Crewmates see the category only in `everyone`.
- Clue: a word loosely related to the secret word, shown only to imposters. Built-in clues live in each category's `clues` map in `WordData.json` (every word needs one); custom words carry an optional `clue`.
- The starting player is chosen randomly from all players. `imposterIfStarts` applies only when that player is an imposter.
- Settings persist under `categoryMode` and `clueMode`. The old `hintMode` and `imposterHintsEnabled` keys migrate into `categoryMode`. Defaults: category `imposterIfStarts`, clue `off`.

### Card Flip Animation
`FlippableCardView` uses continuous gesture tracking:
- `effectiveRotation = rotation + abs(dragTranslation) * sensitivity`
- Commits flip when past 90° threshold
- Uses `rotation3DEffect` on y-axis

### Data Models

#### Category Struct
`Category` uses a **dictionary** for words, NOT separate properties:
```swift
struct Category: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let icon: String
    let words: [String: [String]]  // difficulty key -> word array
}

// Creating a Category:
Category(id: "custom", name: "My Words", icon: "heart", words: [:])

// Accessing words:
category.words(for: .medium)  // Returns [String]
```

#### Custom Words System
- `CustomWord` model: word + difficulty + optional `categoryId` + optional `clue` + UUID. A missing category or clue means nobody sees one for that word.
- `CustomWordService`: UserDefaults persistence with injected defaults and in-memory backing (same pattern as `GameSettings`)
- Custom category uses special ID `"custom"` in `CategoryPickerView` and `GameViewModel`
- Words are mixed into the general word pool when "My Words" category is selected

### Onboarding System
- `hasSeenOnboarding` in `GameSettings` (UserDefaults persisted)
- `OnboardingView` presented via `.fullScreenCover` in `ContentView`
- Reset via Settings → "Show Tutorial Again"

### View Components Pattern
Reusable UI elements in `Views/Components/`:
- `PrimaryButton`, `SecondaryButton` - Gradient buttons with bounce animation
- `AnimatedBackground` - Floating gradient orbs
- `BouncyModifier` - `.bouncyEntrance()`, `.staggeredAnimation()`, `.slideUp()` modifiers
