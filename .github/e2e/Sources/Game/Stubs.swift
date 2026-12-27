import SwiftUI
enum Constants { static let minPlayers = 3, maxPlayers = 12, defaultPlayerCount = 3, maxPlayerNameLength = 24, maxCustomWordLength = 50 }
class AudioService { var isEnabled = true; enum Sound { case cardFlip, buttonTap, reveal, imposterReveal, victory, whoosh }; func play(_ s: Sound) {} }
class HapticsService { var isEnabled = true; func selection() {}; func lightTap() {}; func mediumTap() {}; func heavyTap() {}; func success() {}; func warning() {} }
