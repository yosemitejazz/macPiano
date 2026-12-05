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
        var p = PedalState(locked: true)
        p.locked = false
        XCTAssertFalse(p.isDown)
        p = PedalState(space: true, midi: true)
        p.midi = false
        XCTAssertTrue(p.isDown)
    }

    func testLockDisablesSpaceAndMouse() {
        var p = PedalState()
        p.setLocked(true)
        p.setSpace(true)
        p.setMouse(true)
        XCTAssertFalse(p.space)
        XCTAssertFalse(p.mouse)
        p.setLocked(false)
        XCTAssertFalse(p.isDown)          // Space presses while locked did nothing
    }

    func testLockingClearsAHeldSpace() {
        var p = PedalState(space: true)
        p.setLocked(true)
        XCTAssertFalse(p.space)
        XCTAssertTrue(p.isDown)           // still down because of the lock
        p.setLocked(false)
        XCTAssertFalse(p.isDown)
    }

    func testMidiStillWorksWhileLocked() {
        var p = PedalState()
        p.setLocked(true)
        p.midi = true
        p.setLocked(false)
        XCTAssertTrue(p.isDown)
    }

    func testSpaceWorksWhenUnlocked() {
        var p = PedalState()
        p.setSpace(true)
        XCTAssertTrue(p.isDown)
        p.setSpace(false)
        XCTAssertFalse(p.isDown)
    }

    func testHeldIgnoresTheLock() {
        XCTAssertFalse(PedalState(locked: true).isHeld)
        XCTAssertTrue(PedalState(mouse: true).isHeld)
    }
}
