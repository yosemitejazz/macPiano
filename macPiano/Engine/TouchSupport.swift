import CoreGraphics

// Pure helpers for touch support (macOS 27 direct touch, e.g. Sidecar or a touchscreen). No AppKit here so
// they can be unit tested.

// MARK: Physical key sizes (Touch Mode)

enum TouchKeySize: Int, CaseIterable {
    case small = 0, medium = 1, large = 2
    static let `default`: TouchKeySize = .medium
    var whiteMM: CGFloat {
        switch self {
        case .small: return 12
        case .medium: return 15
        case .large: return 18
        }
    }
    var title: String {
        switch self {
        case .small: return "Small"
        case .medium: return "Medium"
        case .large: return "Large"
        }
    }
}

enum TouchMetrics {
    // A black key is this fraction of a white key (the mouse keyboard uses 0.62; 0.58 is the real-piano ratio
    // and keeps the black keys comfortably narrower than the whites in Touch Mode).
    static let blackToWhite: CGFloat = 0.58
    // Fallback when the display's physical size is unknown or absurd: a point is nominally 1/72 inch,
    // i.e. 72 / 25.4 = 2.835 pt per mm.
    static let fallbackPointsPerMM: CGFloat = 72 / 25.4
    // Real displays are between about 2.8 pt/mm (huge, low-res) and 8 pt/mm (small, scaled up).
    static let plausiblePointsPerMM: ClosedRange<CGFloat> = 2.0...10.0

    // Points per millimetre of a screen from its physical size (mm, e.g. CGDisplayScreenSize) and its size
    // in points. nil if the size is unknown (0) or the result is not plausible.
    static func pointsPerMM(screenMM: CGSize, screenPoints: CGSize) -> CGFloat? {
        guard screenMM.width > 0, screenMM.height > 0, screenPoints.width > 0, screenPoints.height > 0 else { return nil }
        let w = screenPoints.width / screenMM.width
        let h = screenPoints.height / screenMM.height
        // Width and height must agree (a wrong physical size usually has the wrong aspect ratio).
        guard abs(w - h) / max(w, h) < 0.1 else { return nil }
        let p = (w + h) / 2
        return plausiblePointsPerMM.contains(p) ? p : nil
    }

    struct KeySizes: Equatable {
        var white: CGFloat
        var black: CGFloat
        var usedFallback: Bool
    }

    static func keySizes(pointsPerMM ppm: CGFloat?, size: TouchKeySize = .default) -> KeySizes {
        let p = ppm ?? fallbackPointsPerMM
        let white = size.whiteMM * p
        return KeySizes(white: white, black: white * blackToWhite, usedFallback: ppm == nil)
    }

    // How many white keys of this width fit in the available width (at least 1).
    static func whiteKeyCount(fitting width: CGFloat, whiteWidth: CGFloat) -> Int {
        guard whiteWidth > 0, width > 0 else { return 1 }
        return max(1, Int((width / whiteWidth).rounded(.down)))
    }

    struct Fit: Equatable {
        var count: Int        // whole white keys shown
        var whiteW: CGFloat   // stretched so `count` keys fill the width exactly
        var blackW: CGFloat
    }

    // Whole keys only: floor(width / wanted key width) of them (never more than `total`), then stretched a little
    // (never shrunk) so they fill the width exactly, with no empty margin.
    static func fit(width: CGFloat, wanted: KeySizes, total: Int) -> Fit {
        let n = max(1, min(max(1, total), whiteKeyCount(fitting: width, whiteWidth: wanted.white)))
        let w = width > 0 ? width / CGFloat(n) : wanted.white
        return Fit(count: n, whiteW: w, blackW: w * blackToWhite)
    }

    // Black keys (note numbers) drawn when only `whites` are shown: a black key needs a shown white neighbour on
    // both sides.
    static func visibleBlacks(whites: [Int], allBlacks: [Int]) -> [Int] {
        let set = Set(whites)
        return allBlacks.filter { set.contains($0 - 1) && set.contains($0 + 1) }
    }
}

// MARK: The scrollable key strip (Touch Mode)

// Touch Mode shows a window onto one long strip of keys covering the standard 88-key range (A0 = 21 ... C8 = 108).
// Chromatic: the white keys (black keys are drawn between them). With a scale on: one key per scale degree,
// starting at the first C (24), the same layout the mouse keyboard uses.
enum KeyStrip {
    static let lowest = 21     // A0
    static let highest = 108   // C8
    static let scaleStart = 24 // C1

    static func notes(scale: Scale?) -> [Int] {
        if let scale = scale { return scale.keyboardNotes(displayStart: scaleStart, span: highest - scaleStart) }
        return (lowest...highest).filter { ![1, 3, 6, 8, 10].contains($0 % 12) }
    }

    static var blackNotes: [Int] { (lowest...highest).filter { [1, 3, 6, 8, 10].contains($0 % 12) } }

    // Index of the first key at or above `note` (the last key if there is none).
    static func index(ofFirstAtOrAbove note: Int, in strip: [Int]) -> Int {
        strip.firstIndex { $0 >= note } ?? max(0, strip.count - 1)
    }
}

