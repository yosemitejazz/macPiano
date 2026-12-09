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

    // MARK: The computer-keyboard piano works in every mode (Round 49 reverted Round 48)

    func testEveryMappedKeyIsActive() {
        for code in KeyMap.tracked {
            XCTAssertTrue(KeyInputPolicy.isActiveKey(code, sustainKey: 0), "key \(code)")
        }
        XCTAssertFalse(KeyInputPolicy.isActiveKey(50, sustainKey: 0))   // unmapped key
    }

    func testSustainKeySettingPicksSpaceAndTab() {
        XCTAssertTrue(KeyInputPolicy.isActiveKey(KeyMap.sustain, sustainKey: 1))
        XCTAssertFalse(KeyInputPolicy.isActiveKey(KeyMap.sustainAlt, sustainKey: 1))
        XCTAssertFalse(KeyInputPolicy.isActiveKey(KeyMap.sustain, sustainKey: 2))
        XCTAssertTrue(KeyInputPolicy.isActiveKey(KeyMap.sustainAlt, sustainKey: 2))
    }
}
