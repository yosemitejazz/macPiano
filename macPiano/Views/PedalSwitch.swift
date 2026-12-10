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
    @State private var pressed = false   // glass style only: pointer is down on the button
    @ObservedObject private var flags = ExperimentalFlags.shared
    @Environment(\.controlActiveState) private var activeState
    @Environment(\.colorScheme) private var scheme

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

    // Experimental flag 'Liquid Glass Sustain & Scroll switch' (macOS 26+ only). OFF = the flat look below, untouched.
    private var useGlass: Bool {
        if #available(macOS 26, *) { return flags.isOn(.liquidGlassSwitches) }
        return false
    }

    var body: some View {
        if #available(macOS 26, *), useGlass { glassBody } else { flatBody }
    }

    @ViewBuilder private var flatBody: some View {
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

// MARK: - Liquid Glass style (experimental flag, macOS 26+)
// Restored from Round 45 (commit a562457): while the pointer is down the button grows (+10 x +6 pt) and is clear
// Liquid Glass (rim, highlight, bounce) with a slider-matched drop shadow; the accent fades in over the glass by drag
// position; locked / pressed green equals the resting green. Round 50 / 51 rules apply here too: no implicit animation
// on the switch's layout (colour fades use the body form, the move reacts to `locked` only), and a pointer press never
// tints a Sustain switch (the amount starts from where the button is; `held` excludes the mouse).
extension LockSwitch {
    private var pillHeight: CGFloat { trackHeight - 2 * inset }
    private var lensGrowWidth: CGFloat { 10 }
    private var lensGrowHeight: CGFloat { 6 }
    private var glassSpring: Animation { .spring(response: 0.3, dampingFraction: 0.72) }   // small overshoot, like the native knob
    private static var rimInset: CGFloat { 0.9 }   // pre-scale; about 1 pt on screen
    private static var shadowLight: Double { 0.30 }
    private static var shadowDark: Double { 0.50 }
    private static var shadowRadius: CGFloat { 3 }
    private static var shadowY: CGFloat { 3 }
    private static var restLight: Double { 0.10 }
    private static var restDark: Double { 0.14 }
    private static var restRadius: CGFloat { 4 }
    private static var restY: CGFloat { 1 }

    private var glassGesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("lockTrack"))
            .onChanged { v in
                if !pressed { withAnimation(glassSpring) { pressed = true } }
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
                withAnimation(glassSpring) {
                    if dragged, let x = dragX { onSetLocked(x > travel / 2) }
                    dragX = nil
                    pressed = false
                }
                dragged = false
            }
    }

    // How far toward the accent look the fill is: follows the drag while dragging; while pressed it starts from where
    // the button IS; otherwise 1 when locked or held (Space / MIDI), 0 when not.
    private var fillAmount: CGFloat {
        if let x = dragX { return travel > 0 ? min(1, max(0, x / travel)) : 0 }
        if pressed { return locked ? 1 : 0 }
        return accent ? 1 : 0
    }

    private func glassFill(_ shape: RoundedRectangle, amount: CGFloat, grayShown: Bool) -> some View {
        ZStack {
            shape.fill(pill)
                .opacity(grayShown ? 1 : 0)
                .animation(grayShown ? .easeInOut(duration: 0.1) : .easeInOut(duration: 0.1).delay(0.07), value: grayShown)
            shape
                .animation(colorFade) { $0.foregroundStyle(accentFill) }
                .opacity(amount)
                .animation(colorFade, value: accent)
        }
    }

    // Label goes from primary to white between 65% and 100% of the gray -> accent change.
    private func labelWhite(_ a: CGFloat) -> CGFloat {
        let t = min(1, max(0, (a - 0.65) / 0.35))
        return t * t * (3 - 2 * t)
    }

    @available(macOS 26, *)
    private var glassPill: some View {
        let amount = fillAmount
        let shape = RoundedRectangle(cornerRadius: pillRadius, style: .continuous)
        let wash = min(1, amount / 0.6)
        let labelColor: Color = inactive ? .primary : Color.primary.mix(with: .white, by: labelWhite(wash))
        return ZStack {
            if pressed {
                Color.clear
                    .glassEffect(.clear.interactive(), in: shape)
                    .transition(.asymmetric(
                        insertion: .opacity.animation(.easeInOut(duration: 0.1)),
                        removal: .opacity.animation(.easeInOut(duration: 0.12).delay(0.07))))
            }
            glassFill(RoundedRectangle(cornerRadius: pressed ? max(1, pillRadius - Self.rimInset) : pillRadius, style: .continuous),
                      amount: pressed ? wash : amount, grayShown: !pressed)
                .padding(pressed ? Self.rimInset : 0)
        }
        .frame(width: pillWidth, height: pillHeight)
        // Grow as ONE unit (fill + lens): the glass layer does not follow an animated frame.
        .scaleEffect(x: pressed ? (pillWidth + lensGrowWidth) / pillWidth : 1,
                     y: pressed ? (pillHeight + lensGrowHeight) / pillHeight : 1)
        .background(glassShadow(shape))
        .overlay(
            Text(title)
                .font(.system(size: 13.5))
                .foregroundColor(labelColor)
                .allowsHitTesting(false))
        .contentShape(Rectangle())
    }

    // One black rounded-rect shadow following the button, masked OUT of the shape so nothing shows through the glass.
    private func glassShadow(_ shape: RoundedRectangle) -> some View {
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

    @available(macOS 26, *)
    fileprivate var glassBody: some View {
        let offset = dragX ?? (locked ? travel : 0)
        return ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: trackRadius, style: .continuous).fill(track)
            Image(systemName: "lock.fill")
                .frame(width: trackWidth - 2 * inset - pillWidth, height: trackHeight)
                .offset(x: inset + pillWidth)
                .transaction { $0.animation = nil }
            Image(systemName: "lock.open.fill")
                .frame(width: trackWidth - 2 * inset - pillWidth, height: trackHeight)
                .offset(x: inset)
                .transaction { $0.animation = nil }
            glassPill
                .offset(x: inset + offset)
                .animation(glassSpring, value: locked)
                .gesture(glassGesture)
                .accessibilityLabel(buttonLabel)
                .accessibilityAddTraits(.isButton)
        }
        .font(.system(size: 11))
        .foregroundColor(.secondary)
        .frame(width: trackWidth, height: trackHeight)
        .coordinateSpace(name: "lockTrack")
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(glassSpring) { onSetLocked(!locked) } }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(lockLabel)
        .accessibilityValue(locked ? onWord : offWord)
        .accessibilityAction(named: "Toggle lock") { withAnimation(glassSpring) { onSetLocked(!locked) } }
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
