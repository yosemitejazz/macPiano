import CoreGraphics

// Pure helpers for touch support (macOS 27 direct touch, e.g. Sidecar or a touchscreen). No AppKit here so
// they can be unit tested.

// MARK: Physical key sizes (Touch Mode)

enum TouchMetrics {
    static let whiteKeyMM: CGFloat = 23.5
    static let blackKeyMM: CGFloat = 13                      // allowed range 10...14 mm
    static let blackKeyRangeMM: ClosedRange<CGFloat> = 10...14
    // Fallback when the display's physical size is unknown or absurd: a point is nominally 1/72 inch,
    // i.e. 72 / 25.4 = 2.835 pt per mm. That gives a 66.6 pt white key (1.85 x the 36 pt touch target)
    // and a 36.9 pt black key (never below the 36 pt target).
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

    static func keySizes(pointsPerMM ppm: CGFloat?) -> KeySizes {
        let p = ppm ?? fallbackPointsPerMM
        let black = min(blackKeyRangeMM.upperBound, max(blackKeyRangeMM.lowerBound, blackKeyMM))
        return KeySizes(white: whiteKeyMM * p, black: black * p, usedFallback: ppm == nil)
    }

    // How many white keys of this width fit in the available width (at least 1).
    static func whiteKeyCount(fitting width: CGFloat, whiteWidth: CGFloat) -> Int {
        guard whiteWidth > 0, width > 0 else { return 1 }
        return max(1, Int((width / whiteWidth).rounded(.down)))
    }

    // Black keys (note numbers) that are drawn when only `whites` are visible: a black key needs a visible
    // white neighbour on both sides (the half key at the right end is not drawn).
    static func visibleBlacks(whites: [Int], allBlacks: [Int]) -> [Int] {
        let set = Set(whites)
        return allBlacks.filter { set.contains($0 - 1) && set.contains($0 + 1) }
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
