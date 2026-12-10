import XCTest
@testable import macPiano

final class UpdatesTests: XCTestCase {
    private func v(_ s: String) -> AppVersion { AppVersion.parse(s)! }

    func testOrdering() {
        XCTAssertTrue(v("1.0.0-rc1") < v("1.0.0-rc2"))
        XCTAssertTrue(v("1.0.0-rc2") < v("1.0.0"))
        XCTAssertTrue(v("1.0.0") < v("1.0.1"))
        XCTAssertTrue(v("1.0.0-rc.9") < v("1.0.0-rc.10"))
        XCTAssertTrue(v("1.0.0-alpha1") < v("1.0.0-beta1"))
        XCTAssertTrue(v("1.0.0-beta2") < v("1.0.0-rc1"))
        XCTAssertTrue(v("1.9.0") < v("1.10.0"))
        XCTAssertTrue(v("0.9.9") < v("1.0.0-rc1"))
    }

    func testTagFormatsAreEqual() {
        XCTAssertEqual(v("v1.0.0-rc1"), v("1.0.0-rc.1"))
        XCTAssertEqual(v("1.0.0-RC1"), v("1.0.0 RC1"))
        XCTAssertEqual(v("1.0.0rc1"), v("v1.0.0-rc1"))
        XCTAssertEqual(v("v1.0"), v("1.0.0"))
        XCTAssertEqual(v("V2"), v("2.0.0"))
        XCTAssertEqual(v("1.0.0+build7"), v("1.0.0"))
    }

    func testUnparsableTags() {
        XCTAssertNil(AppVersion.parse(""))
        XCTAssertNil(AppVersion.parse("latest"))
        XCTAssertNil(AppVersion.parse("nightly-2026"))
    }

    func testDisplayAndFlags() {
        XCTAssertEqual(v("v1.0.0-rc.1").display, "1.0.0 RC1")
        XCTAssertEqual(v("1.2.3").display, "1.2.3")
        XCTAssertTrue(v("1.0.0-rc1").isPrerelease)
        XCTAssertFalse(v("1.0.0").isPrerelease)
    }

    private let fixture = """
    [
      {"tag_name":"v1.0.0-rc2","name":"macPiano 1.0.0 RC2","body":"## New\\n- Faster **sounds**\\n- Fix [link](https://x.y)","draft":false,"prerelease":true,
       "html_url":"https://github.com/yosemitejazz/macPiano/releases/tag/v1.0.0-rc2",
       "assets":[{"name":"macPiano.zip","browser_download_url":"https://example.com/macPiano.zip"},{"name":"macPiano.dmg","browser_download_url":"https://example.com/macPiano.dmg"}]},
      {"tag_name":"v1.0.0","name":"","body":null,"draft":false,"prerelease":false,"html_url":"https://github.com/yosemitejazz/macPiano/releases/tag/v1.0.0","assets":[]},
      {"tag_name":"v1.0.1","name":"Draft","body":"x","draft":true,"prerelease":false,"html_url":"https://github.com/yosemitejazz/macPiano/releases/tag/v1.0.1","assets":[]},
      {"tag_name":"weekly","name":"junk","body":"","draft":false,"prerelease":false,"html_url":"https://github.com/yosemitejazz/macPiano/releases/tag/weekly","assets":[]}
    ]
    """

    private func releases() throws -> [GitHubRelease] {
        try UpdateLogic.releases(status: 200, rateLimitRemaining: "50", data: Data(fixture.utf8))
    }

    func testSelectionForPrereleaseAppWithBeta() throws {
        // Running RC1, betas included: the final 1.0.0 is the newest (RC2 < 1.0.0), drafts and junk tags are skipped.
        let r = UpdateLogic.newest(in: try releases(), than: v("1.0.0-rc1"), includeBeta: true)
        XCTAssertEqual(r?.tagName, "v1.0.0")
        // Without the final release, RC2 wins over RC1.
        let onlyPre = try releases().filter { $0.prerelease }
        XCTAssertEqual(UpdateLogic.newest(in: onlyPre, than: v("1.0.0-rc1"), includeBeta: true)?.tagName, "v1.0.0-rc2")
        XCTAssertNil(UpdateLogic.newest(in: onlyPre, than: v("1.0.0-rc2"), includeBeta: true))
    }

