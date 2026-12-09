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
}
