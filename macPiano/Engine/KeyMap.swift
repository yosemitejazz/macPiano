import Foundation

// MARK: - Key map (physical key codes, so it matches Logic on any keyboard layout)

enum KeyMap {
    // keyCode -> semitone offset from the base C
    static let notes: [UInt16: Int] = [
        0: 0,    // A = C
        13: 1,   // W = C#
        1: 2,    // S = D
        14: 3,   // E = D#
        2: 4,    // D = E
        3: 5,    // F = F
        17: 6,   // T = F#
        5: 7,    // G = G
        16: 8,   // Y = G#
        4: 9,    // H = A
        32: 10,  // U = A#
        38: 11,  // J = B
        40: 12,  // K = C (octave up)
        31: 13,  // O = C#
        37: 14,  // L = D
        35: 15,  // P = D#
        41: 16,  // semicolon = E
        39: 17   // apostrophe = F
    ]
    static let labels: [Int: String] = [
        0: "A", 1: "W", 2: "S", 3: "E", 4: "D", 5: "F", 6: "T", 7: "G", 8: "Y",
        9: "H", 10: "U", 11: "J", 12: "K", 13: "O", 14: "L", 15: "P", 16: ";", 17: "'"
    ]
    // The white-key row, left to right. With a scale selected these play the scale steps 0...10.
    static let scaleRow: [UInt16] = [0, 1, 2, 3, 5, 4, 38, 40, 37, 41, 39]   // A S D F G H J K L ; '
    // Letters of the scale row, in the same order as scaleRow.
    static let scaleLabels: [String] = ["A", "S", "D", "F", "G", "H", "J", "K", "L", ";", "'"]
    // The black-key letters (W E T Y U O P): silent while a scale is on.
    static let blackKeys: Set<UInt16> = [13, 14, 17, 16, 32, 31, 35]

    // Semitone offset from the base note for a note key, or nil if the key makes no sound (black keys with a scale on).
    static func offset(for code: UInt16, scale: Scale?) -> Int? {
        guard let scale = scale else { return notes[code] }
        guard let step = scaleRow.firstIndex(of: code) else { return nil }
        return scale.offset(step: step)
    }

    static let octaveDown: UInt16 = 6     // Z
    static let octaveUp: UInt16 = 7       // X
    static let velocityDown: UInt16 = 8   // C
    static let velocityUp: UInt16 = 9     // V
    static let bendDown: UInt16 = 18      // 1
    static let bendUp: UInt16 = 19        // 2
    static let sustain: UInt16 = 49       // Space
    static let sustainAlt: UInt16 = 48    // Tab
    static let tracked: [UInt16] = Array(notes.keys) + [octaveDown, octaveUp, velocityDown, velocityUp, bendDown, bendUp, sustain, sustainAlt]
    static func isMapped(_ code: UInt16) -> Bool {
        return tracked.contains(code)
    }
}

// The pitch bend value lives in its own tiny object so dragging it only redraws the bend control.
// Which notes are down. Kept apart from the engine so playing notes only redraws the keyboard and chord box,
// never the menus and pickers (which used to rebuild while a menu was open).
final class NoteState: ObservableObject {
    @Published var active = Set<Int>()
}

// Which part of the key strip Touch Mode shows. Own object so scrolling only redraws the keyboard and the octave label.
final class TouchScrollState: ObservableObject {
    @Published var state = KeyScroll()
}

final class LevelState: ObservableObject {
    @Published var velocity = 100
    @Published var velocityLocked = false   // Harpsichord: velocity fixed at 120, slider keeps its value
    @Published var volume = 0.8
}

final class BendState: ObservableObject {
    @Published var value = 0.0
}

