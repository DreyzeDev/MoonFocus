import XCTest
@testable import MoonCore

final class PersistenceTests: XCTestCase {
    private func tempDir() -> URL {
        let u = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        return u
    }

    func testFileStoreRoundTrip() throws {
        let s = JSONFileStore(directory: tempDir())
        try s.save(["a", "b"], key: "k")
        XCTAssertEqual(s.load([String].self, key: "k"), ["a", "b"])
        s.remove(key: "k")
        XCTAssertNil(s.load([String].self, key: "k"))
    }

    func testCorruptFileIsQuarantinedNotCrashing() throws {
        let dir = tempDir()
        let s = JSONFileStore(directory: dir)
        try Data("{not json".utf8).write(to: dir.appendingPathComponent("k.json"))
        XCTAssertNil(s.load([String].self, key: "k"))
        XCTAssertTrue(FileManager.default.fileExists(atPath: dir.appendingPathComponent("k.corrupt.json").path))
    }

    func testTrackCodableKeepsAllFields() throws {
        let t = makeTrack(4)
        let back = try JSONDecoder.moon.decode(Track.self, from: JSONEncoder.moon.encode(t))
        XCTAssertEqual(back.streamURL, t.streamURL)
        XCTAssertEqual(back.provider, .deezer)
        XCTAssertEqual(back.rights, .preview)
    }

    func testLocalFileLocatorRoundTrip() {
        LocalFileLocator.baseDirectory = URL(fileURLWithPath: "/tmp/base")
        let u = LocalFileLocator.url(forFilename: "song one.mp3")
        XCTAssertEqual(LocalFileLocator.resolve(u).path, "/tmp/base/song one.mp3")
        let remote = URL(string: "https://x/y.mp3")!
        XCTAssertEqual(LocalFileLocator.resolve(remote), remote)
    }
}
