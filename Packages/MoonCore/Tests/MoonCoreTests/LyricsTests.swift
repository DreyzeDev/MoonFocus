import XCTest
@testable import MoonCore

final class LyricsTests: XCTestCase {
    func testParsesTimestampsAndSorts() {
        let lines = LRCParser.parse("[ar:Someone]\n[00:12.50]Second\n[00:01.00]First\n")
        XCTAssertEqual(lines.map(\.text), ["First", "Second"])
        XCTAssertEqual(lines[1].time, 12.5, accuracy: 0.001)
    }

    func testMultipleTimestampsPerLine() {
        let lines = LRCParser.parse("[00:10.00][00:30.00]Chorus")
        XCTAssertEqual(lines.map(\.time), [10, 30])
        XCTAssertEqual(Set(lines.map(\.text)), ["Chorus"])
    }

    func testOffsetTag() {
        let lines = LRCParser.parse("[offset:500]\n[00:10.00]Line")
        XCTAssertEqual(lines.first?.time ?? 0, 9.5, accuracy: 0.001)
    }

    func testIgnoresMetadataAndGarbage() {
        XCTAssertTrue(LRCParser.parse("[ti:Title]\n[by:me]\njust text").isEmpty)
    }

    func testCurrentIndex() {
        let l = LRCParser.parse("[00:05.00]a\n[00:10.00]b\n[00:15.00]c")
        XCTAssertNil(LRCParser.currentIndex(in: l, at: 2))
        XCTAssertEqual(LRCParser.currentIndex(in: l, at: 5), 0)
        XCTAssertEqual(LRCParser.currentIndex(in: l, at: 12), 1)
        XCTAssertEqual(LRCParser.currentIndex(in: l, at: 999), 2)
    }

    func testClientReturnsSynced() async throws {
        let http = MockHTTP()
        http.routes["api/get"] = (200, #"{"duration":200,"instrumental":false,"plainLyrics":"a","syncedLyrics":"[00:01.00]hello"}"#)
        let r = try await LRCLIBClient(http: http).lyrics(for: makeTrack(1))
        XCTAssertEqual(r, .synced([LyricLine(time: 1, text: "hello")]))
    }

    func testClientFallsBackToPlain() async throws {
        let http = MockHTTP()
        http.routes["api/get"] = (200, #"{"plainLyrics":"just words","syncedLyrics":null}"#)
        let r = try await LRCLIBClient(http: http).lyrics(for: makeTrack(1))
        XCTAssertEqual(r, .plain("just words"))
    }

    func testClientUnavailableWhenNothingFound() async throws {
        let http = MockHTTP() // everything 404
        let r = try await LRCLIBClient(http: http).lyrics(for: makeTrack(1))
        XCTAssertEqual(r, .unavailable)
    }

    func testClientInstrumental() async throws {
        let http = MockHTTP()
        http.routes["api/get"] = (200, #"{"instrumental":true,"plainLyrics":"","syncedLyrics":""}"#)
        let r = try await LRCLIBClient(http: http).lyrics(for: makeTrack(1))
        XCTAssertEqual(r, .instrumental)
    }

    func testClientSurfacesServerErrors() async {
        let http = MockHTTP(); http.routes["api/get"] = (500, "{}")
        do { _ = try await LRCLIBClient(http: http).lyrics(for: makeTrack(1)); XCTFail() }
        catch { XCTAssertEqual(error as? ProviderError, .http(500)) }
    }
}
