import XCTest
@testable import MoonCore

final class YouTubeLookupTests: XCTestCase {
    private func lookup(_ status: Int, _ body: String) -> YouTubeLookup {
        let http = MockHTTP()
        http.routes = ["api/youtube": (status, body)]
        return YouTubeLookup(http: http)
    }

    func testSearchReturnsVideosAndDropsMalformedIDs() async throws {
        let body = #"{"videos":[{"videoId":"YQHsXMglC9A","title":"Hello","channel":"Adele","durationSec":367},{"videoId":"\"><script>","title":"x","channel":"y","durationSec":1}]}"#
        let videos = try await lookup(200, body).search("adele hello")
        XCTAssertEqual(videos.map(\.videoId), ["YQHsXMglC9A"])
        XCTAssertEqual(videos.first?.thumbnailURL?.absoluteString, "https://i.ytimg.com/vi/YQHsXMglC9A/mqdefault.jpg")
    }

    func testAVideoBecomesAPlayableSongWithCleanNames() async throws {
        let video = YouTubeVideo(videoId: "YQHsXMglC9A", title: "Adele - Hello (Official Music Video)", channel: "AdeleVEVO", durationSec: 367)
        let track = video.track
        XCTAssertEqual(track.artistName, "Adele")
        XCTAssertEqual(track.title, "Hello")
        XCTAssertTrue(track.isPlayable)
        let resolved = try await ProviderRegistry().resolve(track)
        XCTAssertEqual(resolved.streamURL?.absoluteString, "moonyoutube://video/YQHsXMglC9A")
    }

    func testArtistComesFromTheChannelWhenTheTitleHasNone() {
        let video = YouTubeVideo(videoId: "YQHsXMglC9A", title: "Hello", channel: "Adele - Topic", durationSec: 1)
        XCTAssertEqual(video.track.artistName, "Adele")
    }

    func testDailyLimitAndOutageAreDistinct() async {
        for (status, expected) in [(429, YouTubeLookupError.dailyLimit), (503, .unavailable), (200, .unavailable)] {
            do {
                _ = try await lookup(status, "{}").search("x")
                XCTFail("Expected an error for \(status)")
            } catch {
                XCTAssertEqual(error as? YouTubeLookupError, expected)
            }
        }
    }

    func testEntriesFromTheRemovedPreviewSourceAreNotLoaded() async throws {
        await MainActor.run {
            let store = MemoryStore()
            let old = LibraryStore(store: store)
            old.toggleLike(makeTrack(1, rights: .preview, provider: .deezer))
            old.toggleLike(makeTrack(2))
            XCTAssertEqual(LibraryStore(store: store).likedTracks.map(\.id), ["audius:2"])
        }
    }
}
