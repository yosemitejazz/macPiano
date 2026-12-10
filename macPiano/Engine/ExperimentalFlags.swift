import Foundation
import Combine

// Experimental feature flags (About > Experimental Features...). Saved in UserDefaults, all OFF by default.
enum FlagCategory: String, CaseIterable {
    case appearance, sound

    var title: String {
        switch self {
        case .appearance: return "Appearance"
        case .sound: return "Sound"
        }
    }
    // SF Symbol that heads the category.
    var symbol: String {
        switch self {
        case .appearance: return "paintbrush"
        case .sound: return "waveform"
        }
    }
}

enum ExperimentalFlag: String, CaseIterable {
    case liquidGlassSwitches
    case harpsichordVelocity

    var key: String { "x." + rawValue }
    var category: FlagCategory {
        switch self {
        case .liquidGlassSwitches: return .appearance
        case .harpsichordVelocity: return .sound
        }
    }
    var title: String {
        switch self {
        case .liquidGlassSwitches: return "Liquid Glass Sustain & Scroll switch"
        case .harpsichordVelocity: return "Velocity control on Harpsichord"
        }
    }
    var summary: String {
        switch self {
        case .liquidGlassSwitches: return "The switch button turns into clear Liquid Glass while you press it."
        case .harpsichordVelocity: return "Keep velocity adjustable on harpsichords instead of fixing it at 120."
        }
    }
    // Needs macOS 26 or later (Liquid Glass).
    var isAvailable: Bool {
        switch self {
        case .liquidGlassSwitches:
            if #available(macOS 26, *) { return true }
            return false
        case .harpsichordVelocity: return true
        }
    }
    var unavailableReason: String? {
        isAvailable ? nil : "Needs macOS 26 or later."
    }
}

final class ExperimentalFlags: ObservableObject {
    static let shared = ExperimentalFlags()

    private let defaults: UserDefaults
    @Published private(set) var values: [String: Bool] = [:]
    // The Settings > Experimental tab stays hidden until the About window has been opened once (then it stays).
    static let unlockedKey = "s.experimentalUnlocked"
    @Published private(set) var unlocked: Bool

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        unlocked = defaults.bool(forKey: ExperimentalFlags.unlockedKey)
        for f in ExperimentalFlag.allCases { values[f.key] = defaults.bool(forKey: f.key) }
    }

    // A flag that is not available on this system is always off, whatever was saved.
    func isOn(_ flag: ExperimentalFlag) -> Bool { flag.isAvailable && (values[flag.key] ?? false) }

    func set(_ flag: ExperimentalFlag, _ on: Bool) {
        defaults.set(on, forKey: flag.key)
        values[flag.key] = on
    }

    // Called whenever the About window opens; only the first call changes anything.
    func unlock() {
        guard !unlocked else { return }
        defaults.set(true, forKey: ExperimentalFlags.unlockedKey)
        unlocked = true
    }
}
