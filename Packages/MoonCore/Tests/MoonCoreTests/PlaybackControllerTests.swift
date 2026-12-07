import XCTest
@testable import MoonCore

@MainActor
final class PlaybackControllerTests: XCTestCase {
    var backend: MockBackend!
    var controller: PlaybackController!

    override func setUp() async throws {
        backend = MockBackend()
        controller = PlaybackController(backend: backend, resolver: PassthroughResolver())
    }

    private func start(_ n: Int = 3) async {
        controller.play(tracks: (1...n).map { makeTrack($0) })
        _ = await waitUntil { !self.backend.loaded.isEmpty }
        backend.emit(.ready(duration: 30))
    }

    func testPlayLoadsStreamAndStartsPlaying() async {
        await start()
        XCTAssertEqual(backend.loaded.first?.absoluteString, "https://audio/1.mp3")
        XCTAssertTrue(backend.isPlaying)
        XCTAssertEqual(controller.state, .playing)
    }

    func testPauseAndResume() async {
        await start()
        controller.pause()
        XCTAssertFalse(backend.isPlaying)
        XCTAssertEqual(controller.state, .paused)
        controller.resume()
        XCTAssertTrue(backend.isPlaying)
        XCTAssertEqual(controller.state, .playing)
    }

    func testPausingInThePlayersOwnControlsIsReflected() async {
        await start()
        backend.emit(.playingChanged(false))
        XCTAssertEqual(controller.state, .paused)
        backend.emit(.playingChanged(true))
        XCTAssertEqual(controller.state, .playing)
    }

    func testTrackFinishAdvancesToNext() async {
        await start()
        backend.emit(.finished)
        _ = await waitUntil { self.backend.loaded.count == 2 }
        XCTAssertEqual(controller.current?.remoteID, "2")
    }

    func testFinishingLastTrackStopsPlayback() async {
        await start(1)
        backend.emit(.finished)
        XCTAssertNotEqual(controller.state, .playing)
        XCTAssertFalse(backend.isPlaying)
    }

    func testPreviousRestartsWhenPastThreeSeconds() async {
        await start()
        controller.next()
        _ = await waitUntil { self.backend.loaded.count == 2 }
        backend.emit(.ready(duration: 30))
        backend.emit(.progress(10))
        controller.previous()
        XCTAssertEqual(controller.current?.remoteID, "2")
        XCTAssertEqual(backend.seeks.last, 0)
    }

    func testPreviousGoesBackWhenNearStart() async {
        await start()
        controller.next()
        _ = await waitUntil { self.backend.loaded.count == 2 }
        backend.emit(.ready(duration: 30))
        controller.previous()
        XCTAssertEqual(controller.current?.remoteID, "1")
    }

    func testInterruptionPausesAndResumesWhenSystemAllows() async {
        await start()
        controller.handleInterruption(.began)
        XCTAssertEqual(controller.state, .paused)
        controller.handleInterruption(.ended(shouldResume: true))
        XCTAssertEqual(controller.state, .playing)
    }

    func testInterruptionDoesNotResumeWithoutShouldResume() async {
        await start()
        controller.handleInterruption(.began)
        controller.handleInterruption(.ended(shouldResume: false))
        XCTAssertEqual(controller.state, .paused)
    }

    func testInterruptionWhilePausedDoesNotAutoPlay() async {
        await start()
        controller.pause()
        controller.handleInterruption(.began)
        controller.handleInterruption(.ended(shouldResume: true))
        XCTAssertEqual(controller.state, .paused)
    }

    func testHeadphonesUnplugPauses() async {
        await start()
        controller.handleOldDeviceUnavailable()
        XCTAssertEqual(controller.state, .paused)
    }

    func testUnplayableTracksAreSkipped() async {
        let tracks = [makeTrack(1, rights: .unavailable), makeTrack(2)]
        controller.play(tracks: tracks)
        _ = await waitUntil { !self.backend.loaded.isEmpty }
        XCTAssertEqual(controller.current?.remoteID, "2")
        XCTAssertNotNil(controller.lastError)
    }

    func testAllTracksFailingEndsInFailedStateWithoutLooping() async {
        let c = PlaybackController(backend: backend, resolver: FailingResolver(failing: ["audius:1", "audius:2", "audius:3"]))
        c.play(tracks: (1...3).map { makeTrack($0) })
        let failed = await waitUntil { if case .failed = c.state { return true }; return false }
        XCTAssertTrue(failed)
        XCTAssertTrue(backend.loaded.isEmpty)
    }

