import XCTest
@testable import MoonCore

@MainActor
final class LibraryStoreTests: XCTestCase {
    var store: MemoryStore!
    var lib: LibraryStore!
    override func setUp() async throws { store = MemoryStore(); lib = LibraryStore(store: store) }

    func testToggleLike() {
        let t = makeTrack(1)
        XCTAssertTrue(lib.toggleLike(t)); XCTAssertTrue(lib.isLiked(t))
        XCTAssertFalse(lib.toggleLike(t)); XCTAssertFalse(lib.isLiked(t))
    }

    func testLikesAreNewestFirstAndPersist() {
        lib.toggleLike(makeTrack(1)); lib.toggleLike(makeTrack(2))
        XCTAssertEqual(lib.likedTracks.map(\.remoteID), ["2", "1"])
        let reloaded = LibraryStore(store: store)
        XCTAssertEqual(reloaded.likedTracks.map(\.remoteID), ["2", "1"])
        XCTAssertTrue(reloaded.isLiked(makeTrack(2)))
    }

    func testPlaylistLifecycle() {
        let p = lib.createPlaylist(name: "  Road trip ")
        XCTAssertEqual(p.name, "Road trip")
        lib.renamePlaylist(p.id, to: "Night drive")
        lib.renamePlaylist(p.id, to: "   ") // ignored
        XCTAssertEqual(lib.playlist(p.id)?.name, "Night drive")
        lib.deletePlaylist(p.id)
        XCTAssertNil(lib.playlist(p.id))
    }

    func testEmptyNameFallsBack() { XCTAssertEqual(lib.createPlaylist(name: " ").name, "New Playlist") }

    func testAddRejectsDuplicatesByDefault() {
        let p = lib.createPlaylist(name: "A")
        XCTAssertTrue(lib.add(makeTrack(1), to: p.id))
        XCTAssertFalse(lib.add(makeTrack(1), to: p.id))
        XCTAssertTrue(lib.add(makeTrack(1), to: p.id, allowDuplicates: true))
        XCTAssertEqual(lib.playlist(p.id)?.tracks.count, 2)
    }

    func testBulkAddSkipsExisting() {
        let p = lib.createPlaylist(name: "A", tracks: [makeTrack(1)])
        lib.add([makeTrack(1), makeTrack(2), makeTrack(3)], to: p.id)
        XCTAssertEqual(lib.playlist(p.id)?.tracks.map(\.remoteID), ["1", "2", "3"])
    }

    func testReorderAndRemove() {
        let p = lib.createPlaylist(name: "A", tracks: (1...4).map { makeTrack($0) })
        lib.moveTrack(in: p.id, from: 0, to: 2)
        XCTAssertEqual(lib.playlist(p.id)?.tracks.map(\.remoteID), ["2", "3", "1", "4"])
        lib.removeTracks(at: [0, 3, 99], from: p.id)
        XCTAssertEqual(lib.playlist(p.id)?.tracks.map(\.remoteID), ["3", "1"])
    }

    func testAddToUnknownPlaylistFails() { XCTAssertFalse(lib.add(makeTrack(1), to: UUID())) }

    func testPlaylistsPersist() {
        let p = lib.createPlaylist(name: "Keep", tracks: [makeTrack(5)])
        lib.setDescription(p.id, "desc")
        let r = LibraryStore(store: store)
        XCTAssertEqual(r.playlist(p.id)?.details, "desc")
        XCTAssertEqual(r.playlist(p.id)?.tracks.first?.remoteID, "5")
    }

    func testSaveAlbumAndFollowArtist() {
        let a = Album(provider: .deezer, remoteID: "1", title: "A", artistName: "X")
        let ar = Artist(provider: .deezer, remoteID: "9", name: "X")
        lib.toggleSaved(a); lib.toggleFollow(ar)
        XCTAssertTrue(lib.isSaved(a)); XCTAssertTrue(lib.isFollowing(ar))
        lib.toggleSaved(a); lib.toggleFollow(ar)
        XCTAssertFalse(lib.isSaved(a)); XCTAssertFalse(lib.isFollowing(ar))
    }

