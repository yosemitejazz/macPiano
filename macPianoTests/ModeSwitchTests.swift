import XCTest
@testable import macPiano

final class ModeSwitchTests: XCTestCase {
    private func act(_ p: ModeSwitchPolicy, _ e: ModeSwitchEvent, touchMode: Bool, prompt: Int = 0, asked: Bool = false) -> ModeSwitchAction {
        ModeSwitch.action(policy: p, event: e, touchMode: touchMode, touchPrompt: prompt, askedThisLaunch: asked)
    }

    func testAskKeepsTheCurrentPrompts() {
        XCTAssertEqual(act(.ask, .touchUsed, touchMode: false, prompt: 0), .ask)
        XCTAssertEqual(act(.ask, .touchUsed, touchMode: false, prompt: 2), .none)   // already answered
        XCTAssertEqual(act(.ask, .mouseUsed, touchMode: true), .ask)
        XCTAssertEqual(act(.ask, .mouseUsed, touchMode: true, asked: true), .none)  // once per launch
    }

    func testAutomaticSwitchesWithoutAsking() {
        XCTAssertEqual(act(.automatic, .touchUsed, touchMode: false, prompt: 2), .switchNow)
        XCTAssertEqual(act(.automatic, .mouseUsed, touchMode: true, asked: true), .switchNow)
    }

    func testNeverDoesNothing() {
        XCTAssertEqual(act(.never, .touchUsed, touchMode: false), .none)
        XCTAssertEqual(act(.never, .mouseUsed, touchMode: true), .none)
    }

    func testNothingHappensWhenAlreadyInTheMatchingMode() {
        for p in ModeSwitchPolicy.allCases {
            XCTAssertEqual(act(p, .touchUsed, touchMode: true), .none)
            XCTAssertEqual(act(p, .mouseUsed, touchMode: false), .none)
        }
    }

    func testDontAskAgainStoresTheAnswerAsThePolicy() {
        XCTAssertEqual(ModeSwitch.policyAfterAnswer(suppress: true, switched: true), .automatic)
        XCTAssertEqual(ModeSwitch.policyAfterAnswer(suppress: true, switched: false), .never)
        XCTAssertNil(ModeSwitch.policyAfterAnswer(suppress: false, switched: true))
        XCTAssertNil(ModeSwitch.policyAfterAnswer(suppress: false, switched: false))
    }

    func testPolicyRawValuesAreStable() {
        XCTAssertEqual(ModeSwitchPolicy.ask.rawValue, 0)
        XCTAssertEqual(ModeSwitchPolicy.automatic.rawValue, 1)
        XCTAssertEqual(ModeSwitchPolicy.never.rawValue, 2)
    }

    // MARK: Key letters

    func testKeyLettersPerMode() {
        XCTAssertFalse(KeyLetters.off.shows(touchMode: false))
        XCTAssertFalse(KeyLetters.off.shows(touchMode: true))
        XCTAssertTrue(KeyLetters.mouseOnly.shows(touchMode: false))
        XCTAssertFalse(KeyLetters.mouseOnly.shows(touchMode: true))
        XCTAssertFalse(KeyLetters.touchOnly.shows(touchMode: false))
        XCTAssertTrue(KeyLetters.touchOnly.shows(touchMode: true))
        XCTAssertTrue(KeyLetters.both.shows(touchMode: false))
        XCTAssertTrue(KeyLetters.both.shows(touchMode: true))
    }

    func testKeyLettersMigration() {
        XCTAssertEqual(KeyLetters.migrated(legacyShowLabels: true), .both)
        XCTAssertEqual(KeyLetters.migrated(legacyShowLabels: false), .off)
        XCTAssertEqual(KeyLetters.migrated(legacyShowLabels: nil), .both)
    }

    func testSettingsMigratesTheOldKeyAndKeepsTheNewOne() {
        let u = UserDefaults.standard
        let oldNew = u.object(forKey: "s.keyLetters"), oldLegacy = u.object(forKey: "s.showKeyLabels")
        defer {
            if let v = oldNew { u.set(v, forKey: "s.keyLetters") } else { u.removeObject(forKey: "s.keyLetters") }
            if let v = oldLegacy { u.set(v, forKey: "s.showKeyLabels") } else { u.removeObject(forKey: "s.showKeyLabels") }
        }
        u.removeObject(forKey: "s.keyLetters"); u.set(false, forKey: "s.showKeyLabels")
        XCTAssertEqual(AppSettings().keyLetters, KeyLetters.off.rawValue)
        XCTAssertEqual(u.integer(forKey: "s.keyLetters"), KeyLetters.off.rawValue)   // saved, so later edits of the legacy key are ignored
        u.set(true, forKey: "s.showKeyLabels")
        XCTAssertEqual(AppSettings().keyLetters, KeyLetters.off.rawValue)
        u.removeObject(forKey: "s.keyLetters"); u.set(true, forKey: "s.showKeyLabels")
        XCTAssertEqual(AppSettings().keyLetters, KeyLetters.both.rawValue)
        u.set(KeyLetters.touchOnly.rawValue, forKey: "s.keyLetters")
        XCTAssertEqual(AppSettings().keyLetters, KeyLetters.touchOnly.rawValue)
    }
}
