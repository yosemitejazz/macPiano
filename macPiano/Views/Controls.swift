import SwiftUI

struct BendControl: View {
    @ObservedObject var piano: PianoEngine
    @ObservedObject var bend: BendState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Pitch bend (1 / 2)").font(.caption).foregroundColor(.secondary)
            Slider(value: Binding(get: { bend.value }, set: { piano.setBend($0) }), in: -1...1, onEditingChanged: { editing in
                if !editing { piano.setBendTarget(0) }
            })
            .frame(minWidth: 130, idealWidth: 190, maxWidth: 240)
            .frame(height: 24)
            .accessibilityLabel("Pitch bend")
            .accessibilityValue(String(format: "%+.1f semitones", bend.value * Double(piano.bendRange)))
        }
    }
}

struct VelocityBox: View {
    @ObservedObject var levels: LevelState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Velocity (C / V): " + String(levels.velocity)).font(.caption).foregroundColor(.secondary)
            Slider(value: Binding(get: { Double(levels.velocity) }, set: { levels.velocity = Int($0.rounded()) }), in: 1...127)
                .frame(minWidth: 90, idealWidth: 130, maxWidth: 180)
                .frame(height: 24)
                .accessibilityLabel("Velocity")
                .accessibilityValue(String(levels.velocity))
        }
    }
}

struct VolumeBox: View {
    let piano: PianoEngine
    @ObservedObject var levels: LevelState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Volume").font(.caption).foregroundColor(.secondary)
            Slider(value: Binding(get: { levels.volume }, set: { piano.setVolume($0) }), in: 0...1)
                .frame(minWidth: 80, idealWidth: 110, maxWidth: 150)
                .frame(height: 24)
                .accessibilityLabel("Volume")
                .accessibilityValue(String(Int(levels.volume * 100)) + " percent")
        }
    }
}

// Shows the chord being played, like the display in Logic Pro.
struct ChordBox: View {
    @ObservedObject var piano: PianoEngine
    @ObservedObject var notes: NoteState

    var body: some View {
        let chord = piano.chordName
        VStack(spacing: 2) {
            Text(chord ?? "-")
                .font(.system(size: 26, weight: .medium, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(minWidth: 120, idealWidth: 170, maxWidth: 190)
            Text("Chord").font(.system(size: 10, weight: .semibold)).foregroundColor(.secondary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.1)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Chord")
        .accessibilityValue(chord ?? "none")
    }
}
