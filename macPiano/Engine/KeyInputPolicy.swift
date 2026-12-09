import Foundation

// When the hardware key-state poll may START a note.
// Key events only reach the app through the event monitor while macPiano really owns the keyboard.
// The poll reads the physical keyboard whoever has focus, so on its own it plays while Spotlight, Raycast,
// an input method or any other system panel is taking the typing. It may therefore only start a key when
// a mouse button went down inside macPiano and is still held (a control is tracking the mouse, which
// can stop key events). Releases are always taken from the poll (see PianoEngine.pollKeys).
enum KeyInputPolicy {
    // Which computer keys do anything. sustainKey: 0 = Space and Tab, 1 = Space only, 2 = Tab only (Settings).
    // Touch Mode turns the computer-keyboard piano off: notes, octave, velocity and pitch bend keys do nothing.
    // Space/Tab stay the sustain pedal (the pedal is not the piano). An inactive key is silently swallowed by the
    // unmapped-key rule in PianoEngine, so it neither sounds nor beeps.
    static func isActiveKey(_ code: UInt16, touchMode: Bool, sustainKey: Int) -> Bool {
        if code == KeyMap.sustain { return sustainKey != 2 }
        if code == KeyMap.sustainAlt { return sustainKey != 1 }
        if touchMode { return false }
        return KeyMap.isMapped(code)
    }

    static func pollMayStart(suspended: Bool, mouseHeldInApp: Bool, modifiersDown: Bool) -> Bool {
        return !suspended && mouseHeldInApp && !modifiersDown
    }
}
