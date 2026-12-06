import AVFoundation
import MoonCore

/// Real streaming playback on AVPlayer. Emits events to `PlaybackController`.
@MainActor
final class AVPlayerBackend: AudioBackend {
    var onEvent: ((AudioBackendEvent) -> Void)?

    private let player = AVPlayer()
    private var timeObserver: Any?
    private var statusObservation: NSKeyValueObservation?
    private var bufferObservation: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?
    private var failureObserver: NSObjectProtocol?
    private var startAt: TimeInterval = 0

    init() {
        player.automaticallyWaitsToMinimizeStalling = true
        let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
        timeObserver = player.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            guard time.isNumeric else { return }
            MainActor.assumeIsolated { self?.onEvent?(.progress(time.seconds)) }
        }
    }

    deinit {
        if let timeObserver { player.removeTimeObserver(timeObserver) }
    }

    func load(url: URL, startAt: TimeInterval) {
        AudioSessionManager.activateIfNeeded()
        teardownItem()
        self.startAt = startAt
        let item = AVPlayerItem(url: url)
        statusObservation = item.observe(\.status, options: [.new]) { [weak self] item, _ in
            Task { @MainActor in self?.statusChanged(item) }
        }
        bufferObservation = item.observe(\.isPlaybackBufferEmpty, options: [.new]) { [weak self] item, _ in
            let empty = item.isPlaybackBufferEmpty
            Task { @MainActor in self?.onEvent?(.buffering(empty)) }
        }
        endObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemDidPlayToEndTime, object: item, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.onEvent?(.finished) }
        }
        failureObserver = NotificationCenter.default.addObserver(forName: .AVPlayerItemFailedToPlayToEndTime, object: item, queue: .main) { [weak self] note in
            let message = (note.userInfo?[AVPlayerItemFailedToPlayToEndTimeErrorKey] as? Error)?.localizedDescription ?? "Playback stopped unexpectedly."
            Task { @MainActor in self?.onEvent?(.failed(message)) }
        }
        player.replaceCurrentItem(with: item)
    }

    private func statusChanged(_ item: AVPlayerItem) {
        guard item === player.currentItem else { return }
        switch item.status {
        case .readyToPlay:
            if startAt > 0 {
                player.seek(to: CMTime(seconds: startAt, preferredTimescale: 600))
                startAt = 0
            }
            let d = item.duration.isNumeric ? item.duration.seconds : 0
            onEvent?(.ready(duration: d.isFinite ? d : 0))
        case .failed:
            onEvent?(.failed(item.error?.localizedDescription ?? "Playback failed."))
        default: break
        }
    }

    func play() { player.play() }
    func pause() { player.pause() }

    func seek(to time: TimeInterval) {
        player.seek(to: CMTime(seconds: time, preferredTimescale: 600), toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func stop() {
        player.pause()
        teardownItem()
        player.replaceCurrentItem(with: nil)
    }

    private func teardownItem() {
        statusObservation = nil
        bufferObservation = nil
        if let endObserver { NotificationCenter.default.removeObserver(endObserver) }
        endObserver = nil
        if let failureObserver { NotificationCenter.default.removeObserver(failureObserver) }
        failureObserver = nil
    }
}
