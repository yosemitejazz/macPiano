import XCTest
@testable import macPiano

final class ScalesTests: XCTestCase {
    private func scale(_ name: String) -> Scale {
        return Scale.all.first { $0.name == name }!
    }

    // Offsets of the 11 white-key-row keys A S D F G H J K L ; '
    private func row(_ s: Scale) -> [Int] {
        return KeyMap.scaleRow.map { KeyMap.offset(for: $0, scale: s)! }
    }

    func testMinorBluesMapping() {
        // A=C S=Eb D=F F=F# G=G H=Bb J=C K=Eb L=F ;=F# '=G  (offsets from C)
        XCTAssertEqual(row(scale("Minor Blues")), [0, 3, 5, 6, 7, 10, 12, 15, 17, 18, 19])
    }

    func testMajorSevenNoteWrap() {
        XCTAssertEqual(row(scale("Major (Ionian)")), [0, 2, 4, 5, 7, 9, 11, 12, 14, 16, 17])
    }

    func testPentatonicFiveNoteWrap() {
        XCTAssertEqual(row(scale("Minor Pentatonic")), [0, 3, 5, 7, 10, 12, 15, 17, 19, 22, 24])
    }

    func testOffUsesChromaticMap() {
        XCTAssertEqual(KeyMap.offset(for: 0, scale: nil), 0)    // A
        XCTAssertEqual(KeyMap.offset(for: 13, scale: nil), 1)   // W
        XCTAssertEqual(KeyMap.offset(for: 39, scale: nil), 17)  // '
    }

    func testBlackKeysSilentWithScale() {
        let s = scale("Major (Ionian)")
        for code in KeyMap.blackKeys {
            XCTAssertNil(KeyMap.offset(for: code, scale: s))
            XCTAssertNotNil(KeyMap.notes[code])
        }
    }

    func testScaleRowAndBlackKeysCoverEveryNoteKey() {
        XCTAssertEqual(Set(KeyMap.scaleRow).union(KeyMap.blackKeys), Set(KeyMap.notes.keys))
        XCTAssertEqual(KeyMap.scaleRow.count, 11)
    }

    func testIntervalSanity() {
        var ids = Set<String>()
        for s in Scale.all {
            XCTAssertEqual(s.intervals.first, 0, s.name)
            XCTAssertEqual(s.intervals, s.intervals.sorted(), s.name)
            XCTAssertEqual(Set(s.intervals).count, s.intervals.count, s.name + " has duplicates")
            XCTAssertTrue(s.intervals.allSatisfy { $0 >= 0 && $0 < 12 }, s.name)
            XCTAssertTrue(ids.insert(s.id).inserted, "duplicate id " + s.id)
            XCTAssertFalse(s.id.isEmpty)
        }
    }

    func testNoTwoScalesShareIntervals() {
        let all = Scale.all.map { $0.intervals.map(String.init).joined(separator: ",") }
        XCTAssertEqual(Set(all).count, all.count)
    }

    func testLookup() {
        XCTAssertNil(Scale.find(""))
        XCTAssertEqual(Scale.find("minor-blues")?.name, "Minor Blues")
    }
}
