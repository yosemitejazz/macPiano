import SwiftUI

// Transpose / Key stepper. It edits settings.transpose (semitones, -12...12).
// The middle text is the caption ('Transpose' with the scale off, 'Key' with a scale on) while the value is the
// default (0), like the Scale button's 'Scale' placeholder; otherwise it shows the value (+3, -2, E flat).
// Label for a square 24 x 24 pt native bordered button (standing instruction: stepper buttons are 24 x 24 squares
// and their glyph is optically centered, measured by ink). A native bordered button adds 24 pt of width and 8 pt of
// height around its label (measured), so the label is zero width and 16 pt high and the glyph is an overlay: the
// bezel comes out exactly 24 x 24. (dx, dy) in points (+ = right / down) move the glyph so its INK bounding box is
// centered in the bezel; SF glyphs and text have asymmetric boxes, so each glyph gets its own measured offset.
func squareButtonLabel<G: View>(dx: CGFloat, dy: CGFloat, @ViewBuilder glyph: () -> G) -> some View {
    Color.clear
        .frame(width: 0, height: 16)
        .overlay(glyph().fixedSize().offset(x: dx, y: dy))
}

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

    // Square 24x24 pt bezel with an optically centered glyph (see squareButtonLabel).
    private func chevron(_ name: String, dx: CGFloat, dy: CGFloat) -> some View {
        squareButtonLabel(dx: dx, dy: dy) { Image(systemName: name).font(.system(size: 11)) }
    }

    var body: some View {
        HStack {
            Button { step(-1) } label: { chevron("chevron.down", dx: 0, dy: -0.4) }
                .accessibilityLabel("Down one semitone")
            Text(text)
                .monospacedDigit()
                .foregroundColor(t == 0 ? .secondary : .primary)
                .frame(width: 72, height: 24)
                .accessibilityLabel(keyMode ? "Key" : "Transpose")
                .accessibilityValue(keyMode ? NoteNames.spoken(keyName: NoteNames.keyName(transpose: t, sharps: piano.sharps))
                                            : NoteNames.signed(t) + " semitones")
            Button { step(1) } label: { chevron("chevron.up", dx: 0, dy: -0.4) }
                .accessibilityLabel("Up one semitone")
        }
        .frame(height: 24)
        .fixedSize()
    }
}