    func testBackendErrorSurfaces() async {
        await start(1)
        backend.emit(.failed("boom"))
        if case .failed(let m) = controller.state { XCTAssertEqual(m, "boom") } else { XCTFail("expected failed state") }
    }

    func testRestoreIsPausedAndResumeLoadsAtSavedPosition() async {
        var q = PlayQueue(); q.set(tracks: (1...3).map { makeTrack($0) }, startAt: 1)
        controller.restore(PlaybackSnapshot(queue: q, position: 12))
        XCTAssertEqual(controller.state, .paused)
        XCTAssertTrue(backend.loaded.isEmpty)
        controller.resume()
        _ = await waitUntil { !self.backend.loaded.isEmpty }
        XCTAssertEqual(backend.loaded.first?.absoluteString, "https://audio/2.mp3")
        XCTAssertEqual(backend.seeks.first, 12)
    }

    func testSnapshotRoundTrip() async {
        await start()
        backend.emit(.progress(7))
        let snap = controller.snapshot()
        XCTAssertEqual(snap?.position, 7)
        XCTAssertEqual(snap?.queue.current?.remoteID, "1")
    }

    func testStartedCallbackFiresOncePerTrack() async {
        var started: [String] = []
        controller.onTrackStarted = { started.append($0.id) }
        await start()
        XCTAssertEqual(started, ["audius:1"])
    }

    func testNowPlayingReceivesState() async {
        let np = MockNowPlaying()
        controller.nowPlaying = np
        await start()
        XCTAssertEqual(np.last?.track.remoteID, "1")
        XCTAssertEqual(np.last?.isPlaying, true)
        controller.pause()
        XCTAssertEqual(np.last?.isPlaying, false)
    }

    func testRepeatOneReplaysTrackOnFinish() async {
        controller.play(tracks: [makeTrack(1), makeTrack(2)])
        _ = await waitUntil { !self.backend.loaded.isEmpty }
        backend.emit(.ready(duration: 30))
        controller.cycleRepeat(); controller.cycleRepeat() // off -> all -> one
        XCTAssertEqual(controller.repeatMode, .one)
        backend.emit(.finished)
        _ = await waitUntil { self.backend.loaded.count == 2 }
        XCTAssertEqual(controller.current?.remoteID, "1")
    }

    func testStuckLoadBecomesFailedInsteadOfSpinningForever() async {
        controller.loadTimeout = 0.2
        controller.play(tracks: [makeTrack(1)])
        _ = await waitUntil { !self.backend.loaded.isEmpty }
        XCTAssertEqual(controller.state, .loading)
        _ = await waitUntil { if case .failed = self.controller.state { return true }; return false }
        guard case .failed = controller.state else { return XCTFail("expected failed, got \(controller.state)") }
        XCTAssertNotNil(controller.lastError)
        XCTAssertFalse(backend.isPlaying)
        // Tapping play retries by loading the track again.
        controller.togglePlayPause()
        _ = await waitUntil { self.backend.loaded.count == 2 }
        XCTAssertEqual(backend.loaded.count, 2)
    }

    func testReadyBeforeTimeoutCancelsTheWatchdog() async {
        controller.loadTimeout = 0.3
        await start(1)
        try? await Task.sleep(nanoseconds: 500_000_000)
        XCTAssertEqual(controller.state, .playing)
    }

    func testDoubleTapOnPlayWhileLoadingDoesNotCancelPlayback() async {
        controller.play(tracks: [makeTrack(1)])
        _ = await waitUntil { !self.backend.loaded.isEmpty }
        controller.togglePlayPause(); controller.togglePlayPause()
        backend.emit(.ready(duration: 30))
        XCTAssertEqual(controller.state, .playing)
        XCTAssertTrue(backend.isPlaying)
    }

    func testPlayTappedWhileLoadingAfterPauseResumesIntent() async {
        controller.play(tracks: [makeTrack(1)])
        _ = await waitUntil { !self.backend.loaded.isEmpty }
        controller.pause()
        controller.togglePlayPause()
        XCTAssertTrue(backend.isPlaying)
        backend.emit(.ready(duration: 30))
        XCTAssertEqual(controller.state, .playing)
    }

    func testTimeoutAlsoCoversALoadStartedPaused() async {
        controller.loadTimeout = 0.2
        controller.play(tracks: [makeTrack(1)])
        _ = await waitUntil { !self.backend.loaded.isEmpty }
        controller.pause()
        _ = await waitUntil { if case .failed = self.controller.state { return true }; return false }
        guard case .failed = controller.state else { return XCTFail("still \(controller.state)") }
    }

