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
    // Held by something other than the pointer (Space / Tab, MIDI CC64); drives the switch's momentary accent tint.
    // The mouse is left out on purpose: pressing the switch itself must not change how it looks (it looks exactly
    // like the Scroll switch, which has no momentary source), the colour changes only when the lock changes.
    var isHeld: Bool { space || midi }
}

// Reusable lock switch (the Sustain pedal switch and the Touch Mode Scroll switch share it): a rounded-rectangle track (small corner radii, not a capsule) with a Sustain button and a
// padlock. Button at the left = unlocked (neutral gray), at the right = locked (full accent color).
// Drag the button or click the padlock / track to toggle the lock; press and hold the button without
// dragging for a momentary pedal (only while unlocked). Sizes measured from the owner's Figma mockup.
struct LockSwitch: View {
    var title: String                 // text on the button ('Sustain', 'Scroll')
    var buttonLabel: String           // VoiceOver label of the button
    var lockLabel: String             // VoiceOver label of the track
    var onWord = "locked"             // VoiceOver value words
    var offWord = "unlocked"
    var locked: Bool                  // switch position (button at the right = true)
    var held: Bool = false            // momentarily down by another source (Space, MIDI): accent look without being locked
    var onSetLocked: (Bool) -> Void
    var onHold: ((Bool) -> Void)? = nil   // press-and-hold without dragging (momentary); nil = not supported

    @State private var dragX: CGFloat? = nil   // pill offset while dragging
    @State private var dragged = false
    @State private var holding = false
    @Environment(\.controlActiveState) private var activeState

    private let trackWidth: CGFloat = 100
    private let trackHeight: CGFloat = 28
    private let inset: CGFloat = 2
    private let pillWidth: CGFloat = 70
    private let trackRadius: CGFloat = 8
    private var pillRadius: CGFloat { trackRadius - inset }   // concentric: 6
    private var travel: CGFloat { trackWidth - 2 * inset - pillWidth }
    private let spring = Animation.spring(response: 0.3, dampingFraction: 0.8)
    private let colorFade = Animation.easeInOut(duration: 0.15)   // pill colour changes (momentary hold, lock, window activation)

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
    private var accent: Bool { locked || held }
    // An inactive window shows the accent fill as the system's unemphasized gray, like native accent controls.
    private var inactive: Bool { activeState == .inactive }
    private var accentFill: Color {
        inactive ? Color(nsColor: .unemphasizedSelectedContentBackgroundColor) : Color.accentColor
    }

    private func setLock(_ on: Bool) {
        withAnimation(spring) { onSetLocked(on) }
    }

    private var pillGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                if !locked && !holding { holding = true; onHold?(true) }
                if abs(v.translation.width) > 3 { dragged = true }
                if dragged {
                    let base = locked ? travel : 0
                    dragX = min(travel, max(0, base + v.translation.width))
                }
            }
            .onEnded { _ in
                holding = false
                onHold?(false)
                if dragged, let x = dragX { setLock(x > travel / 2) }
                withAnimation(spring) { dragX = nil }
                dragged = false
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

            // Implicit animations are scoped (Round 50). On the whole switch they also animated the switch's own layout:
            // at launch `inactive` flips while the window is first laid out, so the track, pill and padlocks glided in
            // from another position. Any `.animation(_, value: inactive)` on a view that has geometry does that (also on
            // the fill and the label alone), so the colour fades use the body form, which animates only the colour
            // modifier inside it, never position; the move on the pill reacts to `locked` only (unchanged at launch).
            ZStack {
                RoundedRectangle(cornerRadius: pillRadius, style: .continuous)
                    .animation(colorFade) { $0.foregroundStyle(accent ? accentFill : pill) }
                Text(title).font(.system(size: 13.5))
                    .animation(colorFade) { $0.foregroundColor(accent && !inactive ? .white : .primary) }
            }
            .frame(width: pillWidth, height: trackHeight - 2 * inset)
            .offset(x: inset + offset)
            .animation(spring, value: locked)
            .gesture(pillGesture)
            .accessibilityLabel(buttonLabel)
            .accessibilityAddTraits(.isButton)
        }
        .font(.system(size: 11))
        .foregroundColor(.secondary)
        .frame(width: trackWidth, height: trackHeight)
        .contentShape(Rectangle())
        .onTapGesture { setLock(!locked) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(lockLabel)
        .accessibilityValue(locked ? onWord : offWord)
        .accessibilityAction(named: "Toggle lock") { setLock(!locked) }
    }
}

// The Sustain pedal switch (Space / Tab, mouse hold, MIDI CC64 all feed PedalState).
struct PedalSwitch: View {
    @ObservedObject var piano: PianoEngine

    var body: some View {
        LockSwitch(title: "Sustain", buttonLabel: "Sustain pedal", lockLabel: "Pedal lock",
                   locked: piano.pedal.locked, held: piano.pedal.isHeld,
                   onSetLocked: { piano.setPedalLocked($0) },
                   onHold: { piano.setPedalMouse($0) })
    }
}

// Touch Mode only: the Scroll switch, same design as the pedal switch. On (button right, full accent) = one or two
// fingers scroll the keyboard sideways; off = no scrolling. Saved in AppSettings.touchScroll.
struct ScrollSwitch: View {
    @ObservedObject var settings: AppSettings

    var body: some View {
        LockSwitch(title: "Scroll", buttonLabel: "Scroll", lockLabel: "Scroll lock", onWord: "on", offWord: "off",
                   locked: settings.touchScroll,
                   onSetLocked: { settings.touchScroll = $0 })
    }
}
