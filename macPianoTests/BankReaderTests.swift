import XCTest
@testable import macPiano

final class BankReaderTests: XCTestCase {
    func testMissingFileGivesNoPresets() {
        let url = URL(fileURLWithPath: "/nonexistent/none.sf2")
        XCTAssertTrue(BankReader.presets(in: url).isEmpty)
    }

    func testGarbageFileGivesNoPresets() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("garbage-\(UUID().uuidString).sf2")
        try Data(repeating: 0x41, count: 256).write(to: url)
        defer { try? FileManager.default.removeItem(at: url) }
        XCTAssertTrue(BankReader.presets(in: url).isEmpty)
    }

    func testAppleGeneralMIDIBankHasPresets() throws {
        let url = PianoEngine.appleGM
        try XCTSkipUnless(FileManager.default.fileExists(atPath: url.path), "Apple GM bank not present")
        XCTAssertFalse(BankReader.presets(in: url).isEmpty)
    }
}
