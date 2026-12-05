import SwiftUI

// Transpose / Key stepper. It edits settings.transpose (semitones, -12...12).
// The middle text is the caption ('Transpose' with the scale off, 'Key' with a scale on) while the value is the
// default (0), like the Scale button's 'Scale' placeholder; otherwise it shows the value (+3, -2, E flat).
struct KeyStepper: View {
    @ObservedObject var piano: PianoEngine

    private var t: Int { return piano.settings.transpose }
    private var keyMode: Bool { return piano.scale != nil }

    private var text: String {
        return NoteNames.stepperText(transpose: t, keyMode: keyMode, sharps: piano.sharps)
    }

    private func step(_ delta: Int) {
        piano.settings.transpose = max(-12, min(12, t + delta))
    }

    var body: some View {
        HStack {
            Button { step(-1) } label: { Image(systemName: "chevron.down") }
                .accessibilityLabel("Down one semitone")
            Text(text)
                .monospacedDigit()
                .foregroundColor(t == 0 ? .secondary : .primary)
                .frame(width: 72)
                .accessibilityLabel(keyMode ? "Key" : "Transpose")
                .accessibilityValue(keyMode ? NoteNames.spoken(keyName: NoteNames.keyName(transpose: t, sharps: piano.sharps))
                                            : NoteNames.signed(t) + " semitones")
            Button { step(1) } label: { Image(systemName: "chevron.up") }
                .accessibilityLabel("Up one semitone")
        }
        .frame(height: 24)
        .fixedSize()
    }
}
