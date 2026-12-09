import Foundation

// When the hardware key-state poll may START a note.
// Key events only reach the app through the event monitor while macPiano really owns the keyboard.
// The poll reads the physical keyboard whoever has focus, so on its own it plays while Spotlight, Raycast,
// an input method or any other system panel is taking the typing. It may therefore only start a key when
// a mouse button went down inside macPiano and is still held (a control is tracking the mouse, which
// can stop key events). Releases are always taken from the poll (see PianoEngine.pollKeys).
enum KeyInputPolicy {
    static func pollMayStart(suspended: Bool, mouseHeldInApp: Bool, modifiersDown: Bool) -> Bool {
        return !suspended && mouseHeldInApp && !modifiersDown
    }
}
