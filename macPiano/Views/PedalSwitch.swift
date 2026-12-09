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
    @State private var pressed = false         // pointer is down on the Sustain button (size: grows, springs back)
    @State private var lens = false            // the clear glass lens is showing (fades in quickly, fades out when it settles)
    @Environment(\.controlActiveState) private var activeState

    private let trackWidth: CGFloat = 100
    private let trackHeight: CGFloat = 28
    private let inset: CGFloat = 2
    private let pillWidth: CGFloat = 70
    private let trackRadius: CGFloat = 8
    private var pillRadius: CGFloat { trackRadius - inset }   // concentric: 6
    private var travel: CGFloat { trackWidth - 2 * inset - pillWidth }
    private var locked: Bool { piano.pedal.locked }
    // Gentle bounce when the button settles, like the native switch knob (small overshoot).
    private let spring = Animation.spring(response: 0.3, dampingFraction: 0.72)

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
    // In a window that is not active the accent turns gray, like every native accent control.
    private var inactive: Bool { activeState == .inactive }
    private var accentFill: Color {
        inactive ? Color(nsColor: .unemphasizedSelectedContentBackgroundColor) : Color.accentColor
    }

    private func setLock(_ on: Bool) {
        withAnimation(spring) { piano.setPedalLocked(on) }
    }

    // The drag is measured in the track's own coordinate space, so the button's grow effect and its
    // movement never change the numbers.
    private var pillGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("pedalTrack"))
            .onChanged { v in
                if !pressed {
                    withAnimation(spring) { pressed = true }
                    withAnimation(.easeOut(duration: 0.1)) { lens = true }
                }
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
                withAnimation(.easeInOut(duration: 0.18)) { lens = false }
                dragged = false
            }
    }

    private var pillHeight: CGFloat { trackHeight - 2 * inset }
    // While pressed the button becomes a clear Liquid Glass lens a little bigger than itself (like the knob of a
    // native switch). Modest: +10 wide, +6 high (30 pt, 1 pt past the 28 pt track at each side).
    private let lensGrowWidth: CGFloat = 10
    private let lensGrowHeight: CGFloat = 6
    private let lensInset: CGFloat = 4           // the fill seen through the lens is this much smaller than the lens

    // How far toward the "locked" look the fill is: follows the drag position while dragging (gray -> accent),
    // otherwise 1 when the pedal is engaged (locked, or held), 0 when not.
    private var fillAmount: CGFloat {
        if let x = dragX { return travel > 0 ? min(1, max(0, x / travel)) : 0 }
        return accent ? 1 : 0
    }

    // The fill: neutral gray with the accent color cross-faded over it by position.
    private func fill(_ shape: RoundedRectangle) -> some View {
        ZStack {
            shape.fill(pill)
            shape.fill(accentFill).opacity(fillAmount)
        }
    }

    // The moving Sustain button.
    // At rest: a flat opaque fill (gray, or the full accent when the pedal is engaged), exactly the v1 look.
    // Pressed (macOS 26+): the button grows a little and turns into a CLEAR Liquid Glass lens (real glass, not tinted):
    // you see the track through it, with the lens rim around a slightly smaller, translucent version of the fill whose
    // color cross-fades between gray and accent with the drag position. On release it settles with a small bounce and
    // the lens solidifies back into the flat fill. Before macOS 26 only the flat look is used.
    // The outer 70x24 frame (hit area) never changes size.
    @ViewBuilder private var pillView: some View {
        let onFill = fillAmount > 0.5
        if #available(macOS 26, *) {
            let w = pillWidth + (pressed ? lensGrowWidth : 0)
            let h = pillHeight + (pressed ? lensGrowHeight : 0)
            let lensShape = RoundedRectangle(cornerRadius: pressed ? pillRadius + 2 : pillRadius, style: .continuous)
            let inner = RoundedRectangle(cornerRadius: pressed ? pillRadius - 1 : pillRadius, style: .continuous)
            ZStack {
                // The glass lens itself: nothing but the system's clear glass in the lens shape. Hidden at rest.
                Color.clear
                    .frame(width: w, height: h)
                    .glassEffect(.clear.interactive(), in: lensShape)
                    .opacity(lens ? 1 : 0)
                // The fill: full size and opaque at rest; inset and see-through inside the lens.
                fill(inner)
                    .opacity(lens ? 0.9 : 1)
                    .padding(pressed ? lensInset : 0)
                    .frame(width: w, height: h)
                Text("Sustain")
                    .font(.system(size: 13.5))
                    .foregroundColor(lens ? .primary : (onFill ? (inactive ? .primary : .white) : .primary))
                    .transaction { $0.animation = nil }   // the label color switches at once (a fade would pass through gray)
            }
            .frame(width: pillWidth, height: pillHeight)
            .contentShape(Rectangle())
            .gesture(pillGesture)
            .accessibilityLabel("Sustain pedal")
            .accessibilityAddTraits(.isButton)
        } else {
            ZStack {
                fill(RoundedRectangle(cornerRadius: pillRadius, style: .continuous))
                Text("Sustain").font(.system(size: 13.5)).foregroundColor(onFill && !inactive ? .white : .primary)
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
        .animation(.easeInOut(duration: 0.15), value: accent)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Pedal lock")
        .accessibilityValue(locked ? "locked" : "unlocked")
        .accessibilityAction(named: "Toggle lock") { setLock(!locked) }
    }
}