    func testLateReadyAfterTimeoutIsKeptAndPlayDoesNotReload() async {
        controller.loadTimeout = 0.2
        controller.play(tracks: [makeTrack(1)])
        _ = await waitUntil { !self.backend.loaded.isEmpty }
        _ = await waitUntil { if case .failed = self.controller.state { return true }; return false }
        backend.emit(.ready(duration: 30))
        XCTAssertEqual(controller.state, .paused)
        controller.togglePlayPause()
        XCTAssertEqual(controller.state, .playing)
        XCTAssertEqual(backend.loaded.count, 1)
    }

    func testNetworkLossDuringPlaybackOfLastTrackShowsRetryAndRetryReloads() async {
        await start(1)
        backend.emit(.failed("The Internet connection appears to be offline."))
        guard case .failed = controller.state else { return XCTFail("expected failed, got \(controller.state)") }
        controller.togglePlayPause()
        XCTAssertEqual(controller.state, .loading)
        _ = await waitUntil { self.backend.loaded.count == 2 }
        backend.emit(.ready(duration: 30))
        XCTAssertEqual(controller.state, .playing)
    }

    func testUnavailableSourceFailsCleanlyAndCanBeRetried() async {
        let c = PlaybackController(backend: backend, resolver: FailingResolver(failing: ["audius:1"]))
        c.play(tracks: [makeTrack(1)])
        _ = await waitUntil { if case .failed = c.state { return true }; return false }
        guard case .failed = c.state else { return XCTFail("expected failed, got \(c.state)") }
        XCTAssertTrue(backend.loaded.isEmpty)
        c.togglePlayPause()
        _ = await waitUntil { if case .failed = c.state { return true }; return false }
        guard case .failed = c.state else { return XCTFail("retry should end failed again, got \(c.state)") }
    }
}

@MainActor
final class PlaybackRefreshAndEdgeTests: XCTestCase {
    func testStaleStreamURLIsReplacedByResolvedURLBeforeLoading() async {
        let backend = MockBackend()
        let c = PlaybackController(backend: backend, resolver: RefreshingResolver())
        var stale = makeTrack(1); stale.resolvedAt = Date(timeIntervalSinceNow: -3600)
        c.play(tracks: [stale])
        _ = await waitUntil { !backend.loaded.isEmpty }
        XCTAssertEqual(backend.loaded.first?.absoluteString, "https://audio/fresh-1.mp3")
    }

    func testNextAtEndOfQueueStopsInsteadOfCrashing() async {
        let backend = MockBackend()
        let c = PlaybackController(backend: backend, resolver: PassthroughResolver())
        c.play(tracks: [makeTrack(1)])
        _ = await waitUntil { !backend.loaded.isEmpty }
        backend.emit(.ready(duration: 30))
        c.next()
        XCTAssertFalse(c.isPlaying)
        XCTAssertEqual(c.current?.remoteID, "1")
    }

    func testPlayEmptyListIsHarmless() {
        let c = PlaybackController(backend: MockBackend(), resolver: PassthroughResolver())
        c.play(tracks: [])
        XCTAssertNil(c.current)
        XCTAssertEqual(c.state, .idle)
    }

    func testSeekIsClampedToDuration() async {
        let backend = MockBackend()
        let c = PlaybackController(backend: backend, resolver: PassthroughResolver())
        c.play(tracks: [makeTrack(1, duration: 100)])
        _ = await waitUntil { !backend.loaded.isEmpty }
        backend.emit(.ready(duration: 100))
        c.seek(to: 9999)
        XCTAssertEqual(c.currentTime, 100)
        c.seek(to: -5)
        XCTAssertEqual(c.currentTime, 0)
    }

    func testShuffleToggleKeepsCurrentTrackPlaying() async {
        let backend = MockBackend()
        let c = PlaybackController(backend: backend, resolver: PassthroughResolver())
        c.play(tracks: (1...6).map { makeTrack($0) }, startAt: 2)
        _ = await waitUntil { !backend.loaded.isEmpty }
        c.toggleShuffle()
        XCTAssertTrue(c.isShuffled)
        XCTAssertEqual(c.current?.remoteID, "3")
        c.toggleShuffle()
        XCTAssertEqual(c.current?.remoteID, "3")
        XCTAssertEqual(c.queue.order.map(\.remoteID), ["1", "2", "3", "4", "5", "6"])
    }
}
