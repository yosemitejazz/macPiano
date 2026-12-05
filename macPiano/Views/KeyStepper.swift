import SwiftUI

// Transpose / Key stepper, same look as the octave control. It edits settings.transpose (semitones, -12...12).
// Scale off: caption 'Transpose', value is the signed semitone count. Scale on: caption 'Key', value is the key name.
struct KeyStepper: View {
    @ObservedObject var piano: PianoEngine

    private var t: Int { return piano.settings.transpose }
    private var keyMode: Bool { return piano.scale != nil }

    private var valueText: String {
        return keyMode ? NoteNames.keyName(transpose: t, sharps: piano.sharps) : NoteNames.signed(t)
    }

    private func step(_ delta: Int) {
        piano.settings.transpose = max(-12, min(12, t + delta))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(keyMode ? "Key" : "Transpose").font(.caption).foregroundColor(.secondary)
            HStack {
                Button("-") { step(-1) }
                    .accessibilityLabel(keyMode ? "Key down" : "Transpose down")
                Text(valueText).monospacedDigit().frame(minWidth: 40)
                    .accessibilityLabel(keyMode ? "Key" : "Transpose")
                    .accessibilityValue(keyMode ? NoteNames.spoken(keyName: valueText) : valueText + " semitones")
                Button("+") { step(1) }
                    .accessibilityLabel(keyMode ? "Key up" : "Transpose up")
            }
            .frame(height: 24)
        }
        .fixedSize()
        // The button row (not the caption) lines up with the other header controls.
        .alignmentGuide(VerticalAlignment.center) { d in d.height - 12 }
    }
}
