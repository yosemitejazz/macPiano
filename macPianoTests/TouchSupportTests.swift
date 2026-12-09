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
        let s = TouchMetrics.keySizes(pointsPerMM: 5.0)
        XCTAssertEqual(s.white, 117.5, accuracy: 0.001)   // 23.5 mm
        XCTAssertEqual(s.black, 65, accuracy: 0.001)      // 13 mm, inside 10...14
        XCTAssertFalse(s.usedFallback)
        XCTAssertTrue(TouchMetrics.blackKeyRangeMM.contains(TouchMetrics.blackKeyMM))
    }

    func testFallbackSizes() {
        let s = TouchMetrics.keySizes(pointsPerMM: nil)
        XCTAssertTrue(s.usedFallback)
        XCTAssertEqual(s.white, 66.6, accuracy: 0.1)
        XCTAssertGreaterThanOrEqual(s.black, 36)          // never below the 36 pt touch target
        XCTAssertGreaterThan(s.white, 36)
    }

    // MARK: how many keys fit

    func testWhiteKeyCount() {
        XCTAssertEqual(TouchMetrics.whiteKeyCount(fitting: 1164, whiteWidth: 130.7), 8)
        XCTAssertEqual(TouchMetrics.whiteKeyCount(fitting: 130.7, whiteWidth: 130.7), 1)
        XCTAssertEqual(TouchMetrics.whiteKeyCount(fitting: 50, whiteWidth: 130.7), 1)     // at least one
        XCTAssertEqual(TouchMetrics.whiteKeyCount(fitting: 0, whiteWidth: 100), 1)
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
