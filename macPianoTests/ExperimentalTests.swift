import XCTest
@testable import macPiano

final class ExperimentalTests: XCTestCase {
    private func freshDefaults() -> UserDefaults {
        let name = "macPianoTests." + UUID().uuidString
        let d = UserDefaults(suiteName: name)!
        d.removePersistentDomain(forName: name)
        return d
    }

    func testFlagsDefaultOff() {
        let f = ExperimentalFlags(defaults: freshDefaults())
        for flag in ExperimentalFlag.allCases { XCTAssertFalse(f.isOn(flag)) }
    }

    func testFlagsPersist() {
        let d = freshDefaults()
        let f = ExperimentalFlags(defaults: d)
        f.set(.harpsichordVelocity, true)
        XCTAssertTrue(f.isOn(.harpsichordVelocity))
        XCTAssertTrue(ExperimentalFlags(defaults: d).isOn(.harpsichordVelocity))
        f.set(.harpsichordVelocity, false)
        XCTAssertFalse(ExperimentalFlags(defaults: d).isOn(.harpsichordVelocity))
    }

    func testEveryFlagHasCategorySymbolAndSummary() {
        for flag in ExperimentalFlag.allCases {
            XCTAssertFalse(flag.title.isEmpty)
            XCTAssertFalse(flag.summary.isEmpty)
            XCTAssertFalse(flag.category.symbol.isEmpty)
        }
    }

    // The Experimental tab in Settings: hidden until the About window has been opened once, then it stays.
    func testUnlockOnFirstAbout() {
        let d = freshDefaults()
        let f = ExperimentalFlags(defaults: d)
        XCTAssertFalse(f.unlocked)
        f.unlock()
        XCTAssertTrue(f.unlocked)
        f.unlock()   // opening About again changes nothing
        XCTAssertTrue(f.unlocked)
        XCTAssertTrue(d.bool(forKey: "s.experimentalUnlocked"))
        XCTAssertTrue(ExperimentalFlags(defaults: d).unlocked)   // survives a relaunch
    }

    func testUnlockDoesNotTurnFlagsOn() {
        let f = ExperimentalFlags(defaults: freshDefaults())
        f.unlock()
        for flag in ExperimentalFlag.allCases { XCTAssertFalse(f.isOn(flag)) }
    }
}

final class VelocityPolicyTests: XCTestCase {
    func testDetection() {
        XCTAssertTrue(VelocityPolicy.isHarpsichord(name: "Harpsichord", program: 6, msb: 0x79, builtIn: true))
        XCTAssertTrue(VelocityPolicy.isHarpsichord(name: "Grand HARPSICHORD 8'", program: 3, msb: 0, builtIn: false))
        XCTAssertTrue(VelocityPolicy.isHarpsichord(name: "Preset 7", program: 6, msb: 0x79, builtIn: true))   // Apple GM program 7
        XCTAssertFalse(VelocityPolicy.isHarpsichord(name: "Preset 7", program: 6, msb: 0, builtIn: false))   // other bank: only the name counts
        XCTAssertFalse(VelocityPolicy.isHarpsichord(name: "Acoustic Grand Piano", program: 0, msb: 0x79, builtIn: true))
        XCTAssertFalse(VelocityPolicy.isHarpsichord(name: "Clavinet", program: 7, msb: 0x79, builtIn: true))
    }

    func testEffectiveVelocity() {
        XCTAssertEqual(VelocityPolicy.effective(requested: 40, locked: true), 120)
        XCTAssertEqual(VelocityPolicy.effective(requested: 127, locked: true), 120)
        XCTAssertEqual(VelocityPolicy.effective(requested: 40, locked: false), 40)
        XCTAssertEqual(VelocityPolicy.effective(requested: 0, locked: false), 1)
        XCTAssertEqual(VelocityPolicy.effective(requested: 200, locked: false), 127)
    }

    func testFlagTurnsLockOff() {
        XCTAssertTrue(VelocityPolicy.isLocked(harpsichord: true, controlEnabled: false))
        XCTAssertFalse(VelocityPolicy.isLocked(harpsichord: true, controlEnabled: true))
        XCTAssertFalse(VelocityPolicy.isLocked(harpsichord: false, controlEnabled: false))
    }
}
