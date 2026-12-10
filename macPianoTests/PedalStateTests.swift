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
        XCTAssertTrue(PedalState(space: true).isHeld)
        XCTAssertTrue(PedalState(midi: true).isHeld)
    }

    // Round 51: pressing the switch with the pointer must not tint it, and pressing, dragging to the lock and
    // releasing must never pass through a state where neither held nor locked is true after the press began
    // (that gap was the blink). `isHeld || locked` is the switch's accent look.
    func testPointerPressNeverChangesTheLook() {
        var p = PedalState()
        func accent() -> Bool { p.locked || p.isHeld }
        p.setMouse(true)
        XCTAssertTrue(p.isDown)          // the pedal sounds while the pointer is down
        XCTAssertFalse(accent())         // but the switch looks unchanged (same as Scroll)
        p.setMouse(false)                // release at the on side: hold ends, then the lock rises
        XCTAssertFalse(accent())
        p.setLocked(true)
        XCTAssertTrue(accent())
    }

    func testSpaceTintSurvivesLocking() {
        var p = PedalState()
        p.setSpace(true)
        XCTAssertTrue(p.locked || p.isHeld)
        p.setLocked(true)                // locking clears Space; the look stays accent (no gap)
        XCTAssertTrue(p.locked || p.isHeld)
    }
}
