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

/// Gives its single child its natural height (never stretches it). At the minimum height the child sits 14 pt below the
/// top and 18 pt above the bottom; in a taller window the extra height is empty space split equally above and below.
struct CenteredBlock: Layout {
    static let top: CGFloat = 14
    static let bottom: CGFloat = 18

    private func natural(_ subviews: Subviews, width: CGFloat?) -> CGSize {
        subviews[0].sizeThatFits(ProposedViewSize(width: width, height: nil))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let child = natural(subviews, width: proposal.width)
        let needed = child.height + Self.top + Self.bottom
        return CGSize(width: proposal.width ?? child.width, height: max(needed, proposal.height ?? 0))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let child = natural(subviews, width: bounds.width)
        let extra = max(0, bounds.height - child.height - Self.top - Self.bottom)
        // 0...4 pt of extra goes to the top (14 -> 18) so the margins become equal, then the rest is split in half.
        let y = Self.top + min(extra, 4) + max(0, extra - 4) / 2
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY + y), anchor: .topLeading,
                          proposal: ProposedViewSize(width: bounds.width, height: child.height))
    }
}

// The octave text. In Touch Mode it follows the scrolled keyboard, so it watches the scroll state too.
struct OctaveLabel: View {
    @ObservedObject var piano: PianoEngine
    @ObservedObject var scroll: TouchScrollState

    var body: some View {
        Text(piano.octaveLabel).monospacedDigit().frame(minWidth: 80)
    }
}

struct ContentView: View {
    @ObservedObject var piano: PianoEngine

    private var header: some View {
        HStack(spacing: 10) {
            LogoView().offset(y: 0.5) // same render offset as the row, so the logo and the buttons share one vertical center
            Spacer()
            ScalePicker(piano: piano).offset(y: 0.5)
            KeyStepper(piano: piano).offset(y: 0.5)
            Picker("Soundfont", selection: Binding(get: { piano.currentFontID }, set: { piano.openRecent($0) })) {
                Text("Apple GM (built in)").tag(PianoEngine.builtInID)
                ForEach(piano.recentEntries) { entry in
                    Text(entry.name).tag(entry.id)
                }
            }
            .frame(width: 270)
            .offset(y: 0.5)
            Button("Load...") { piano.chooseSoundFont() }.offset(y: 0.5)
            InstrumentPicker(piano: piano).offset(y: 0.5) // header items render 0.5 pt (1 device pixel at 2x) lower than their layout position; render-only
        }
        .frame(height: 26) // keeps the row (and the window minimum height) at 26 pt although the logo is now 24 pt
    }

    private var octaveBox: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Octave (Z / X)").font(.caption).foregroundColor(.secondary)
            HStack {
                Button { piano.shiftOctave(-1) } label: { squareButtonLabel(dx: 0.15, dy: -1.2) { Text("-") } }
                    .accessibilityLabel("Octave down")
                OctaveLabel(piano: piano, scroll: piano.touchScroll)
                Button { piano.shiftOctave(1) } label: { squareButtonLabel(dx: 0.2, dy: -1.15) { Text("+") } }
                    .accessibilityLabel("Octave up")
            }
            .frame(height: 24)
        }
    }

    // Touch Mode only: replaces the octave control in the same spot.
    private var scrollBox: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Keyboard").font(.caption).foregroundColor(.secondary)
            ScrollSwitch(settings: piano.settings)
        }
    }

    private var pedalBox: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Pedal (Space)").font(.caption).foregroundColor(.secondary)
            PedalSwitch(piano: piano)
        }
    }

    private var controlsRow: some View {
        HStack(alignment: .center, spacing: 24) {
            if piano.touchModeOn {
                // Touch Mode: Scroll and Sustain switches sit 10 pt apart (same gap as the header buttons), not the row's 24 pt.
                HStack(alignment: .center, spacing: 10) { scrollBox; pedalBox }
            } else {
                octaveBox
                pedalBox
            }
            VelocityBox(levels: piano.levels)
            VolumeBox(piano: piano, levels: piano.levels)
            BendControl(piano: piano, bend: piano.bend)
            Spacer(minLength: 12)
            if piano.settings.showChord { ChordBox(piano: piano, notes: piano.noteState) }
        }
    }

    @ViewBuilder private var footer: some View {
        if !piano.midiSources.isEmpty {
            Text("MIDI: " + piano.midiSources.joined(separator: ", ")).font(.caption).foregroundColor(.secondary)
        }
    }

    var body: some View {
        CenteredBlock {
        VStack(spacing: 14) {
            header
            controlsRow
            if !piano.statusMessage.isEmpty { StatusBanner(piano: piano) }
            PianoKeyboard(piano: piano, notes: piano.noteState, scroll: piano.touchScroll)
                .frame(height: 210)
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Piano keyboard")
            footer
        }
        .padding(.horizontal, 18)
        }
        // Minimum window = the owner's mockup (_legacy/refs/window-mockup.png): 1200 x 387 pt including the 32 pt title bar,
        // so content 1200 x 355 pt. Width: the header and controls row need about 1180 pt (Round 28). Height: top pad 14,
        // header 26, gap 14, controls row 61 (chord box), gap 14, keyboard 210 (fixed), bottom pad 18 = 357 pt. CenteredBlock
        // (above) keeps the block at its natural height and centers it when the window is taller; the minimum height follows
        // the content, so a status banner or the MIDI footer raise it automatically.
        .frame(minWidth: 1200)
        .toolbar(removing: .title) // hides the 'macPiano' title text (traffic lights stay, title bar height unchanged)
    }
}
