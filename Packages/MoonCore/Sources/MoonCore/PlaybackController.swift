import Foundation
import Observation

public enum AudioBackendEvent: Sendable {
    case ready(duration: TimeInterval)
    case progress(TimeInterval)
    case finished
    case failed(String)
    case buffering(Bool)
    /// A player with controls of its own (YouTube's) was paused or resumed there.
    case playingChanged(Bool)
}

/// Thin wrapper over the real audio stack (AVPlayer in the app, a mock in tests).
@MainActor
public protocol AudioBackend: AnyObject {
    var onEvent: ((AudioBackendEvent) -> Void)? { get set }
    func load(url: URL, startAt: TimeInterval)
    func play()
    func pause()
    func seek(to time: TimeInterval)
    func stop()
}

public struct NowPlayingState: Sendable {
    public var track: Track
    public var elapsed: TimeInterval
    public var duration: TimeInterval
    public var isPlaying: Bool
}

/// Receives state for Lock Screen / Control Center. Implemented in the app.
@MainActor
public protocol NowPlayingSink: AnyObject {
    func update(_ state: NowPlayingState?)
}

public enum PlaybackState: Equatable, Sendable {
    case idle, loading, playing, paused
    case failed(String)
}

public struct PlaybackSnapshot: Codable, Sendable {
    public var queue: PlayQueue
    public var position: TimeInterval
    public init(queue: PlayQueue, position: TimeInterval) { self.queue = queue; self.position = position }
}

public enum InterruptionEvent: Sendable { case began, ended(shouldResume: Bool) }

@MainActor @Observable
public final class PlaybackController {
    public private(set) var queue = PlayQueue()
    public private(set) var state: PlaybackState = .idle
    public private(set) var currentTime: TimeInterval = 0
    public private(set) var duration: TimeInterval = 0
    public private(set) var isBuffering = false
    /// Set when the last track(s) couldn't be played; cleared on next successful start.
    public private(set) var lastError: String?

    public var current: Track? { queue.current }
    public var isPlaying: Bool { state == .playing }
    public var repeatMode: RepeatMode { queue.repeatMode }
    public var isShuffled: Bool { queue.isShuffled }
    public var progress: Double { duration > 0 ? min(max(currentTime / duration, 0), 1) : 0 }

    @ObservationIgnored private let backend: AudioBackend
    @ObservationIgnored private let resolver: TrackResolving
    @ObservationIgnored public weak var nowPlaying: NowPlayingSink?
    /// Called when a track begins playing (for history/stats).
    @ObservationIgnored public var onTrackStarted: ((Track) -> Void)?
    /// Called whenever the queue/current track changes (for persistence).
    @ObservationIgnored public var onQueueChanged: (() -> Void)?

    /// How long a track may stay in `.loading` (with playback wanted) before it is reported as failed
    /// instead of showing a spinner forever. Retry is one tap on play.
    @ObservationIgnored public var loadTimeout: TimeInterval = 20
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var watchdog: Task<Void, Never>?
    @ObservationIgnored private var pendingSeek: TimeInterval = 0
    @ObservationIgnored private var resumeAfterInterruption = false
    @ObservationIgnored private var wantsToPlay = false
    @ObservationIgnored private var consecutiveFailures = 0
    /// False after `restore` / end-of-queue: the backend has nothing loaded yet.
    @ObservationIgnored private var backendLoaded = false

    public init(backend: AudioBackend, resolver: TrackResolving) {
        self.backend = backend
        self.resolver = resolver
        backend.onEvent = { [weak self] e in self?.handle(e) }
    }

    // MARK: Transport

    public func play(tracks: [Track], startAt: Int = 0, shuffle: Bool = false) {
        queue.set(tracks: tracks, startAt: startAt, shuffle: shuffle)
        consecutiveFailures = 0
        startCurrent(autoplay: true)
    }

    public func play(track: Track) { play(tracks: [track]) }

    public func togglePlayPause() {
        switch state {
        case .playing: pause()
        case .paused: resume()
        case .idle: if current != nil { startCurrent(autoplay: true) }
        case .failed: if current != nil { startCurrent(autoplay: true) }
        case .loading:
            // The spinner gives no hint of the current intent, so a second tap (double-tap on Play, or on
            // Retry) must never silently cancel playback. Tapping while loading only ever asks to play.
            resume()
        }
    }

