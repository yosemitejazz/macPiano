import SwiftUI
import AppKit

// Which sources hold the sustain pedal down. The pedal is down if any of them is.
struct PedalState: Equatable {
    var locked = false   // the lock switch
    var space = false    // Space or Tab, held
    var mouse = false    // mouse held on the Sustain pill
    var midi = false     // MIDI CC64 from a keyboard

    var isDown: Bool { locked || space || mouse || midi }
    // Physically pressed right now (everything except the lock); drives the pill's pressed look.
    var isHeld: Bool { space || mouse || midi }
}

// Pedal control: a track with a Sustain pill and a padlock. Pill at the left = unlocked,
// pill at the right = locked. Drag the pill or click the padlock / track to toggle the lock;
// press and hold the pill without dragging for a momentary pedal.
struct PedalSwitch: View {
    @ObservedObject var piano: PianoEngine
    @State private var dragX: CGFloat? = nil   // pill offset while dragging
    @State private var dragged = false

    private let trackWidth: CGFloat = 104
    private let trackHeight: CGFloat = 24
    private let inset: CGFloat = 2
    private let pillWidth: CGFloat = 64
    private var travel: CGFloat { trackWidth - 2 * inset - pillWidth }
    private var locked: Bool { piano.pedal.locked }
    private let spring = Animation.spring(response: 0.3, dampingFraction: 0.8)

    private var track: Color {
        Color(nsColor: NSColor(name: nil) { a in
            a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 0x2A / 255, green: 0x2A / 255, blue: 0x2C / 255, alpha: 1)
                : NSColor(srgbRed: 0xE3 / 255, green: 0xE3 / 255, blue: 0xE5 / 255, alpha: 1)
        })
    }
    private var pill: Color {
        Color(nsColor: NSColor(name: nil) { a in
            a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 0x3A / 255, green: 0x3A / 255, blue: 0x3C / 255, alpha: 1)
                : NSColor(srgbRed: 0xFA / 255, green: 0xFA / 255, blue: 0xFA / 255, alpha: 1)
        })
    }

    private func setLock(_ on: Bool) {
        withAnimation(spring) { piano.setPedalLocked(on) }
    }

    private var pillGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                if !piano.pedal.mouse { piano.setPedalMouse(true) }
                if abs(v.translation.width) > 3 { dragged = true }
                if dragged {
                    let base = locked ? travel : 0
                    dragX = min(travel, max(0, base + v.translation.width))
                }
            }
            .onEnded { _ in
                piano.setPedalMouse(false)
                if dragged, let x = dragX { setLock(x > travel / 2) }
                withAnimation(spring) { dragX = nil }
                dragged = false
            }
    }

    var body: some View {
        let offset = dragX ?? (locked ? travel : 0)
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: trackHeight / 2).fill(track)

            // Padlock at the end the pill is not at: closed = what the right end does, open = left end.
            Image(systemName: "lock.fill")
                .opacity(locked ? 0 : 1)
                .frame(width: trackWidth - 2 * inset - pillWidth, height: trackHeight)
                .offset(x: inset + pillWidth)
                .allowsHitTesting(false)
            Image(systemName: "lock.open.fill")
                .opacity(locked ? 1 : 0)
                .frame(width: trackWidth - 2 * inset - pillWidth, height: trackHeight)
                .offset(x: inset)

            ZStack {
                RoundedRectangle(cornerRadius: (trackHeight - 2 * inset) / 2).fill(pill)
                RoundedRectangle(cornerRadius: (trackHeight - 2 * inset) / 2)
                    .fill(Color.accentColor.opacity(piano.pedal.isHeld ? 0.3 : 0))
                Text("Sustain").font(.system(size: 12)).foregroundColor(.primary)
            }
            .frame(width: pillWidth, height: trackHeight - 2 * inset)
            .offset(x: inset + offset)
            .gesture(pillGesture)
            .accessibilityLabel("Sustain pedal")
            .accessibilityAddTraits(.isButton)
        }
        .font(.system(size: 11))
        .foregroundColor(.secondary)
        .frame(width: trackWidth, height: trackHeight)
        .contentShape(Rectangle())
        .onTapGesture { setLock(!locked) }
        .animation(spring, value: locked)
        .animation(.easeInOut(duration: 0.15), value: piano.pedal.isHeld)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Pedal lock")
        .accessibilityValue(locked ? "locked" : "unlocked")
        .accessibilityAction(named: "Toggle lock") { setLock(!locked) }
    }
}
