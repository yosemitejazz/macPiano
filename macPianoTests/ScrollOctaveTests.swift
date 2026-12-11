import XCTest
@testable import macPiano

// Round 58: in Touch Mode the scroll position sets the computer-keyboard octave; Z / X do nothing there.
final class ScrollOctaveTests: XCTestCase {
    private let white = KeyStrip.notes(scale: nil)

    private func idx(_ note: Int, _ strip: [Int]) -> Int { strip.firstIndex(of: note)! }

    // MARK: the pure rule (white keys)

    func testFirstKeyCDOrEKeepsTheOctave() {
        let c = idx(60, white)                                   // C3 (note 60)
        XCTAssertEqual(ScrollOctave.baseNote(firstIndex: c, strip: white), 60)       // C first: C at index 0
        XCTAssertEqual(ScrollOctave.baseNote(firstIndex: c + 1, strip: white), 60)   // D first: C at -1
        XCTAssertEqual(ScrollOctave.baseNote(firstIndex: c + 2, strip: white), 60)   // E first: C at -2 (the sixth key of the next octave is not used)
    }

    func testFirstKeyFMovesTheRangeUp() {
        let c = idx(60, white)
        XCTAssertEqual(ScrollOctave.baseNote(firstIndex: c + 3, strip: white), 72)   // F first: C would be at -3, A moves to the fifth key
        XCTAssertEqual(ScrollOctave.baseNote(firstIndex: c + 4, strip: white), 72)   // G first
        XCTAssertEqual(ScrollOctave.baseNote(firstIndex: c + 6, strip: white), 72)   // B first
        XCTAssertEqual(ScrollOctave.baseNote(firstIndex: c + 7, strip: white), 72)   // next C first
        XCTAssertEqual(ScrollOctave.baseNote(firstIndex: c + 9, strip: white), 72)   // next E first
        XCTAssertEqual(ScrollOctave.baseNote(firstIndex: c + 10, strip: white), 84)  // next F first: up again
    }

    // One position, one answer: scrolling left or right across a boundary changes the octave at the same place.
    func testScrollingBackCrossesTheSameThresholds() {
        let c = idx(72, white)          // upper C
        XCTAssertEqual(ScrollOctave.baseNote(firstIndex: c + 3, strip: white), 84)    // F first (upper octave): up
        XCTAssertEqual(ScrollOctave.baseNote(firstIndex: c + 2, strip: white), 72)    // E first: back down (C at -2)
        XCTAssertEqual(ScrollOctave.baseNote(firstIndex: c - 1, strip: white), 72)    // B first (C is the second key)
        XCTAssertEqual(ScrollOctave.baseNote(firstIndex: c - 4, strip: white), 72)    // G first (C is the fifth key, index 4)
        XCTAssertEqual(ScrollOctave.baseNote(firstIndex: c - 5, strip: white), 60)    // F first (lower octave): the upper C would be at 5, out of range: down to the lower C (at -2)
        XCTAssertEqual(ScrollOctave.baseNote(firstIndex: c - 7, strip: white), 60)    // lower C first
        var right: [Int: Int] = [:], left: [Int: Int] = [:]
        for first in (c - 15)...(c + 10) { right[first] = ScrollOctave.baseNote(firstIndex: first, strip: white) }
        for first in ((c - 15)...(c + 10)).reversed() { left[first] = ScrollOctave.baseNote(firstIndex: first, strip: white) }
        XCTAssertEqual(right, left)
        // exactly one octave's worth of positions per octave: the C's index relative to the first key is always in [-2, 4]
        for first in (c - 15)...(c + 10) {
            let base = ScrollOctave.baseNote(firstIndex: first, strip: white)!
            let rel = idx(base, white) - first
            XCTAssertTrue((-2...4).contains(rel), "first \(first - c): C at \(rel)")
        }
    }

    func testEdgesOfTheStrip() {
        XCTAssertEqual(ScrollOctave.baseNote(firstIndex: 0, strip: white), 24)                  // A0 first: first C is C1
        XCTAssertEqual(ScrollOctave.baseNote(firstIndex: white.count - 1, strip: white), 108)   // scrolled past the last C: stay on C8
        XCTAssertNil(ScrollOctave.baseNote(firstIndex: 0, strip: []))
    }

    func testOctaveShiftIsClamped() {
        XCTAssertEqual(ScrollOctave.octaveShift(firstIndex: idx(60, white), strip: white, limit: 4), 0)
        XCTAssertEqual(ScrollOctave.octaveShift(firstIndex: idx(84, white), strip: white, limit: 4), 2)
        XCTAssertEqual(ScrollOctave.octaveShift(firstIndex: idx(108, white), strip: white, limit: 4), 4)
        XCTAssertEqual(ScrollOctave.octaveShift(firstIndex: idx(108, white), strip: white, limit: 2), 2)
        XCTAssertEqual(ScrollOctave.octaveShift(firstIndex: 0, strip: white, limit: 1), -1)     // C1 would be -3
    }

    // MARK: with a scale on (keys are scale degrees, roots every n keys)

