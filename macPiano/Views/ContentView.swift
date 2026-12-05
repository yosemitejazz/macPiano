import SwiftUI

struct StatusBanner: View {
    @ObservedObject var piano: PianoEngine

    var body: some View {
        let message = piano.statusMessage
        let failed = message.hasPrefix("Could not load") || message.hasPrefix("That file no longer")
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
            Text(message).font(.callout)
            Spacer()
            if failed {
                Button("Choose Another...") { piano.chooseSoundFont() }
            }
            Button("Dismiss") { piano.dismissStatus() }
        }
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.orange.opacity(0.15)))
        .accessibilityElement(children: .combine)
    }
}

struct ContentView: View {
    @ObservedObject var piano: PianoEngine

    private var header: some View {
        HStack(spacing: 10) {
            LogoView()
            Spacer()
            Picker("Soundfont", selection: Binding(get: { piano.currentFontID }, set: { piano.openRecent($0) })) {
                Text("Apple GM (built in)").tag(PianoEngine.builtInID)
                ForEach(piano.recentEntries) { entry in
                    Text(entry.name).tag(entry.id)
                }
            }
            .frame(width: 270)
            Button("Load...") { piano.chooseSoundFont() }
            InstrumentPicker(piano: piano)
            ScalePicker(piano: piano)
        }
    }

    private var octaveBox: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Octave (Z / X)").font(.caption).foregroundColor(.secondary)
            HStack {
                Button("-") { piano.shiftOctave(-1) }
                    .accessibilityLabel("Octave down")
                Text(piano.octaveLabel).monospacedDigit().frame(minWidth: 80)
                Button("+") { piano.shiftOctave(1) }
                    .accessibilityLabel("Octave up")
            }
            .frame(height: 24)
        }
    }

    private var pedalBox: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Sustain (Space)").font(.caption).foregroundColor(.secondary)
            Toggle("Pedal", isOn: Binding(get: { piano.sustainOn }, set: { piano.setSustain($0) }))
                .toggleStyle(.button)
                .accessibilityLabel("Sustain pedal")
                .frame(height: 24)
        }
    }

    private var controlsRow: some View {
        HStack(alignment: .center, spacing: 24) {
            octaveBox
            VelocityBox(levels: piano.levels)
            VolumeBox(piano: piano, levels: piano.levels)
            BendControl(piano: piano, bend: piano.bend)
            pedalBox
            Spacer(minLength: 12)
            if piano.settings.showChord { ChordBox(piano: piano, notes: piano.noteState) }
        }
    }

    private var footer: some View {
        let midiText = piano.midiSources.isEmpty ? "no MIDI devices found" : piano.midiSources.joined(separator: ", ")
        return Text("MIDI: " + midiText).font(.caption).foregroundColor(.secondary)
    }

    var body: some View {
        VStack(spacing: 14) {
            header
            controlsRow
            if !piano.statusMessage.isEmpty { StatusBanner(piano: piano) }
            PianoKeyboard(piano: piano, notes: piano.noteState)
                .frame(height: 210)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Piano keyboard")
            footer
        }
        .padding(18)
        .frame(minWidth: 1040, minHeight: 470)
    }
}
