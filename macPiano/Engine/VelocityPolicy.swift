import Foundation

// Harpsichords are not velocity sensitive: every note sounds at 120 and all velocity controls are locked
// (slider, C / V, mouse click position, touch, MIDI note velocity). The experimental flag
// 'Velocity control on Harpsichord' turns the lock off.
enum VelocityPolicy {
    static let harpsichordVelocity = 120

    // Apple GM: General MIDI program 7 (index 6, bank 0x79) is the Harpsichord; in any bank a preset whose name
    // contains 'harpsichord' counts.
    static func isHarpsichord(name: String, program: Int, msb: Int, builtIn: Bool) -> Bool {
        if name.range(of: "harpsichord", options: .caseInsensitive) != nil { return true }
        return builtIn && msb == 0x79 && program == 6
    }

    static func isLocked(harpsichord: Bool, controlEnabled: Bool) -> Bool { harpsichord && !controlEnabled }

    // The velocity a note really gets; `requested` is already clamped to 1...127.
    static func effective(requested: Int, locked: Bool) -> Int {
        locked ? harpsichordVelocity : max(1, min(127, requested))
    }

    static let tooltip = "Harpsichords aren't velocity sensitive."
}
