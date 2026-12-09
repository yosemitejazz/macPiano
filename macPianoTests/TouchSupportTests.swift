import XCTest
@testable import macPiano

final class TouchSupportTests: XCTestCase {
    // MARK: mm -> pt

    func testPointsPerMM() throws {
        // 14-inch MacBook Pro looks like 302 x 189 mm and 1680 x 1050 pt
        let p = try XCTUnwrap(TouchMetrics.pointsPerMM(screenMM: CGSize(width: 302, height: 189), screenPoints: CGSize(width: 1680, height: 1050)))
        XCTAssertEqual(p, 5.56, accuracy: 0.01)
    }

    func testUnknownOrAbsurdSizeIsNil() {
        XCTAssertNil(TouchMetrics.pointsPerMM(screenMM: .zero, screenPoints: CGSize(width: 1680, height: 1050)))
        XCTAssertNil(TouchMetrics.pointsPerMM(screenMM: CGSize(width: 10, height: 6), screenPoints: CGSize(width: 1680, height: 1050)))      // 168 pt/mm
        XCTAssertNil(TouchMetrics.pointsPerMM(screenMM: CGSize(width: 5000, height: 3000), screenPoints: CGSize(width: 1680, height: 1050))) // 0.3 pt/mm
        XCTAssertNil(TouchMetrics.pointsPerMM(screenMM: CGSize(width: 302, height: 400), screenPoints: CGSize(width: 1680, height: 1050)))   // wrong aspect
    }

    func testKeySizes() {
        let medium = TouchMetrics.keySizes(pointsPerMM: 5.0)                // default = Medium, 15 mm
        XCTAssertEqual(medium.white, 75, accuracy: 0.001)
        XCTAssertEqual(medium.black, 75 * 0.58, accuracy: 0.001)
        XCTAssertFalse(medium.usedFallback)
        XCTAssertEqual(TouchMetrics.keySizes(pointsPerMM: 5.0, size: .small).white, 60, accuracy: 0.001)   // 12 mm
        XCTAssertEqual(TouchMetrics.keySizes(pointsPerMM: 5.0, size: .large).white, 90, accuracy: 0.001)   // 18 mm
        XCTAssertEqual(TouchKeySize.default, .medium)
    }

    func testThisMacBookAirMediumKeys() throws {
        // 1680 x 1050 pt, 286.4 x 179.0 mm -> 5.866 pt/mm; Medium white key 88 pt, black 51 pt
        let ppm = try XCTUnwrap(TouchMetrics.pointsPerMM(screenMM: CGSize(width: 286.4, height: 179.0), screenPoints: CGSize(width: 1680, height: 1050)))
        let s = TouchMetrics.keySizes(pointsPerMM: ppm)
        XCTAssertEqual(s.white, 88, accuracy: 0.5)
        XCTAssertEqual(s.black, 51, accuracy: 0.5)
        // 1164 pt keyboard: 13 whole keys, stretched to 89.5 pt
        let fit = TouchMetrics.fit(width: 1164, wanted: s, total: 52)
        XCTAssertEqual(fit.count, 13)
        XCTAssertEqual(fit.whiteW * CGFloat(fit.count), 1164, accuracy: 0.001)   // fills the width exactly
        XCTAssertGreaterThanOrEqual(fit.whiteW, s.white)                          // stretched, never shrunk
    }

    func testFallbackSizes() {
        let s = TouchMetrics.keySizes(pointsPerMM: nil)
        XCTAssertTrue(s.usedFallback)
        XCTAssertEqual(s.white, 15 * 72 / 25.4, accuracy: 0.1)
        XCTAssertEqual(s.black, s.white * 0.58, accuracy: 0.001)
    }

    func testFitNeverMoreThanTheStripAndAtLeastOne() {
        let s = TouchMetrics.KeySizes(white: 90, black: 52, usedFallback: false)
        XCTAssertEqual(TouchMetrics.fit(width: 10_000, wanted: s, total: 8).count, 8)
        XCTAssertEqual(TouchMetrics.fit(width: 40, wanted: s, total: 8).count, 1)
        XCTAssertEqual(TouchMetrics.fit(width: 40, wanted: s, total: 8).whiteW, 40, accuracy: 0.001)
    }

    // MARK: how many keys fit

    func testWhiteKeyCount() {
        XCTAssertEqual(TouchMetrics.whiteKeyCount(fitting: 1164, whiteWidth: 130.7), 8)
        XCTAssertEqual(TouchMetrics.whiteKeyCount(fitting: 130.7, whiteWidth: 130.7), 1)
        XCTAssertEqual(TouchMetrics.whiteKeyCount(fitting: 50, whiteWidth: 130.7), 1)     // at least one
        XCTAssertEqual(TouchMetrics.whiteKeyCount(fitting: 0, whiteWidth: 100), 1)
    }

