import XCTest
@testable import MoonCore

final class AudiusProviderTests: XCTestCase {
    let trackJSON = #"""
    {"id":"ZRRBr6","title":"Song","duration":214,"is_streamable":true,"is_stream_gated":false,"access":{"stream":true},
     "artwork":{"150x150":"https://img/s.jpg","1000x1000":"https://img/l.jpg"},
     "user":{"id":"eAZl3","name":"Artist","follower_count":12}}
    """#

    private func provider(_ routes: [String: (Int, String)]) -> (AudiusProvider, MockHTTP) {
        let http = MockHTTP(); http.routes = routes
        return (AudiusProvider(http: http), http)
    }

    func testSearchMapsFullLengthTracks() async throws {
        let (p, http) = provider(["tracks/search": (200, #"{"data":[\#(trackJSON)]}"#)])
        let r = try await p.search("song", scopes: [.tracks], limit: 5)
        let t = try XCTUnwrap(r.tracks.first)
        XCTAssertEqual(t.id, "audius:ZRRBr6")
        XCTAssertEqual(t.rights, .full)
        XCTAssertEqual(t.duration, 214)
        XCTAssertEqual(t.artistID, "eAZl3")
        XCTAssertEqual(t.artworkURL?.absoluteString, "https://img/l.jpg")
        XCTAssertEqual(t.streamURL?.absoluteString, "https://api.audius.co/v1/tracks/ZRRBr6/stream?app_name=MoonFocus")
        XCTAssertTrue(http.requests.first!.absoluteString.contains("query=song"))
    }

    func testGatedTrackIsUnavailable() async throws {
        let json = #"{"data":{"id":"a","title":"Paid","is_stream_gated":true,"access":{"stream":false}}}"#
        let (p, _) = provider(["tracks/a": (200, json)])
        let t = try await p.track(id: "a")
        XCTAssertEqual(t.rights, .unavailable)
        XCTAssertNil(t.streamURL)
    }

    func testSearchSplitsAlbumsFromPlaylists() async throws {
        let json = #"{"data":[{"id":"1","playlist_name":"LP","is_album":true},{"id":"2","playlist_name":"Mix","is_album":false}]}"#
        let (p, _) = provider(["playlists/search": (200, json)])
        let r = try await p.search("x", scopes: [.albums, .playlists], limit: 5)
        XCTAssertEqual(r.albums.map(\.title), ["LP"])
        XCTAssertEqual(r.playlists.map(\.title), ["Mix"])
    }

    func testMalformedItemsAreDroppedNotFatal() async throws {
        let (p, _) = provider(["tracks/trending": (200, #"{"data":[{"title":"no id"},\#(trackJSON)]}"#)])
        let charts = try await p.charts(genreID: nil)
        XCTAssertEqual(charts.tracks.count, 1)
    }

    func testMissingTrackThrowsNotFound() async {
        let (p, _) = provider(["tracks/zz": (200, #"{"data":null}"#)])
        do { _ = try await p.track(id: "zz"); XCTFail() }
        catch { XCTAssertEqual(error as? ProviderError, .notFound) }
    }

    func testStoredStreamAddressStaysFresh() {
        let (p, _) = provider([:])
        let old = Track(provider: .audius, remoteID: "a", title: "t", artistName: "a",
                        streamURL: URL(string: "https://api.audius.co/v1/tracks/a/stream"), rights: .full,
                        resolvedAt: Date(timeIntervalSince1970: 0))
        XCTAssertTrue(p.isFresh(old))
    }
}
