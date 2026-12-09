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
    @Environment(\.controlActiveState) private var activeState
    @Environment(\.colorScheme) private var scheme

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
                if !pressed { withAnimation(spring) { pressed = true } }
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
    // While pressed the button becomes a clear Liquid Glass lens a little bigger than itself (like the knob of a
    // native switch). Modest: +10 wide, +6 high (30 pt, 1 pt past the 28 pt track at each side).
    private let lensGrowWidth: CGFloat = 10
    private let lensGrowHeight: CGFloat = 6

    // How far toward the "locked" look the fill is: follows the drag position while dragging (gray -> accent),
    // otherwise 1 when the pedal is engaged (locked, or held), 0 when not.
    private var fillAmount: CGFloat {
        if let x = dragX { return travel > 0 ? min(1, max(0, x / travel)) : 0 }
        // Pointer down: the colour starts from where the button IS (locked = accent, unlocked = gray) and only moves
        // with the drag. The momentary "pedal is down" state must not paint the accent here, or a press on the gray
        // button would jump to full green and then drop back as soon as it moves.
        if pressed { return locked ? 1 : 0 }
        return accent ? 1 : 0
    }

    // The fill: neutral gray with the accent color cross-faded over it by position.
    private func fill(_ shape: RoundedRectangle) -> some View {
        ZStack {
            shape.fill(pill)
            shape.fill(accentFill).opacity(fillAmount)
        }
    }

    // The moving Sustain button: ONE button at any moment.
    // At rest: a flat opaque fill (gray, or the full accent when the pedal is engaged), the v1 look, and no glass
    // anywhere in the view tree (glassEffect draws its rim even when faded, so it is removed, not hidden).
    // Pressed (macOS 26+): the same shape grows (+10 x +6 pt) and the flat fill gives way to ONE clear Liquid Glass
    // lens filling the whole shape. No inner rect, no second edge.
    // Lens colour (Round 42): a gray glass tint that fades out as the drag goes toward "locked", plus a translucent
    // accent wash that fades in (accent opacity 0 -> 0.85, both completed at 60% of the drag). Both follow the same `amount`, so the colour is continuous
    // from wherever the button starts and mid-drag is a lighter see-through green, never gray-green mud.
    // The flat fill and the lens never fade at the same time: on press the lens comes in first and the flat fill
    // leaves after it (delayed), on release the flat fill comes back first and the lens leaves after it, so the
    // button is never half transparent (that was the "blink" on quick clicks).
    // The label colour follows the fill amount; an inactive window uses the unemphasized gray and primary text.
    // The outer 70x24 frame (hit area) never changes size. Single source of truth: `pressed`.
    @ViewBuilder private var pillView: some View {
        let amount = fillAmount
        let labelColor: Color = inactive ? .primary : Color.primary.mix(with: .white, by: labelWhite(amount))
        let shape = RoundedRectangle(cornerRadius: pillRadius, style: .continuous)
        // The gray -> green change is finished at 60% of the way, so the middle of the drag is already a clean green
        // (a straight blend leaves a dark gray-green in dark mode).
        let wash = min(1, amount / 0.6)
        ZStack {
            contactShadow
            fill(shape)
                .opacity(pressed ? 0 : 1)
                .animation(pressed ? .easeIn(duration: 0.1).delay(0.07) : .easeOut(duration: 0.08), value: pressed)
            if #available(macOS 26, *), pressed {
                Color.clear
                    .glassEffect(.clear.tint(pill.opacity(0.75 * (1 - wash))).interactive(), in: shape)
                    .overlay(shape.fill(accentFill.opacity(0.85 * pow(wash, 0.8))).allowsHitTesting(false))
                    .transition(.asymmetric(
                        insertion: .opacity.animation(.easeOut(duration: 0.1)),
                        removal: .opacity.animation(.easeIn(duration: 0.1).delay(0.07))))
            }
        }
        .frame(width: pillWidth, height: pillHeight)
        // Grow as ONE unit (fill + lens): the glass layer does not follow an animated frame, it jumps to the final
        // size and left a smaller flat button inside it for a few frames. A scale transform moves both together.
        .scaleEffect(x: pressed ? (pillWidth + lensGrowWidth) / pillWidth : 1,
                     y: pressed ? (pillHeight + lensGrowHeight) / pillHeight : 1)
        .background(liftShadow)   // outside the grow transform: its own numbers, same spring
        .overlay(
            Text("Sustain")
                .font(.system(size: 13.5))
                .foregroundColor(labelColor)
                .allowsHitTesting(false))
        .animation(.easeInOut(duration: 0.2), value: inactive)   // window activates on the click: fade, never jump
        .contentShape(Rectangle())
        .accessibilityLabel("Sustain pedal")
        .accessibilityAddTraits(.isButton)
    }

    // Drop shadow, matched to the native slider thumb (Round 43; measured on the Velocity slider with CGEvent presses +
    // screencapture at 2x, light and dark). Two black layers, both driven only by `pressed` in the button's own spring:
    // (1) a contact shadow of the button shape, always on and inside the grow transform, so it follows the button and
    //     its lens exactly (native at rest: ~7% darker right under the thumb, ~4% above, gone within ~8 pt);
    // (2) a lifted blob that fades in only while pressed, ~5 pt under the lens (native: peak 6% in light, 19% in dark,
    //     about 20 pt wide for a 26 pt thumb, gone ~13 pt below the lens). Nothing is clipped: no parent clips the track.
    private var contactShadow: some View {
        RoundedRectangle(cornerRadius: pillRadius, style: .continuous)
            .fill(Color.black.opacity(scheme == .dark ? Self.contactDark : Self.contactLight))
            .blur(radius: Self.contactBlur)
            .offset(y: Self.contactY)
            .allowsHitTesting(false)
    }
    private var liftShadow: some View {
        RoundedRectangle(cornerRadius: 4, style: .continuous)
            .fill(Color.black.opacity(pressed ? (scheme == .dark ? Self.liftDark : Self.liftLight) : 0))
            .frame(width: Self.liftWidth, height: Self.liftHeight)
            .blur(radius: Self.liftBlur)
            .offset(y: pressed ? Self.liftY : Self.liftRestY)
            .allowsHitTesting(false)
    }
    private static let contactLight = 0.10, contactDark = 0.14
    private static let contactBlur: CGFloat = 2.5, contactY: CGFloat = 1
    private static let liftLight = 0.06, liftDark = 0.20
    private static let liftBlur: CGFloat = 3, liftY: CGFloat = 20, liftRestY: CGFloat = 8
    private static let liftWidth: CGFloat = 60, liftHeight: CGFloat = 8

    // Label goes from primary to white between 35% and 85% of the way to locked, so it stays readable on the pale
    // see-through mid-drag lens and is white on the full accent.
    private func labelWhite(_ a: CGFloat) -> CGFloat {
        let t = min(1, max(0, (a - 0.35) / 0.5))
        return t * t * (3 - 2 * t)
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