    // MARK: the key strip and scrolling

    func testChromaticStripIsThe88Keys() {
        let strip = KeyStrip.notes(scale: nil)
        XCTAssertEqual(strip.first, 21)                                   // A0
        XCTAssertEqual(strip.last, 108)                                   // C8
        XCTAssertEqual(strip.count, 52)                                   // 52 white keys
        XCTAssertEqual(strip.count + KeyStrip.blackNotes.count, 88)       // 88 keys in all
    }

    func testScaleStripStartsAtAC() throws {
        let scale = try XCTUnwrap(Scale.find("major-ionian") ?? Scale.all.first)
        let strip = KeyStrip.notes(scale: scale)
        XCTAssertEqual(strip.first, 24)
        XCTAssertTrue(strip.allSatisfy { $0 <= 108 })
        XCTAssertEqual(strip, strip.sorted())
    }

    func testScrollClampsAndSnaps() {
        var s = KeyScroll()
        s.configure(total: 52, visible: 13)
        XCTAssertEqual(s.maxOffset, 39)
        s.pan(byKeys: -5)
        XCTAssertEqual(s.offset, 0)                      // not past the left end
        s.pan(byKeys: 2.4)
        XCTAssertEqual(s.offset, 2.4, accuracy: 0.0001)
        s.snap()
        XCTAssertEqual(s.offset, 2)                      // whole key on release
        s.pan(byKeys: 1.6); s.snap()
        XCTAssertEqual(s.offset, 4)
        s.pan(byKeys: 100)
        XCTAssertEqual(s.offset, 39)                     // not past the right end (C8 stays the last key)
        s.snap()
        XCTAssertEqual(s.visibleIndices, 39...51)
    }

    func testResizeClampsOffset() {
        var s = KeyScroll()
        s.configure(total: 52, visible: 10)
        s.pan(byKeys: 42)                                // at the right end
        s.configure(total: 52, visible: 20)              // window got wider: fewer positions
        XCTAssertEqual(s.offset, 32)
        XCTAssertEqual(s.visibleIndices, 32...51)
    }

    // Letters, label and visible keys must agree: after an octave change the view reveals the base C.
    @MainActor func testOctaveLabelFollowsTheVisibleKeys() {
        let piano = PianoEngine()
        // Settings are saved to UserDefaults: put the owner's values back afterwards.
        let saved = (piano.settings.touchMode, piano.settings.middleC, piano.settings.scaleID)
        defer { (piano.settings.touchMode, piano.settings.middleC, piano.settings.scaleID) = saved }
        piano.settings.touchMode = true
        piano.settings.middleC = 3
        piano.settings.scaleID = ""
        piano.configureTouchScroll(total: 52, visible: 13)
        guard piano.touchModeOn else { return }                           // macOS 27 only
        // base C = 60 (C3) at the left edge, 13 white keys: C3 ... A4 (note 81)
        XCTAssertEqual(piano.octaveLabel, "C3 to A4")
        piano.octaveShift = 1                                             // as Z / X do
        piano.revealBase()
        XCTAssertEqual(piano.octaveLabel, "C4 to A5")
        // the letters play base ... base+17 (C4 .. F5): the label's first key is the base C
        XCTAssertEqual(piano.touchStrip[piano.touchScroll.state.firstIndex], piano.baseNote)
        piano.octaveShift = 4                                             // top octave: strip ends at C8
        piano.revealBase()
        XCTAssertEqual(piano.touchStrip[piano.touchScroll.state.visibleIndices!.upperBound], 108)
        piano.settings.touchMode = false
        piano.octaveShift = 0
        XCTAssertEqual(piano.octaveLabel, "C3 to F4")                      // Mouse Mode label unchanged
    }