// Touch Mode: scrolling sets the computer-keyboard octave (Round 58, Liz's rule). Call the first visible key index 0.
// The key A plays (the base C, or with a scale the scale root) must sit at an index in [-2, n-3], n = keys per octave
// (7 white keys; n scale degrees with a scale on). That window is exactly one octave wide, so exactly one root qualifies:
//   C, D or E first -> the C is at 0, -1 or -2: unchanged.   F first -> the C would be at -3: the range moves UP, A on the
//   fifth key (index 4).   Scrolling back: E first puts the C at index 5 (out of range), so the range goes DOWN and A is back
//   at -2. It is a pure function of the scroll position, so the same position always gives the same octave, whichever way
//   you came (no flicker at the boundary). The strip holds the keys as they are (Transpose only changes what they sound
//   like), so Scale and Transpose use the same rule: roots are the keys with note % 12 == 0, and the window is the first
//   root at index >= first - 2 (floor-based equivalent for a scale of n notes).
enum ScrollOctave {
    static let leeway = 2   // keys of the base root that may sit off the left edge (index -2 is still allowed)

    // The base note (a C: 24, 36 ... 108) for a scroll position, nil if the strip has no C.
    static func baseNote(firstIndex: Int, strip: [Int]) -> Int? {
        let lowest = max(0, firstIndex - leeway)
        if let i = strip.indices.first(where: { $0 >= lowest && strip[$0] % 12 == 0 }) { return strip[i] }
        return strip.last { $0 % 12 == 0 }   // scrolled past the last C: stay on it
    }

    // octaveShift for a scroll position (base 60 = shift 0), clamped to the octave limit.
    static func octaveShift(firstIndex: Int, strip: [Int], limit: Int) -> Int? {
        guard let note = baseNote(firstIndex: firstIndex, strip: strip) else { return nil }
        return max(-limit, min(limit, (note - 60) / 12))
    }
}

// Which part of the strip is visible. `offset` is the position of the left edge in white keys (fractional while
// a scroll is in progress, a whole number at rest).
struct KeyScroll: Equatable {
    var total = 0
    var visible = 0
    var offset: CGFloat = 0

    var maxOffset: CGFloat { CGFloat(max(0, total - visible)) }

    private func clamped(_ x: CGFloat) -> CGFloat { min(maxOffset, max(0, x)) }

    mutating func configure(total: Int, visible: Int) {
        self.total = total
        self.visible = visible
        offset = clamped(offset)
    }
    mutating func pan(byKeys d: CGFloat) { offset = clamped(offset + d) }
    mutating func snap() { offset = clamped(offset.rounded()) }
    // Put key number `index` at the left edge (as far as the ends of the strip allow).
    mutating func reveal(index: Int) { offset = clamped(CGFloat(index).rounded()) }

    var firstIndex: Int { Int(clamped(offset).rounded()) }
    // Indices of the first and last whole keys visible at rest (nil if the strip is empty).
    var visibleIndices: ClosedRange<Int>? {
        guard total > 0, visible > 0 else { return nil }
        let first = firstIndex
        return first...min(total - 1, first + visible - 1)
    }
}

// Two fingers moving sideways together scroll the keyboard; anything else plays notes.
enum TwoFingerScroll {
    static let threshold: CGFloat = 12
    // `moves` = how far each finger has travelled since it touched down. True when there are exactly two,
    // both have moved at least `threshold` points sideways in the same direction, and each moved clearly
    // more sideways than up/down.
    static func shouldBegin(moves: [CGSize]) -> Bool {
        guard moves.count == 2 else { return false }
        let sideways = moves.allSatisfy { abs($0.width) >= threshold && abs($0.width) > 1.5 * abs($0.height) }
        guard sideways else { return false }
        return (moves[0].width > 0) == (moves[1].width > 0)
    }
}

// Decides when a touch (or two) stops playing notes and scrolls the keyboard instead (Touch Mode).
// Scroll switch off: never. On: exactly one finger down that moved far enough sideways, or exactly two that both did
// (TwoFingerScroll). A finger that only taps or rests never moves, so it keeps playing its note.
enum TouchScrollRule {
    static let oneFingerThreshold: CGFloat = 12
    // `moves` = how far each finger has travelled since it touched down.
    static func shouldBegin(moves: [CGSize], scrollOn: Bool) -> Bool {
        guard scrollOn else { return false }
        switch moves.count {
        case 1:
            let m = moves[0]
            return abs(m.width) >= oneFingerThreshold && abs(m.width) > 1.5 * abs(m.height)
        case 2:
            return TwoFingerScroll.shouldBegin(moves: moves)
        default:
            return false
        }
    }
}

// MARK: Several fingers, one note each

// Bookkeeping for direct touches: every touch (by id) holds at most one note and slides from key to key.
// Two fingers on the same key keep it sounding until both are gone. The mouse is handled elsewhere and stays
// single-note.
struct TouchNotes: Equatable {
    private var held: [Int: Int] = [:]   // touch id -> note

    struct Change: Equatable {
        var off: Int? = nil   // note to stop
        var on: Int? = nil    // note to start
    }

    var count: Int { held.count }
    func note(for id: Int) -> Int? { held[id] }
    func isHeld(_ note: Int) -> Bool { held.values.contains(note) }

    // Touch `id` is now over `note` (nil = over no key).
    mutating func move(_ id: Int, to note: Int?) -> Change {
        let old = held[id]
        if old == note { return Change() }
        var change = Change()
        if let n = note {
            if !held.values.contains(n) { change.on = n }
            held[id] = n
        } else {
            held.removeValue(forKey: id)
        }
        if let o = old, !held.values.contains(o) { change.off = o }
        return change
    }

    mutating func end(_ id: Int) -> Change { move(id, to: nil) }

    // Every note that was held (for Reset Input).
    mutating func clear() -> [Int] {
        let notes = Array(Set(held.values))
        held.removeAll()
        return notes
    }
}