    public func resume() {
        guard current != nil else { return }
        if state == .loading {
            if !wantsToPlay { wantsToPlay = true; if backendLoaded { backend.play() } }
            return
        }
        guard state == .paused else { if state == .idle || isFailed { startCurrent(autoplay: true) }; return }
        guard backendLoaded else { startCurrent(autoplay: true); return }
        wantsToPlay = true
        backend.play()
        state = .playing
        publishNowPlaying()
    }

    public func pause() {
        wantsToPlay = false
        guard state == .playing || state == .loading else { return }
        backend.pause()
        if state == .playing { state = .paused }
        publishNowPlaying()
    }

    public func next() {
        guard queue.advance(userInitiated: true) != nil else { stopAtEnd(); return }
        consecutiveFailures = 0
        startCurrent(autoplay: true)
    }

    public func previous() {
        if currentTime > 3 { seek(to: 0); return }
        guard queue.retreat() != nil else { return }
        startCurrent(autoplay: true)
    }

    public func seek(to time: TimeInterval) {
        let t = max(0, duration > 0 ? min(time, duration) : time)
        currentTime = t
        pendingSeek = t
        if backendLoaded, state == .playing || state == .paused { backend.seek(to: t) }
        publishNowPlaying()
    }

    public func skip(by seconds: TimeInterval) { seek(to: currentTime + seconds) }

    public func stop() {
        loadTask?.cancel()
        backend.stop()
        backendLoaded = false
        wantsToPlay = false
        state = .idle
        currentTime = 0
        publishNowPlaying()
    }

    // MARK: Queue editing

    public func toggleShuffle() { queue.setShuffle(!queue.isShuffled); onQueueChanged?() }
    public func cycleRepeat() { queue.repeatMode = queue.repeatMode.next; onQueueChanged?() }
    public func playNext(_ track: Track) {
        let wasEmpty = queue.isEmpty
        queue.playNext(track)
        if wasEmpty { startCurrent(autoplay: true) } else { onQueueChanged?() }
    }
    public func addToQueue(_ track: Track) {
        let wasEmpty = queue.isEmpty
        queue.append(track)
        if wasEmpty { startCurrent(autoplay: true) } else { onQueueChanged?() }
    }
    public func removeFromQueue(orderIndex: Int) { if queue.remove(orderIndex: orderIndex) { onQueueChanged?() } }
    public func moveUpNext(from: Int, to: Int) { queue.moveUpNext(from: from, to: to); onQueueChanged?() }
    public func clearUpNext() { queue.clearUpNext(); onQueueChanged?() }
    public func jump(toOrderIndex i: Int) {
        guard queue.jump(toOrderIndex: i) != nil else { return }
        consecutiveFailures = 0
        startCurrent(autoplay: true)
    }

    // MARK: System events

    public func handleInterruption(_ event: InterruptionEvent) {
        switch event {
        case .began:
            resumeAfterInterruption = (state == .playing) || (state == .loading && wantsToPlay)
            if state == .playing { backend.pause(); state = .paused }
            wantsToPlay = false
            publishNowPlaying()
        case .ended(let shouldResume):
            defer { resumeAfterInterruption = false }
            if shouldResume && resumeAfterInterruption { resume() }
        }
    }

    /// Headphones unplugged / Bluetooth route lost: pause rather than blasting from the speaker.
    public func handleOldDeviceUnavailable() { if state == .playing { pause() } }

    // MARK: Persistence

    public func snapshot() -> PlaybackSnapshot? {
        guard !queue.isEmpty else { return nil }
        return PlaybackSnapshot(queue: queue, position: currentTime)
    }

    /// Restores a previous session paused at its saved position (never auto-plays).
    public func restore(_ snap: PlaybackSnapshot) {
        guard !snap.queue.isEmpty, !snap.queue.order.contains(where: \.isRetired) else { return }
        queue = snap.queue
        pendingSeek = snap.position
        currentTime = snap.position
        backendLoaded = false
        state = .paused
        wantsToPlay = false
        duration = current?.duration ?? 0
        publishNowPlaying()
    }

    // MARK: Internals