    // Mouse Mode after a Touch Mode round trip must be identical to never having entered Touch Mode:
    // same octave label, base, displayed range and computer-key letters (chromatic and with a scale), and Z / X still work.
    @MainActor func testMouseModeAfterTouchModeRoundTrip() {
        let piano = PianoEngine()
        let saved = (piano.settings.touchMode, piano.settings.middleC, piano.settings.scaleID, piano.settings.keyLetters)
        defer { (piano.settings.touchMode, piano.settings.middleC, piano.settings.scaleID, piano.settings.keyLetters) = saved }
        piano.settings.touchMode = false
        piano.settings.middleC = 3
        piano.settings.keyLetters = KeyLetters.both.rawValue
        let savedOctave = piano.octaveShift
        defer { piano.octaveShift = savedOctave }
        // What the keyboard view shows in Mouse Mode: label, range, and the letter on every displayed note.
        func snapshot() -> (String, Int, Int, [Int: String], [Int: String]) {
            let start = piano.displayStart
            var chromatic: [Int: String] = [:]
            for n in start...(start + 60) { if let l = KeyMap.labels[n - piano.baseNote] { chromatic[n] = l } }
            var scaled: [Int: String] = [:]
            if let sc = piano.scale {
                for n in sc.keyboardNotes(displayStart: start) {
                    if let i = sc.letterIndex(for: n, base: piano.baseNote) { scaled[n] = KeyMap.scaleLabels[i] }
                }
            }
            return (piano.octaveLabel, piano.baseNote, start, chromatic, scaled)
        }
        for scaleID in ["", "natural-minor-aeolian"] {
            piano.settings.scaleID = scaleID
            piano.octaveShift = 0
            let before = snapshot()
            XCTAssertEqual(before.3.count, 18, "chromatic letters exist before")
            XCTAssertEqual(before.4.count, scaleID.isEmpty ? 0 : 11, "scale letters exist before")
            // round trip, with scrolling and octave changes in between
            piano.settings.touchMode = true
            piano.configureTouchScroll(total: 52, visible: 13)
            piano.touchScroll.state.pan(byKeys: 7)
            piano.shiftOctave(1); piano.shiftOctave(-1)
            piano.settings.touchMode = false
            piano.octaveShift = 0
            XCTAssertFalse(piano.touchModeOn)
            let after = snapshot()
            XCTAssertEqual(after.0, before.0)
            XCTAssertEqual(after.1, before.1)
            XCTAssertEqual(after.2, before.2)
            XCTAssertEqual(after.3, before.3)
            XCTAssertEqual(after.4, before.4)
            // Z / X after the round trip: label and letters follow the base
            piano.shiftOctave(1)
            XCTAssertEqual(piano.baseNote, 72)
            XCTAssertEqual(KeyMap.labels[piano.baseNote - piano.baseNote], "A")
            XCTAssertEqual(piano.octaveLabel, piano.noteName(72) + " to " + piano.noteName(72 + 17))
            piano.octaveShift = 0
        }
    }

    // MARK: two-finger scroll rule

    func testTwoFingersSidewaysTogetherScroll() {
        XCTAssertTrue(TwoFingerScroll.shouldBegin(moves: [CGSize(width: 20, height: 3), CGSize(width: 18, height: -4)]))
        XCTAssertTrue(TwoFingerScroll.shouldBegin(moves: [CGSize(width: -20, height: 3), CGSize(width: -15, height: 2)]))
    }

    func testOtherTwoFingerMovesStillPlay() {
        XCTAssertFalse(TwoFingerScroll.shouldBegin(moves: [CGSize(width: 20, height: 0), CGSize(width: -20, height: 0)]))   // opposite directions (pinch)
        XCTAssertFalse(TwoFingerScroll.shouldBegin(moves: [CGSize(width: 5, height: 0), CGSize(width: 6, height: 0)]))      // barely moved (a chord)
        XCTAssertFalse(TwoFingerScroll.shouldBegin(moves: [CGSize(width: 20, height: 30), CGSize(width: 20, height: 25)]))  // mostly vertical
        XCTAssertFalse(TwoFingerScroll.shouldBegin(moves: [CGSize(width: 30, height: 0)]))                                   // one finger glides
        XCTAssertFalse(TwoFingerScroll.shouldBegin(moves: [CGSize(width: 20, height: 0), CGSize(width: 20, height: 0), CGSize(width: 20, height: 0)]))
    }

    // MARK: scroll switch + one-finger scroll rule

    func testScrollOffNeverScrolls() {
        XCTAssertFalse(TouchScrollRule.shouldBegin(moves: [CGSize(width: 80, height: 0)], scrollOn: false))
        XCTAssertFalse(TouchScrollRule.shouldBegin(moves: [CGSize(width: 20, height: 3), CGSize(width: 18, height: -4)], scrollOn: false))
    }

    func testOneFingerSidewaysScrollsWhenOn() {
        XCTAssertTrue(TouchScrollRule.shouldBegin(moves: [CGSize(width: 14, height: 2)], scrollOn: true))
        XCTAssertTrue(TouchScrollRule.shouldBegin(moves: [CGSize(width: -40, height: 5)], scrollOn: true))
    }

    func testTapHoldAndSmallWiggleStillPlay() {
        XCTAssertFalse(TouchScrollRule.shouldBegin(moves: [CGSize(width: 0, height: 0)], scrollOn: true))      // tap / hold
        XCTAssertFalse(TouchScrollRule.shouldBegin(moves: [CGSize(width: 6, height: 3)], scrollOn: true))      // wiggle under the threshold
        XCTAssertFalse(TouchScrollRule.shouldBegin(moves: [CGSize(width: 20, height: 30)], scrollOn: true))    // mostly vertical: glides
    }

