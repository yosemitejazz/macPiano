import SwiftUI

// Transpose / Key chooser, same look as ScalePicker. It edits settings.transpose (semitones, -12...12).
// Scale off: the list is the transposition (+12 ... 0 ... -12). Scale on: the list is the 12 key names, C first.
struct KeyPicker: View {
    @ObservedObject var piano: PianoEngine
    @State private var open = false

    private var t: Int { return piano.settings.transpose }
    private var keyMode: Bool { return piano.scale != nil }

    private var title: String {
        if keyMode {
            return t == 0 ? "Key" : NoteNames.keyName(transpose: t, sharps: piano.sharps)
        }
        return t == 0 ? "Transpose" : NoteNames.signed(t)
    }

    private func choose(transpose v: Int) {
        piano.settings.transpose = v
        open = false
    }

    private var popoverContent: some View {
        let names = NoteNames.pitchClasses(sharps: piano.sharps)
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if keyMode {
                    ForEach(0..<12, id: \.self) { pc in
                        PresetRow(title: names[pc], selected: ((t % 12) + 12) % 12 == pc,
                                  action: { choose(transpose: NoteNames.transpose(forKey: pc, current: t)) })
                    }
                } else {
                    ForEach(Array((-12...12).reversed()), id: \.self) { v in
                        PresetRow(title: NoteNames.signed(v), selected: v == t, action: { choose(transpose: v) })
                    }
                }
            }
            .padding(12)
        }
        .frame(width: 140, height: keyMode ? 12 * 30 + 24 : 360)
    }

    var body: some View {
        Button { open.toggle() } label: {
            Text(title)
                .lineLimit(1)
                .frame(width: 70)
        }
        .accessibilityLabel(keyMode ? "Choose key" : "Choose transposition")
        .accessibilityValue(keyMode ? NoteNames.keyName(transpose: t, sharps: piano.sharps) : NoteNames.signed(t) + " semitones")
        .popover(isPresented: $open, arrowEdge: .bottom) { popoverContent }
        .onChange(of: open) { _, isOpen in
            piano.keysBlocked = isOpen
        }
    }
}
