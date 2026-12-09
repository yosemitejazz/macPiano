import Foundation

// What happens when the "other" input is used: a finger while Mouse Mode is on, or the mouse / trackpad while Touch Mode is on.
// Setting s.modeSwitch (Settings > Keyboard > Touch). Ask = the prompts, Switch automatically = switch without asking,
// Don't switch = never prompt and never switch.
enum ModeSwitchPolicy: Int, CaseIterable {
    case ask = 0, automatic = 1, never = 2

    var title: String {
        switch self {
        case .ask: return "Ask"
        case .automatic: return "Switch automatically"
        case .never: return "Don't switch"
        }
    }
}

enum ModeSwitchEvent { case touchUsed, mouseUsed }
enum ModeSwitchAction: Equatable { case none, ask, switchNow }

enum ModeSwitch {
    // touchPrompt: 0 = the Touch Mode question was never answered; askedThisLaunch: the Mouse Mode question was already shown.
    static func action(policy: ModeSwitchPolicy, event: ModeSwitchEvent, touchMode: Bool,
                       touchPrompt: Int, askedThisLaunch: Bool) -> ModeSwitchAction {
        switch event {
        case .touchUsed:
            if touchMode { return .none }
            switch policy {
            case .never: return .none
            case .automatic: return .switchNow
            case .ask: return touchPrompt == 0 ? .ask : .none
            }
        case .mouseUsed:
            if !touchMode { return .none }
            switch policy {
            case .never: return .none
            case .automatic: return .switchNow
            case .ask: return askedThisLaunch ? .none : .ask
            }
        }
    }

    // The "Don't ask again" box: ticked, the answer becomes the policy (Switch -> automatic, Not Now / Keep -> never).
    // nil = box not ticked, the policy stays as it is.
    static func policyAfterAnswer(suppress: Bool, switched: Bool) -> ModeSwitchPolicy? {
        guard suppress else { return nil }
        return switched ? .automatic : .never
    }
}

// Settings > Appearance > "Computer-key letters": on which keyboard the letters are drawn.
enum KeyLetters: Int, CaseIterable {
    case off = 0, mouseOnly = 1, touchOnly = 2, both = 3

    var title: String {
        switch self {
        case .off: return "Off"
        case .mouseOnly: return "Mouse Mode only"
        case .touchOnly: return "Touch Mode only"
        case .both: return "Both"
        }
    }

    func shows(touchMode: Bool) -> Bool {
        switch self {
        case .off: return false
        case .mouseOnly: return !touchMode
        case .touchOnly: return touchMode
        case .both: return true
        }
    }

    // The old on/off setting (s.showKeyLabels): on -> Both, off -> Off. Absent -> Both (the old default was on).
    static func migrated(legacyShowLabels: Bool?) -> KeyLetters {
        guard let on = legacyShowLabels else { return .both }
        return on ? .both : .off
    }
}