    func testTwoFingerRuleUnchangedAndThreeNeverScroll() {
        XCTAssertTrue(TouchScrollRule.shouldBegin(moves: [CGSize(width: 20, height: 3), CGSize(width: 18, height: -4)], scrollOn: true))
        XCTAssertFalse(TouchScrollRule.shouldBegin(moves: [CGSize(width: 20, height: 0), CGSize(width: -20, height: 0)], scrollOn: true))
        XCTAssertFalse(TouchScrollRule.shouldBegin(moves: [CGSize(width: 30, height: 0), CGSize(width: 30, height: 0), CGSize(width: 30, height: 0)], scrollOn: true))
        XCTAssertFalse(TouchScrollRule.shouldBegin(moves: [], scrollOn: true))
    }

    func testVisibleBlacksNeedBothNeighbours() {
        // C D E F G A B C  -> whites 60,62,64,65,67,69,71,72
        let whites = [60, 62, 64, 65, 67, 69, 71, 72]
        let allBlacks = [61, 63, 66, 68, 70, 73]
        XCTAssertEqual(TouchMetrics.visibleBlacks(whites: whites, allBlacks: allBlacks), [61, 63, 66, 68, 70])
        // cut after G: the A-flat / B-flat keys are not drawn
        XCTAssertEqual(TouchMetrics.visibleBlacks(whites: Array(whites.prefix(5)), allBlacks: allBlacks), [61, 63, 66])
    }

    // MARK: several fingers

    func testIndependentTouches() {
        var t = TouchNotes()
        XCTAssertEqual(t.move(1, to: 60), .init(off: nil, on: 60))
        XCTAssertEqual(t.move(2, to: 64), .init(off: nil, on: 64))
        XCTAssertEqual(t.move(3, to: 67), .init(off: nil, on: 67))
        XCTAssertEqual(t.count, 3)
        // finger 2 lifts: only its note stops
        XCTAssertEqual(t.end(2), .init(off: 64, on: nil))
        XCTAssertTrue(t.isHeld(60)); XCTAssertTrue(t.isHeld(67)); XCTAssertFalse(t.isHeld(64))
    }

    func testSlidingMovesOneFinger() {
        var t = TouchNotes()
        _ = t.move(1, to: 60)
        _ = t.move(2, to: 64)
        XCTAssertEqual(t.move(1, to: 62), .init(off: 60, on: 62))
        XCTAssertEqual(t.move(1, to: 62), .init())                    // same key: nothing
        XCTAssertEqual(t.note(for: 2), 64)                            // the other finger is untouched
        XCTAssertEqual(t.move(1, to: nil), .init(off: 62, on: nil))   // slid off the keys
    }

    func testTwoFingersOnOneKey() {
        var t = TouchNotes()
        XCTAssertEqual(t.move(1, to: 60), .init(off: nil, on: 60))
        XCTAssertEqual(t.move(2, to: 60), .init())                    // already sounding: no retrigger
        XCTAssertEqual(t.end(1), .init())                             // still held by finger 2
        XCTAssertEqual(t.end(2), .init(off: 60, on: nil))
        XCTAssertEqual(t.count, 0)
    }

    func testSlideOntoHeldKey() {
        var t = TouchNotes()
        _ = t.move(1, to: 60)
        _ = t.move(2, to: 62)
        XCTAssertEqual(t.move(1, to: 62), .init(off: 60, on: nil))    // 62 keeps sounding, 60 stops
    }

    func testClear() {
        var t = TouchNotes()
        _ = t.move(1, to: 60); _ = t.move(2, to: 60); _ = t.move(3, to: 65)
        XCTAssertEqual(Set(t.clear()), [60, 65])
        XCTAssertEqual(t.count, 0)
    }

    // MARK: pointer stays single-note

    @MainActor func testPointerStaysSingleNote() {
        let piano = PianoEngine()
        piano.mouseTo(60)
        piano.mouseTo(64)                       // the pointer moved: 60 is released
        XCTAssertEqual(piano.activeNotes, [64])
        piano.mouseTo(nil)
        XCTAssertTrue(piano.activeNotes.isEmpty)
    }

    @MainActor func testTouchesPlayTogetherAndPointerDoesNotAddUp() {
        let piano = PianoEngine()
        piano.touchTo(1, note: 60)
        piano.touchTo(2, note: 64)
        piano.touchTo(3, note: 67)
        XCTAssertEqual(piano.activeNotes, [60, 64, 67])   // a chord with three fingers
        piano.touchTo(2, note: 65)                         // finger 2 slides to F
        XCTAssertEqual(piano.activeNotes, [60, 65, 67])
        piano.touchEnded(1)
        XCTAssertEqual(piano.activeNotes, [65, 67])
        piano.touchEnded(2); piano.touchEnded(3)
        XCTAssertTrue(piano.activeNotes.isEmpty)
    }
}
