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

    // The fill: neutral gray with the accent color cross-faded over it by `amount` (0 gray ... 1 accent).
    // Round 45: while pressed the gray layer is hidden (`grayShown` false) so a not-yet-green button is plain clear
    // glass; the accent layer still fades in over it by `amount` and is fully opaque at 1.
    private func fill(_ shape: RoundedRectangle, amount: CGFloat, grayShown: Bool = true) -> some View {
        ZStack {
            shape.fill(pill)
                .opacity(grayShown ? 1 : 0)
                // Press: the lens comes in first, then the gray leaves. Release: the gray is back before the lens goes.
                .animation(grayShown ? .easeInOut(duration: 0.1) : .easeInOut(duration: 0.1).delay(0.07),
                           value: grayShown)
            shape.fill(accentFill).opacity(amount)
        }
    }

    // The moving Sustain button: ONE button at any moment.
    // At rest: a flat opaque fill (gray, or the full accent when the pedal is engaged), the v1 look, and no glass
    // anywhere in the view tree (glassEffect draws its rim even when faded, so it is removed, not hidden).
    // Pressed (macOS 26+): the same shape grows (+10 x +6 pt) and ONE clear Liquid Glass lens (no tint) is laid over
    // the SAME opaque fill, which never leaves. Round 44: the lens used to be glass over the track with a translucent
    // accent wash on top (0.85 opacity), so the track, the contact shadow and the glass material showed through and the
    // pressed colour came out duller than the resting one (dark mode: 137,194,105 resting vs 130,179,103 pressed; gray
    // 75,75,77 vs 60,60,62). The fill under the glass is opaque, so the colour is the resting colour; the glass only
    // adds its rim, highlight and interactive bounce. The fill also stays put while the lens comes and goes, so a
    // quick click can no longer blink (only the lens fades, over an unchanged fill).
    // Drag colour: the gray -> accent change is finished at 60% of the drag (`wash`), so mid-drag is already a clean
    // green and not a dark gray-green blend; at the ends (0 / 1) it is exactly the resting colour.
    // Round 45: pressed and not yet green (fill amount 0) the button is PLAIN clear glass: the gray fill is hidden while
    // pressed and the opaque accent fades in over the glass by `wash` (opaque at 1, so locked = resting green).
    // The label colour follows the fill amount; an inactive window uses the unemphasized gray and primary text.
    // The outer 70x24 frame (hit area) never changes size. Single source of truth: `pressed`.
    @ViewBuilder private var pillView: some View {
        let amount = fillAmount
        let shape = RoundedRectangle(cornerRadius: pillRadius, style: .continuous)
        let wash = min(1, amount / 0.6)
        // The label follows the colour that is actually drawn (`wash`), so it is already white once the fill is green.
        let labelColor: Color = inactive ? .primary : Color.primary.mix(with: .white, by: labelWhite(wash))
        ZStack {
            if #available(macOS 26, *), pressed {
                Color.clear
                    .glassEffect(.clear.interactive(), in: shape)
                    .transition(.asymmetric(
                        insertion: .opacity.animation(.easeInOut(duration: 0.1)),
                        removal: .opacity.animation(.easeInOut(duration: 0.12).delay(0.07))))
            }
            // On top of the lens: the opaque fill, inset so the glass shows as a thin rim around it.
            fill(RoundedRectangle(cornerRadius: pressed ? max(1, pillRadius - Self.rimInset) : pillRadius,
                                  style: .continuous),
                 amount: pressed ? wash : amount,
                 grayShown: !pressed)
                .padding(pressed ? Self.rimInset : 0)
        }
        .frame(width: pillWidth, height: pillHeight)
        // Grow as ONE unit (fill + lens): the glass layer does not follow an animated frame, it jumps to the final
        // size and left a smaller flat button inside it for a few frames. A scale transform moves both together.
        .scaleEffect(x: pressed ? (pillWidth + lensGrowWidth) / pillWidth : 1,
                     y: pressed ? (pillHeight + lensGrowHeight) / pillHeight : 1)
        .background(dropShadow(shape))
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

    // Drop shadow (Round 44; replaces the Round 43 blob + contact layers). One black rounded-rect shadow that follows
    // the button shape and its grow, biased downward (owner's Figma example: reaches ~12% of the height above, ~25%
    // below, soft all round), scaled down for the 80x30 pt pressed button. It strengthens while pressed in the same
    // spring as the button and falls back to a faint contact shadow at rest. The shadow is cast by a black copy of
    // the shape that is then masked OUT (destinationOut), so only the part outside the shape is drawn: nothing under
    // the glass lens, no dark rim at the anti-aliased edge, no tint on the button colour. Not clipped: the layer is
    // 60 pt bigger than the shape in both directions and no parent clips the track.
    private func dropShadow(_ shape: RoundedRectangle) -> some View {
        let w = pillWidth + (pressed ? lensGrowWidth : 0)
        let h = pillHeight + (pressed ? lensGrowHeight : 0)
        let dark = scheme == .dark
        return shape.fill(Color.black)
            .frame(width: w, height: h)
            .shadow(color: Color.black.opacity(pressed ? (dark ? Self.shadowDark : Self.shadowLight)
                                                       : (dark ? Self.restDark : Self.restLight)),
                    radius: pressed ? Self.shadowRadius : Self.restRadius,
                    x: 0, y: pressed ? Self.shadowY : Self.restY)
            .frame(width: pillWidth + 60, height: pillHeight + 60)
            .mask {
                ZStack {
                    Rectangle()
                    shape.frame(width: w, height: h).blendMode(.destinationOut)
                }
                .compositingGroup()
            }
            .allowsHitTesting(false)
    }
    private static let rimInset: CGFloat = 0.9   // pre-scale; about 1 pt on screen
    private static let shadowLight = 0.30, shadowDark = 0.50, shadowRadius: CGFloat = 3, shadowY: CGFloat = 3
    private static let restLight = 0.10, restDark = 0.14, restRadius: CGFloat = 4, restY: CGFloat = 1

    // Label goes from primary to white between 65% and 100% of the gray -> accent change (`wash`), so it stays
    // readable (dark) on the pale see-through mid-drag fill and is white on the full accent.
    private func labelWhite(_ a: CGFloat) -> CGFloat {
        let t = min(1, max(0, (a - 0.65) / 0.35))   // Round 45: later (was 0.35...0.85), the mid-drag fill is now see-through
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
