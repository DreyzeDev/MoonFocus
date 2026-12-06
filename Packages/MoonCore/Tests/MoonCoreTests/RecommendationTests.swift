import XCTest
@testable import MoonCore

final class RecommendationTests: XCTestCase {
    func testSeedsWeightLikesOverPlays() {
        let a = makeTrack(1, artist: "A", artistID: "1"), b = makeTrack(2, artist: "B", artistID: "2")
        let seeds = RecommendationService.seedArtists(liked: [b], history: [a, a].map { HistoryEntry(track: $0) }, limit: 2)
        XCTAssertEqual(seeds.map(\.name), ["B", "A"]) // like = 3, two plays = 2
    }

    func testSeedsIgnoreTracksWithoutArtistID() {
        XCTAssertTrue(RecommendationService.seedArtists(liked: [makeTrack(1)], history: [], limit: 3).isEmpty)
    }

    func testMixBuiltFromTopAndRelatedWithoutDuplicates() async {
        var p = StubProvider(); p.id = .deezer
        p.tops = ["1": (1...3).map { makeTrack($0) }, "9": [makeTrack(3), makeTrack(10)]]
        p.related = ["1": [Artist(provider: .deezer, remoteID: "9", name: "R")]]
        let svc = RecommendationService(registry: ProviderRegistry([p]))
        let seed = makeTrack(1, artist: "Seed", artistID: "1")
        let mixes = await svc.personalMixes(liked: [seed], history: [])
        XCTAssertEqual(mixes.count, 1)
        let ids = mixes[0].tracks.map(\.remoteID)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertTrue(ids.contains("10"))
        XCTAssertEqual(mixes[0].title, "Seed Mix")
    }

    func testNoHistoryMeansNoMixes() async {
        let svc = RecommendationService(registry: ProviderRegistry([StubProvider()]))
        let mixes = await svc.personalMixes(liked: [], history: [])
        XCTAssertTrue(mixes.isEmpty)
    }
}
