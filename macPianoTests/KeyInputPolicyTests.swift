import XCTest
@testable import macPiano

final class KeyInputPolicyTests: XCTestCase {
    func testPollNeverStartsKeysWithoutAMouseHeldInTheApp() {
        // Spotlight, Raycast, input methods: macPiano stays active and key but gets no key events.
        XCTAssertFalse(KeyInputPolicy.pollMayStart(suspended: false, mouseHeldInApp: false, modifiersDown: false))
    }

    func testPollMayStartKeysWhileAControlHoldsTheMouse() {
        XCTAssertTrue(KeyInputPolicy.pollMayStart(suspended: false, mouseHeldInApp: true, modifiersDown: false))
    }

    func testPollDoesNotStartKeysWhenSuspendedOrWithCommandControl() {
        XCTAssertFalse(KeyInputPolicy.pollMayStart(suspended: true, mouseHeldInApp: true, modifiersDown: false))
        XCTAssertFalse(KeyInputPolicy.pollMayStart(suspended: false, mouseHeldInApp: true, modifiersDown: true))
    }

    // MARK: Touch Mode turns the computer-keyboard piano off

    func testMouseModeKeepsEveryMappedKey() {
        for code in KeyMap.tracked {
            XCTAssertTrue(KeyInputPolicy.isActiveKey(code, touchMode: false, sustainKey: 0), "key \(code)")
        }
        XCTAssertFalse(KeyInputPolicy.isActiveKey(50, touchMode: false, sustainKey: 0))   // unmapped key
    }

    func testTouchModeSilencesNotesOctaveVelocityAndBendKeys() {
        for code in KeyMap.notes.keys {
            XCTAssertFalse(KeyInputPolicy.isActiveKey(code, touchMode: true, sustainKey: 0), "note key \(code)")
        }
        for code in [KeyMap.octaveDown, KeyMap.octaveUp, KeyMap.velocityDown, KeyMap.velocityUp, KeyMap.bendDown, KeyMap.bendUp] {
            XCTAssertFalse(KeyInputPolicy.isActiveKey(code, touchMode: true, sustainKey: 0), "shortcut key \(code)")
        }
    }

    func testTouchModeKeepsSpaceAndTabAsThePedalPerSetting() {
        XCTAssertTrue(KeyInputPolicy.isActiveKey(KeyMap.sustain, touchMode: true, sustainKey: 0))
        XCTAssertTrue(KeyInputPolicy.isActiveKey(KeyMap.sustainAlt, touchMode: true, sustainKey: 0))
        XCTAssertTrue(KeyInputPolicy.isActiveKey(KeyMap.sustain, touchMode: true, sustainKey: 1))
        XCTAssertFalse(KeyInputPolicy.isActiveKey(KeyMap.sustainAlt, touchMode: true, sustainKey: 1))
        XCTAssertFalse(KeyInputPolicy.isActiveKey(KeyMap.sustain, touchMode: true, sustainKey: 2))
        XCTAssertTrue(KeyInputPolicy.isActiveKey(KeyMap.sustainAlt, touchMode: true, sustainKey: 2))
    }
}
