import XCTest
@testable import MoonCore

final class DeezerProviderTests: XCTestCase {
    let trackJSON = #"""
    {"id":3135556,"title":"Harder, Better","duration":224,"preview":"https://cdn/p.mp3","explicit_lyrics":false,"readable":true,
     "artist":{"id":27,"name":"Daft Punk","picture_xl":"https://img/a.jpg"},
     "album":{"id":302127,"title":"Discovery","cover_xl":"https://img/c.jpg"}}
    """#

    private func provider(_ routes: [String: (Int, String)]) -> (DeezerProvider, MockHTTP) {
        let http = MockHTTP(); http.routes = routes
        return (DeezerProvider(http: http), http)
    }

    func testSearchMapsTracksAsPreviews() async throws {
        let (p, http) = provider(["search?": (200, #"{"data":[\#(trackJSON)],"total":1}"#)])
        let r = try await p.search("daft", scopes: [.tracks], limit: 5)
        let t = try XCTUnwrap(r.tracks.first)
        XCTAssertEqual(t.id, "deezer:3135556")
        XCTAssertEqual(t.rights, .preview)
        XCTAssertEqual(t.streamURL?.absoluteString, "https://cdn/p.mp3")
        XCTAssertEqual(t.albumTitle, "Discovery")
        XCTAssertTrue(http.requests.first!.absoluteString.contains("q=daft"))
    }

    func testTrackWithoutPreviewIsUnavailable() async throws {
        let json = #"{"id":1,"title":"X","duration":10,"preview":"","artist":{"id":2,"name":"A"}}"#
        let (p, _) = provider(["track/1": (200, json)])
        let t = try await p.track(id: "1")
        XCTAssertEqual(t.rights, .unavailable)
        XCTAssertFalse(t.isPlayable)
    }

    func testNotReadableTrackIsUnavailable() async throws {
        let json = #"{"id":1,"title":"X","duration":10,"preview":"https://cdn/p.mp3","readable":false,"artist":{"id":2,"name":"A"}}"#
        let (p, _) = provider(["track/1": (200, json)])
        let t = try await p.track(id: "1")
        XCTAssertFalse(t.isPlayable)
    }

    func testMalformedItemsAreDroppedNotFatal() async throws {
        let (p, _) = provider(["search?": (200, #"{"data":[{"title":"no id"},\#(trackJSON)]}"#)])
        let r = try await p.search("x", scopes: [.tracks], limit: 5)
        XCTAssertEqual(r.tracks.count, 1)
    }

    func testAPIErrorBodyOn200() async {
        let (p, _) = provider(["track/9": (200, #"{"error":{"type":"Exception","message":"Quota limit exceeded","code":4}}"#)])
        do { _ = try await p.track(id: "9"); XCTFail() }
        catch { XCTAssertEqual(error as? ProviderError, .api("Quota limit exceeded")) }
    }

    func testDataExceptionMapsToNotFound() async {
        let (p, _) = provider(["track/9": (200, #"{"error":{"type":"DataException","message":"no data","code":800}}"#)])
        do { _ = try await p.track(id: "9"); XCTFail() }
        catch { XCTAssertEqual(error as? ProviderError, .notFound) }
    }

    func testHTTPErrorStatus() async {
        let (p, _) = provider(["track/9": (503, "")])
        do { _ = try await p.track(id: "9"); XCTFail() }
        catch { XCTAssertEqual(error as? ProviderError, .http(503)) }
    }

    func testAlbumTracksInheritAlbumAndArtwork() async throws {
        let album = #"{"id":302127,"title":"Discovery","cover_xl":"https://img/c.jpg","release_date":"2001-03-07","nb_tracks":1,"record_type":"album","artist":{"id":27,"name":"Daft Punk"},"tracks":{"data":[{"id":1,"title":"One More Time","duration":320,"preview":"https://cdn/1.mp3","track_position":1}]}}"#
        let (p, _) = provider(["album/302127": (200, album)])
        let d = try await p.album(id: "302127")
        XCTAssertEqual(d.album.releaseYear, "2001")
        XCTAssertEqual(d.album.kind, .album)
        XCTAssertEqual(d.tracks.first?.artistName, "Daft Punk")
        XCTAssertEqual(d.tracks.first?.artworkURL?.absoluteString, "https://img/c.jpg")
        XCTAssertEqual(d.tracks.first?.albumID, "302127")
    }

    func testArtistPageSurvivesFailingEnrichments() async throws {
        let (p, _) = provider(["artist/27": (200, #"{"id":27,"name":"Daft Punk","nb_fan":1000}"#),
                               "artist/27/top": (500, "")])
        let d = try await p.artist(id: "27")
        XCTAssertEqual(d.artist.name, "Daft Punk")
        XCTAssertEqual(d.artist.fanCount, 1000)
        XCTAssertTrue(d.topTracks.isEmpty)
    }

    func testChartsAndGenres() async throws {
        let (p, _) = provider([
            "chart/0": (200, #"{"tracks":{"data":[\#(trackJSON)]},"albums":{"data":[]},"artists":{"data":[{"id":1,"name":"A"}]},"playlists":{"data":[{"id":5,"title":"Hits","nb_tracks":50}]}}"#),
            "genre": (200, #"{"data":[{"id":0,"name":"All"},{"id":132,"name":"Pop"}]}"#)])
        let c = try await p.charts(genreID: nil)
        XCTAssertEqual(c.tracks.count, 1); XCTAssertEqual(c.playlists.first?.title, "Hits")
        let g = try await p.genres()
        XCTAssertEqual(g.map(\.name), ["Pop"]) // "All" filtered out
    }

    func testUnsupportedFeatureThrowsInsteadOfFaking() async {
        struct Bare: MusicProvider {
            let id: ProviderID = "bare"; let displayName = "Bare"
            let capabilities: ProviderCapabilities = []; let limitationsSummary = ""
        }
        do { _ = try await Bare().album(id: "1"); XCTFail() }
        catch { XCTAssertEqual(error as? ProviderError, .unsupported("Albums")) }
    }

    func testRegistryResolveRefreshesStaleTracks() async throws {
        let reg = ProviderRegistry([StubProvider()])
        var stale = makeTrack(7, provider: "stub"); stale.resolvedAt = Date(timeIntervalSinceNow: -3600)
        let fresh = try await reg.resolve(stale)
        XCTAssertGreaterThan(fresh.resolvedAt ?? .distantPast, stale.resolvedAt!)
    }

    func testRegistryResolveKeepsFreshTracks() async throws {
        let reg = ProviderRegistry([StubProvider()])
        let t = makeTrack(7, provider: "stub")
        let r = try await reg.resolve(t)
        XCTAssertEqual(r.resolvedAt, t.resolvedAt)
    }
}
