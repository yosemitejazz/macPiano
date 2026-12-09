import SwiftUI
import AppKit

// Which sources hold the sustain pedal down. The pedal is down if any of them is.
struct PedalState: Equatable {
    var locked = false   // the lock switch
    var space = false    // Space or Tab, held
    var mouse = false    // mouse held on the Sustain pill
    var midi = false     // MIDI CC64 from a keyboard

    var isDown: Bool { locked || space || mouse || midi }
    // While locked, the Space/Tab key and the mouse-hold on the pill are disabled; MIDI CC64 is not.
    mutating func setLocked(_ on: Bool) {
        locked = on
        if on { space = false; mouse = false }
    }
    mutating func setSpace(_ on: Bool) { if !locked { space = on } }
    mutating func setMouse(_ on: Bool) { if !locked { mouse = on } }
    // Physically pressed right now (everything except the lock); drives the pill's pressed look.
    var isHeld: Bool { space || mouse || midi }
}

// Pedal control: a rounded-rectangle track (small corner radii, not a capsule) with a Sustain button and a
// padlock. Button at the left = unlocked (neutral gray), at the right = locked (full accent color).
// Drag the button or click the padlock / track to toggle the lock; press and hold the button without
// dragging for a momentary pedal (only while unlocked). Sizes measured from the owner's Figma mockup.
struct PedalSwitch: View {
    @ObservedObject var piano: PianoEngine
    @State private var dragX: CGFloat? = nil   // pill offset while dragging
    @State private var dragged = false
    @State private var pressed = false         // pointer is down on the Sustain button (glass + grow)

    private let trackWidth: CGFloat = 100
    private let trackHeight: CGFloat = 28
    private let inset: CGFloat = 2
    private let pillWidth: CGFloat = 70
    private let trackRadius: CGFloat = 8
    private var pillRadius: CGFloat { trackRadius - inset }   // concentric: 6
    private var travel: CGFloat { trackWidth - 2 * inset - pillWidth }
    private var locked: Bool { piano.pedal.locked }
    // Bouncy release, like the native switch knob settling into place.
    private let spring = Animation.spring(response: 0.35, dampingFraction: 0.6)

    private var track: Color {
        Color(nsColor: NSColor(name: nil) { a in
            a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 0x30 / 255, green: 0x31 / 255, blue: 0x30 / 255, alpha: 1)
                : NSColor(srgbRed: 0xEC / 255, green: 0xEC / 255, blue: 0xEC / 255, alpha: 1)
        })
    }
    private var pill: Color {
        Color(nsColor: NSColor(name: nil) { a in
            a.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 0x3A / 255, green: 0x3A / 255, blue: 0x3C / 255, alpha: 1)
                : NSColor(srgbRed: 0xFA / 255, green: 0xFA / 255, blue: 0xFA / 255, alpha: 1)
        })
    }

    // Full accent fill while locked, and while the pedal is physically held (momentary press).
    private var accent: Bool { locked || piano.pedal.isHeld }

    private func setLock(_ on: Bool) {
        withAnimation(spring) { piano.setPedalLocked(on) }
    }

    // The drag is measured in the track's own coordinate space, so the button's grow effect and its
    // movement never change the numbers.
    private var pillGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("pedalTrack"))
            .onChanged { v in
                if !pressed { withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) { pressed = true } }
                if !locked && !piano.pedal.mouse { piano.setPedalMouse(true) }
                if abs(v.translation.width) > 3 { dragged = true }
                if dragged {
                    let base = locked ? travel : 0
                    dragX = min(travel, max(0, base + v.translation.width))
                }
            }
            .onEnded { _ in
                piano.setPedalMouse(false)
                withAnimation(spring) {
                    if dragged, let x = dragX { piano.setPedalLocked(x > travel / 2) }
                    dragX = nil
                    pressed = false
                }
                dragged = false
            }
    }

    private var pillHeight: CGFloat { trackHeight - 2 * inset }
    // How much the button grows while pressed (the native switch knob grows about 1.45x; this button is
    // wide and the track is small, so it grows by points: +10 wide, +6 high, centred on itself).
    private let growWidth: CGFloat = 10
    private let growHeight: CGFloat = 6

    // The moving Sustain button. While the pointer is down it becomes interactive Liquid Glass (macOS 26+)
    // and grows, like the knob of a native switch; on release it settles with a bounce and goes back to its
    // flat fill. Before macOS 26 it stays flat (only the bounce is new). The outer frame (hit area) never
    // changes size; the glass grows inside it and may overflow the track by a few points, as the native knob does.
    @ViewBuilder private var pillView: some View {
        if #available(macOS 26, *) {
            let grown = pressed
            let shape = RoundedRectangle(cornerRadius: grown ? trackRadius : pillRadius, style: .continuous)
            ZStack {
                ZStack {
                    shape.fill(accent ? Color.accentColor : pill).opacity(grown ? 0 : 1)
                    Text("Sustain").font(.system(size: 13.5)).foregroundColor(accent ? .white : .primary)
                }
                .frame(width: pillWidth + (grown ? growWidth : 0), height: pillHeight + (grown ? growHeight : 0))
                .glassEffect(grown ? (accent ? Glass.regular.tint(.accentColor).interactive() : Glass.regular.interactive()) : Glass.identity,
                             in: shape)
            }
            .frame(width: pillWidth, height: pillHeight)
            .contentShape(Rectangle())
            .gesture(pillGesture)
            .accessibilityLabel("Sustain pedal")
            .accessibilityAddTraits(.isButton)
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: pillRadius, style: .continuous).fill(accent ? Color.accentColor : pill)
                Text("Sustain").font(.system(size: 13.5)).foregroundColor(accent ? .white : .primary)
            }
            .frame(width: pillWidth, height: pillHeight)
            .contentShape(Rectangle())
            .gesture(pillGesture)
            .accessibilityLabel("Sustain pedal")
            .accessibilityAddTraits(.isButton)
        }
    }

    var body: some View {
        let offset = dragX ?? (locked ? travel : 0)
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: trackRadius, style: .continuous).fill(track)

            // Both padlocks stay in the view permanently, each in a fixed slot, never animated:
            // closed at the right end, open at the left end. The pill (drawn after them, so on top)
            // covers the one at its end and reveals the other as it slides away.
            Image(systemName: "lock.fill")
                .frame(width: trackWidth - 2 * inset - pillWidth, height: trackHeight)
                .offset(x: inset + pillWidth)
                .transaction { $0.animation = nil }
            Image(systemName: "lock.open.fill")
                .frame(width: trackWidth - 2 * inset - pillWidth, height: trackHeight)
                .offset(x: inset)
                .transaction { $0.animation = nil }

            pillView
            .offset(x: inset + offset)
            .gesture(pillGesture)
            .accessibilityLabel("Sustain pedal")
            .accessibilityAddTraits(.isButton)
        }
        .font(.system(size: 11))
        .foregroundColor(.secondary)
        .frame(width: trackWidth, height: trackHeight)
        .coordinateSpace(name: "pedalTrack")
        // Invisible hit area: 4 pt more above and below (36 pt high, Apple's touch target) without changing the
        // look or the layout; the gap to the neighbours (24 pt) is not touched.
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture { setLock(!locked) }
        .padding(.vertical, -4)
        .animation(spring, value: locked)
        .animation(spring, value: pressed)
        .animation(.easeInOut(duration: 0.15), value: accent)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Pedal lock")
        .accessibilityValue(locked ? "locked" : "unlocked")
        .accessibilityAction(named: "Toggle lock") { setLock(!locked) }
    }
}
