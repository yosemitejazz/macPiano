import Foundation

// When the hardware key-state poll may START a note.
// Key events only reach the app through the event monitor while macPiano really owns the keyboard.
// The poll reads the physical keyboard whoever has focus, so on its own it plays while Spotlight, Raycast,
// an input method or any other system panel is taking the typing. It may therefore only start a key when
// a mouse button went down inside macPiano and is still held (a control is tracking the mouse, which
// can stop key events). Releases are always taken from the poll (see PianoEngine.pollKeys).
enum KeyInputPolicy {
    // Which computer keys do anything. sustainKey: 0 = Space and Tab, 1 = Space only, 2 = Tab only (Settings).
    // The computer-keyboard piano works in Mouse Mode and Touch Mode alike (Round 49 reverted the Round 48 rule that
    // switched it off in Touch Mode). Unmapped keys are silently swallowed by the rule in PianoEngine.
    static func isActiveKey(_ code: UInt16, sustainKey: Int) -> Bool {
        if code == KeyMap.sustain { return sustainKey != 2 }
        if code == KeyMap.sustainAlt { return sustainKey != 1 }
        return KeyMap.isMapped(code)
    }

    // Z / X (and the octave buttons) change the octave in Mouse Mode only. In Touch Mode the octave follows the scroll
    // position (ScrollOctave), so these keys are swallowed silently.
    static func octaveShiftActive(touchMode: Bool) -> Bool { return !touchMode }

    static func pollMayStart(suspended: Bool, mouseHeldInApp: Bool, modifiersDown: Bool) -> Bool {
        return !suspended && mouseHeldInApp && !modifiersDown
    }
}