    func testBetaOffOffersOnlyFinals() throws {
        let all = try releases()
        let onlyPre = all.filter { $0.prerelease }
        // Running RC1 with betas off: RC2 is not offered, the newer final 1.0.0 is.
        XCTAssertNil(UpdateLogic.newest(in: onlyPre, than: v("1.0.0-rc1"), includeBeta: false))
        XCTAssertEqual(UpdateLogic.newest(in: all, than: v("1.0.0-rc1"), includeBeta: false)?.tagName, "v1.0.0")
        // A release flagged prerelease on GitHub is skipped even when its tag looks final.
        let flagged = try UpdateLogic.releases(status: 200, rateLimitRemaining: nil, data: Data(
            #"[{"tag_name":"v1.1.0","name":"","body":null,"draft":false,"prerelease":true,"html_url":"https://x.y","assets":[]}]"#.utf8))
        XCTAssertNil(UpdateLogic.newest(in: flagged, than: v("1.0.0"), includeBeta: false))
        XCTAssertEqual(UpdateLogic.newest(in: flagged, than: v("1.0.0"), includeBeta: true)?.tagName, "v1.1.0")
    }

    func testSelectionForFinalApp() throws {
        let onlyPre = try releases().filter { $0.prerelease }
        XCTAssertNil(UpdateLogic.newest(in: onlyPre, than: v("0.9.0"), includeBeta: false))
        XCTAssertEqual(UpdateLogic.newest(in: onlyPre, than: v("0.9.0"), includeBeta: true)?.tagName, "v1.0.0-rc2")
        XCTAssertNil(UpdateLogic.newest(in: try releases(), than: v("1.0.0"), includeBeta: false))   // 1.0.1 is a draft
        XCTAssertNil(UpdateLogic.newest(in: try releases(), than: v("1.0.0"), includeBeta: true))
    }

    func testBetaPreferenceDefaultsFollowTheRunningBuild() {
        let d = UserDefaults(suiteName: "macPianoTests.beta")!
        d.removePersistentDomain(forName: "macPianoTests.beta")
        XCTAssertTrue(BetaPreference.isOn(defaults: d, runningIsPrerelease: true))    // RC build: on until the user decides
        XCTAssertFalse(BetaPreference.isOn(defaults: d, runningIsPrerelease: false))  // final build: off
        BetaPreference.set(false, defaults: d)                                        // the user's choice sticks
        XCTAssertFalse(BetaPreference.isOn(defaults: d, runningIsPrerelease: true))
        BetaPreference.set(true, defaults: d)
        XCTAssertTrue(BetaPreference.isOn(defaults: d, runningIsPrerelease: false))
        d.removePersistentDomain(forName: "macPianoTests.beta")
    }

    func testEmptyListIsUpToDate() throws {
        let none = try UpdateLogic.releases(status: 200, rateLimitRemaining: nil, data: Data("[]".utf8))
        XCTAssertNil(UpdateLogic.newest(in: none, than: v("1.0.0-rc1"), includeBeta: true))
    }

    func testDownloadURLAndTitle() throws {
        let rs = try releases()
        XCTAssertEqual(rs[0].downloadURL.absoluteString, "https://example.com/macPiano.dmg")   // .dmg beats .zip
        XCTAssertEqual(rs[1].downloadURL.absoluteString, "https://github.com/yosemitejazz/macPiano/releases/tag/v1.0.0")
        XCTAssertEqual(rs[0].title, "macPiano 1.0.0 RC2")
        XCTAssertEqual(rs[1].title, "v1.0.0")   // empty name falls back to the tag
    }

    func testHTTPErrors() {
        XCTAssertThrowsError(try UpdateLogic.releases(status: 403, rateLimitRemaining: "0", data: Data())) {
            XCTAssertEqual($0 as? UpdateError, .rateLimited)
        }
        XCTAssertThrowsError(try UpdateLogic.releases(status: 429, rateLimitRemaining: nil, data: Data())) {
            XCTAssertEqual($0 as? UpdateError, .rateLimited)
        }
        XCTAssertThrowsError(try UpdateLogic.releases(status: 404, rateLimitRemaining: nil, data: Data())) {
            XCTAssertEqual($0 as? UpdateError, .http(404))
        }
        XCTAssertThrowsError(try UpdateLogic.releases(status: 200, rateLimitRemaining: nil, data: Data("{".utf8))) {
            XCTAssertEqual($0 as? UpdateError, .unreadable)
        }
    }

    func testReleaseNotesBlocks() {
        let b = ReleaseNotes.blocks(from: "## New\r\n\r\n- one\n* two\nplain text\n#Tight")
        XCTAssertEqual(b, [.heading("New"), .bullet("one"), .bullet("two"), .paragraph("plain text"), .heading("Tight")])
        XCTAssertEqual(String(ReleaseNotes.attributed("Faster **sounds**").characters), "Faster sounds")
    }
}