    func testScaleRootsFollowTheSameRule() {
        for id in ["natural-minor-aeolian", "major-pentatonic", "bebop-dominant"] {
            guard let sc = Scale.find(id) else { XCTFail(id); continue }
            let strip = KeyStrip.notes(scale: sc)
            let roots = strip.indices.filter { strip[$0] % 12 == 0 }
            XCTAssertGreaterThan(roots.count, 3, id)
            let r = roots[3]
            XCTAssertEqual(ScrollOctave.baseNote(firstIndex: r, strip: strip), strip[r], id)              // root first
            XCTAssertEqual(ScrollOctave.baseNote(firstIndex: r + 1, strip: strip), strip[r], id)          // one key past the root
            XCTAssertEqual(ScrollOctave.baseNote(firstIndex: r + 2, strip: strip), strip[r], id)          // two keys past: root at -2, still it
            XCTAssertEqual(ScrollOctave.baseNote(firstIndex: r + 3, strip: strip), strip[roots[4]], id)   // three past: next root
            XCTAssertEqual(ScrollOctave.baseNote(firstIndex: r - 1, strip: strip), strip[r], id)
            for first in (roots[2] - 3)...(roots[5] + 3) {                                                // the root's index is always in [-2, n-3]
                let base = ScrollOctave.baseNote(firstIndex: first, strip: strip)!
                let n = roots[4] - roots[3]
                let rel = strip.firstIndex(of: base)! - first
                XCTAssertTrue((-2...(n - 3)).contains(rel), "\(id) first \(first): root at \(rel)")
            }
        }
    }

    // MARK: Z / X

    func testOctaveKeysOnlyInMouseMode() {
        XCTAssertTrue(KeyInputPolicy.octaveShiftActive(touchMode: false))
        XCTAssertFalse(KeyInputPolicy.octaveShiftActive(touchMode: true))
    }

    // MARK: the engine

    @MainActor func testScrollingSetsTheOctaveInTouchModeAndZXAreInactive() {
        let piano = PianoEngine()
        let saved = (piano.settings.touchMode, piano.settings.scaleID, piano.settings.transpose, piano.settings.octaveRange)
        defer { (piano.settings.touchMode, piano.settings.scaleID, piano.settings.transpose, piano.settings.octaveRange) = saved }
        let savedOctave = piano.octaveShift
        defer { piano.octaveShift = savedOctave }
        piano.settings.octaveRange = 4
        piano.settings.scaleID = ""
        piano.settings.transpose = 0
        piano.octaveShift = 0

        // Mouse Mode: Z / X work, scrolling state does not matter.
        piano.settings.touchMode = false
        piano.shiftOctave(1)
        XCTAssertEqual(piano.octaveShift, 1)
        piano.shiftOctave(-1)
        XCTAssertEqual(piano.octaveShift, 0)

        piano.settings.touchMode = true
        guard piano.touchModeOn else { return }                    // macOS 27 only
        let strip = piano.touchStrip
        piano.configureTouchScroll(total: strip.count, visible: 13)
        let c3 = idx(60, strip)
        piano.touchScroll.state.reveal(index: c3)
        XCTAssertEqual(piano.octaveShift, 0)
        piano.touchScroll.state.reveal(index: c3 + 1)              // D first
        XCTAssertEqual(piano.octaveShift, 0)
        piano.touchScroll.state.reveal(index: c3 + 2)              // E first: C at -2, unchanged
        XCTAssertEqual(piano.octaveShift, 0)
        piano.touchScroll.state.reveal(index: c3 + 3)              // F first: octave up, letters A... on C4
        XCTAssertEqual(piano.octaveShift, 1)
        XCTAssertEqual(piano.baseNote, 72)
        piano.touchScroll.state.pan(byKeys: 5)                     // live pan: first key = c3 + 8
        XCTAssertEqual(piano.octaveShift, 1)
        piano.touchScroll.state.pan(byKeys: 2)                     // c3 + 10: next F first -> up again
        XCTAssertEqual(piano.octaveShift, 2)
        piano.touchScroll.state.pan(byKeys: -1)                    // c3 + 9: next E first -> back down
        XCTAssertEqual(piano.octaveShift, 1)
        piano.touchScroll.state.reveal(index: c3 + 1)              // back left: octave comes back down
        XCTAssertEqual(piano.octaveShift, 0)

        // Z / X do nothing in Touch Mode
        piano.shiftOctave(1)
        piano.shiftOctave(-1)
        XCTAssertEqual(piano.octaveShift, 0)

        // The octave label still shows the visible range.
        XCTAssertTrue(piano.octaveLabel.contains(" to "))

        // Transpose does not change which key A plays on screen.
        piano.settings.transpose = 3
        piano.touchScroll.state.reveal(index: c3 + 3)
        XCTAssertEqual(piano.octaveShift, 1)
        piano.touchScroll.state.reveal(index: c3 + 2)
        XCTAssertEqual(piano.octaveShift, 0)

        // Clamp to the octave limit.
        piano.settings.transpose = 0
        piano.settings.octaveRange = 1
        piano.touchScroll.state.reveal(index: idx(96, strip))
        XCTAssertEqual(piano.octaveShift, 1)

        // Scale on: roots are the reference.
        piano.settings.octaveRange = 4
        piano.settings.scaleID = "natural-minor-aeolian"
        piano.configureTouchScroll(total: piano.touchStrip.count, visible: 13)
        let sstrip = piano.touchStrip
        let roots = sstrip.indices.filter { sstrip[$0] % 12 == 0 }       // C1 ... C8
        piano.touchScroll.state.reveal(index: roots[3])                  // root 60 first
        XCTAssertEqual(piano.octaveShift, 0)
        piano.touchScroll.state.reveal(index: roots[3] + 1)
        XCTAssertEqual(piano.octaveShift, 0)
        piano.touchScroll.state.reveal(index: roots[3] + 2)              // two keys past: root at -2, same
        XCTAssertEqual(piano.octaveShift, 0)
        piano.touchScroll.state.reveal(index: roots[3] + 3)              // three keys past: next root (72)
        XCTAssertEqual(piano.octaveShift, 1)
    }
}
