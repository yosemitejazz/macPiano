import XCTest
@testable import macPiano

final class ChordNamerTests: XCTestCase {
    func testTooFewNotesGivesNoName() {
        XCTAssertNil(ChordNamer.name(notes: [60, 64], major7Style: 1))
        XCTAssertNil(ChordNamer.name(notes: [], major7Style: 1))
    }

    func testMajorTriadIsNamedByRoot() {
        XCTAssertEqual(ChordNamer.name(notes: [60, 64, 67], major7Style: 1), "C")
    }

    func testDominantSeventh() {
        XCTAssertEqual(ChordNamer.name(notes: [60, 64, 67, 70], major7Style: 1), "C7")
    }

    func testMajorSeventhStyles() {
        XCTAssertEqual(ChordNamer.name(notes: [60, 64, 67, 71], major7Style: 1), "Cmaj7")
        XCTAssertEqual(ChordNamer.name(notes: [60, 64, 67, 71], major7Style: 0), "C" + ChordNamer.delta + "7")
    }

    func testInversionIsShownAsSlashChord() {
        // D F G B: G7 over D, not Dm6add11
        XCTAssertEqual(ChordNamer.name(notes: [62, 65, 67, 71], major7Style: 1), "G7/D")
    }

    func testOctaveDoublingDoesNotChangeTheName() {
        XCTAssertEqual(ChordNamer.name(notes: [48, 60, 64, 67, 76], major7Style: 1),
                       ChordNamer.name(notes: [60, 64, 67], major7Style: 1))
    }
}