    func testHistoryRecentDistinctAndPrivacySwitch() {
        lib.recordPlay(makeTrack(1)); lib.recordPlay(makeTrack(2)); lib.recordPlay(makeTrack(1))
        XCTAssertEqual(lib.recentTracks().map(\.remoteID), ["1", "2"])
        lib.recordsHistory = false
        lib.recordPlay(makeTrack(3))
        XCTAssertEqual(lib.history.count, 3)
        lib.clearHistory()
        XCTAssertTrue(lib.history.isEmpty)
    }

    func testHistoryIsCapped() {
        for i in 0..<(LibraryStore.historyLimit + 10) { lib.recordPlay(makeTrack(i)) }
        XCTAssertEqual(lib.history.count, LibraryStore.historyLimit)
    }

    func testSortAndFilter() {
        let ts = [makeTrack(1, artist: "Zed"), makeTrack(2, artist: "Abe")]
        XCTAssertEqual(LibraryStore.sorted(ts, by: .artist).map(\.artistName), ["Abe", "Zed"])
        XCTAssertEqual(LibraryStore.filtered(ts, matching: "abe").count, 1)
        XCTAssertEqual(LibraryStore.filtered(ts, matching: "").count, 2)
    }

    func testStatsTopArtistsAndPreviewTimeCap() {
        let a = makeTrack(1, artist: "A", artistID: "1"), b = makeTrack(2, artist: "B", artistID: "2")
        let h = [a, a, b].map { HistoryEntry(track: $0) }
        let s = ListeningStats.compute(from: h)
        XCTAssertEqual(s.totalPlays, 3)
        XCTAssertEqual(s.topArtists.first?.name, "A")
        XCTAssertEqual(s.totalListeningSeconds, 90) // previews count as 30s each
    }
}

@MainActor
final class LibraryPersistenceTests: XCTestCase {
    func testAlbumsFollowsAndHistorySurviveReload() {
        let store = MemoryStore()
        let lib = LibraryStore(store: store)
        let album = Album(provider: .deezer, remoteID: "1", title: "A", artistName: "X")
        let artist = Artist(provider: .deezer, remoteID: "9", name: "X")
        lib.toggleSaved(album); lib.toggleFollow(artist); lib.recordPlay(makeTrack(3))
        let again = LibraryStore(store: store)
        XCTAssertTrue(again.isSaved(album))
        XCTAssertTrue(again.isFollowing(artist))
        XCTAssertEqual(again.history.first?.track.remoteID, "3")
    }

    func testDebouncedModeCoalescesWritesUntilFlush() {
        let store = MemoryStore()
        let lib = LibraryStore(store: store, persistence: .debounced(milliseconds: 60_000))
        for i in 1...5 { lib.recordPlay(makeTrack(i)) }
        XCTAssertTrue(LibraryStore(store: store).history.isEmpty, "Nothing should be written before the debounce fires")
        lib.flush()
        XCTAssertEqual(LibraryStore(store: store).history.count, 5)
    }

    func testDebouncedModeWritesOnItsOwnAfterTheDelay() async throws {
        let store = MemoryStore()
        let lib = LibraryStore(store: store, persistence: .debounced(milliseconds: 20))
        lib.toggleLike(makeTrack(7))
        try await Task.sleep(nanoseconds: 600_000_000)
        lib.flush() // also waits for any in-flight background write
        XCTAssertEqual(LibraryStore(store: store).likedTracks.count, 1)
    }

    func testCorruptLibraryFileFallsBackToEmpty() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let store = JSONFileStore(directory: dir)
        try Data("garbage".utf8).write(to: dir.appendingPathComponent("library.json"))
        let lib = LibraryStore(store: store)
        XCTAssertTrue(lib.likedTracks.isEmpty)
        lib.toggleLike(makeTrack(1)) // still usable afterwards
        XCTAssertEqual(LibraryStore(store: store).likedTracks.count, 1)
    }

    func testRegistryResolveUnknownProviderThrows() async {
        let reg = ProviderRegistry()
        do { _ = try await reg.resolve(makeTrack(1)); XCTFail() }
        catch { XCTAssertEqual(error as? ProviderError, .trackUnavailable) }
    }
}
