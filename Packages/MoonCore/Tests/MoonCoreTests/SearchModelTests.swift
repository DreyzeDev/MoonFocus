import XCTest
@testable import MoonCore

@MainActor
final class SearchModelTests: XCTestCase {
    private func model(debounce: UInt64 = 10, _ fn: @escaping SearchFunction) -> SearchModel {
        SearchModel(store: MemoryStore(), debounceMilliseconds: debounce, search: fn)
    }

    func testEmptyQueryIsIdle() {
        let m = model { _, _, _ in SearchResults() }
        m.updateQuery("   ")
        XCTAssertEqual(m.state, .idle)
    }

    func testLoadsResults() async {
        let m = model { q, _, _ in SearchResults(tracks: [makeTrack(1)]) }
        m.updateQuery("abc")
        XCTAssertEqual(m.state, .loading)
        let ok = await waitUntil { if case .loaded = m.state { return true }; return false }
        XCTAssertTrue(ok)
    }

    func testOnlyLatestQueryWins() async {
        let m = model(debounce: 30) { q, _, _ in
            SearchResults(tracks: [makeTrack(q == "ab" ? 2 : 1)])
        }
        m.updateQuery("a"); m.updateQuery("ab")
        _ = await waitUntil { if case .loaded = m.state { return true }; return false }
        try? await Task.sleep(nanoseconds: 100_000_000)
        guard case .loaded(let r) = m.state else { return XCTFail() }
        XCTAssertEqual(r.tracks.first?.remoteID, "2")
    }

    func testErrorState() async {
        let m = model { _, _, _ in throw ProviderError.http(500) }
        m.updateQuery("x")
        _ = await waitUntil { if case .failed = m.state { return true }; return false }
        if case .failed(let msg) = m.state { XCTAssertTrue(msg.contains("500")) } else { XCTFail() }
    }

    func testClearingQueryCancelsInFlight() async {
        let m = model(debounce: 50) { _, _, _ in SearchResults(tracks: [makeTrack(1)]) }
        m.updateQuery("abc"); m.updateQuery("")
        try? await Task.sleep(nanoseconds: 150_000_000)
        XCTAssertEqual(m.state, .idle)
    }

    func testRecentsDedupeOrderAndPersist() {
        let store = MemoryStore()
        let m = SearchModel(store: store) { _, _, _ in SearchResults() }
        m.commit("daft punk"); m.commit("Radiohead"); m.commit("DAFT PUNK")
        XCTAssertEqual(m.recents, ["DAFT PUNK", "Radiohead"])
        let again = SearchModel(store: store) { _, _, _ in SearchResults() }
        XCTAssertEqual(again.recents, ["DAFT PUNK", "Radiohead"])
        XCTAssertEqual(again.suggestions(for: "rad"), ["Radiohead"])
        again.clearRecents()
        XCTAssertTrue(again.recents.isEmpty)
    }

    func testRecentsAreCapped() {
        let m = model { _, _, _ in SearchResults() }
        for i in 0..<30 { m.commit("q\(i)") }
        XCTAssertEqual(m.recents.count, SearchModel.maxRecents)
        XCTAssertEqual(m.recents.first, "q29")
    }

    func testRegistryMergesAndToleratesPartialFailure() async throws {
        var ok = StubProvider(); ok.id = "ok"; ok.searchResult = .success(SearchResults(tracks: [makeTrack(1)]))
        var bad = StubProvider(); bad.id = "bad"; bad.searchResult = .failure(.http(500))
        let reg = ProviderRegistry([ok, bad])
        let r = try await reg.search("x", scopes: [.tracks], limit: 5)
        XCTAssertEqual(r.tracks.count, 1)
    }

    func testRegistryThrowsWhenAllFail() async {
        var bad = StubProvider(); bad.searchResult = .failure(.http(500))
        let reg = ProviderRegistry([bad])
        do { _ = try await reg.search("x", scopes: [.tracks], limit: 5); XCTFail() }
        catch { XCTAssertEqual(error as? ProviderError, .http(500)) }
    }

    func testRegistryWithoutSearchProvidersThrowsUnsupported() async {
        let reg = ProviderRegistry()
        do { _ = try await reg.search("x", scopes: [.tracks], limit: 5); XCTFail() }
        catch { XCTAssertEqual(error as? ProviderError, .unsupported("Search")) }
    }
}
