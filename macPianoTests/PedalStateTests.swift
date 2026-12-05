import XCTest
@testable import macPiano

final class PedalStateTests: XCTestCase {
    func testStartsUp() { XCTAssertFalse(PedalState().isDown) }

    func testEachSourceAloneHoldsThePedal() {
        XCTAssertTrue(PedalState(locked: true).isDown)
        XCTAssertTrue(PedalState(space: true).isDown)
        XCTAssertTrue(PedalState(mouse: true).isDown)
        XCTAssertTrue(PedalState(midi: true).isDown)
    }

    func testReleasingOneSourceKeepsTheOthers() {
        var p = PedalState(locked: true, space: true)
        p.space = false
        XCTAssertTrue(p.isDown)          // locked: releasing Space keeps it on
        p.locked = false
        XCTAssertFalse(p.isDown)
        p = PedalState(space: true, midi: true)
        p.midi = false
        XCTAssertTrue(p.isDown)
    }

    func testUnlockingWhileSpaceHeldKeepsPedalDown() {
        var p = PedalState(locked: true, space: true)
        p.locked = false
        XCTAssertTrue(p.isDown)
        XCTAssertTrue(p.isHeld)
    }

    func testHeldIgnoresTheLock() {
        XCTAssertFalse(PedalState(locked: true).isHeld)
        XCTAssertTrue(PedalState(mouse: true).isHeld)
    }
}