    private var isFailed: Bool { if case .failed = state { return true }; return false }

    private func startCurrent(autoplay: Bool) {
        loadTask?.cancel()
        watchdog?.cancel()
        guard let track = queue.current else { stopAtEnd(); return }
        state = .loading
        backendLoaded = false
        currentTime = pendingSeek
        duration = track.duration
        wantsToPlay = autoplay
        onQueueChanged?()
        publishNowPlaying()
        let seekTo = pendingSeek
        pendingSeek = 0
        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let resolved = try await self.resolver.resolve(track)
                try Task.checkCancellation()
                guard resolved.isPlayable, let url = resolved.streamURL else { throw ProviderError.trackUnavailable }
                self.didResolve(resolved, url: url, startAt: seekTo)
            } catch is CancellationError {
                return
            } catch {
                self.didFail(track: track, message: error.localizedDescription)
            }
        }
    }

    private func didResolve(_ track: Track, url: URL, startAt: TimeInterval) {
        guard queue.current?.id == track.id else { return }
        backend.load(url: LocalFileLocator.resolve(url), startAt: startAt)
        // Express play intent right away: AVPlayer only starts preparing a remote item once it is asked to play
        // (observed on the iOS 26 simulator, where the item otherwise stays in `unknown` forever).
        if wantsToPlay { backend.play() }
        backendLoaded = true
        if track.duration > 0 { duration = track.duration }
        armWatchdog(for: track.id)
    }

    private func armWatchdog(for id: String) {
        watchdog?.cancel()
        let seconds = loadTimeout
        watchdog = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled, let self, self.state == .loading, self.queue.current?.id == id else { return }
            let message = "Playback timed out. Check your connection and tap play to retry."
            self.backend.pause()
            self.backendLoaded = false
            self.lastError = message
            self.state = .failed(message)
            self.wantsToPlay = false
            self.publishNowPlaying()
        }
    }

    private func didFail(track: Track, message: String) {
        guard queue.current?.id == track.id else { return }
        lastError = "\(track.title): \(message)"
        consecutiveFailures += 1
        // Skip unplayable tracks, but don't spin forever if everything fails (e.g. offline).
        if consecutiveFailures < min(queue.order.count, 5), queue.advance(userInitiated: true) != nil {
            startCurrent(autoplay: wantsToPlay)
        } else {
            state = .failed(message)
            wantsToPlay = false
            publishNowPlaying()
        }
    }

    private func stopAtEnd() {
        watchdog?.cancel()
        backend.stop()
        backendLoaded = false
        wantsToPlay = false
        state = queue.isEmpty ? .idle : .paused
        currentTime = 0
        pendingSeek = 0
        publishNowPlaying()
    }

    private func handle(_ event: AudioBackendEvent) {
        switch event {
        case .ready(let d):
            watchdog?.cancel()
            // A late "ready" after the timeout is still a usable item: keep it so Play resumes without reloading.
            backendLoaded = true
            if d > 0 && duration == 0 { duration = d }
            state = wantsToPlay ? .playing : .paused
            if pendingSeek > 0 { backend.seek(to: pendingSeek); pendingSeek = 0 }
            if wantsToPlay { backend.play() }
            consecutiveFailures = 0
            lastError = nil
            isBuffering = false
            if wantsToPlay, let t = current { onTrackStarted?(t) }
            publishNowPlaying()
        case .progress(let t):
            if (state == .playing || state == .paused), t != currentTime { currentTime = t }
        case .buffering(let b):
            isBuffering = b
        case .playingChanged(let playing):
            guard state == (playing ? .paused : .playing) else { return }
            wantsToPlay = playing
            state = playing ? .playing : .paused
            publishNowPlaying()
        case .finished:
            if queue.advance(userInitiated: false) != nil {
                startCurrent(autoplay: true)
            } else {
                stopAtEnd()
            }
        case .failed(let message):
            if let t = current { didFail(track: t, message: message) }
        }
    }

    private func publishNowPlaying() {
        guard let nowPlaying else { return }
        if let t = current, state != .idle {
            nowPlaying.update(NowPlayingState(track: t, elapsed: currentTime, duration: duration, isPlaying: state == .playing))
        } else {
            nowPlaying.update(nil)
        }
    }
}
