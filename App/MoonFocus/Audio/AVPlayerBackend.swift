import AVFoundation
import MoonCore

/// Real streaming playback on AVPlayer. Emits events to `PlaybackController`.
@MainActor
final class AVPlayerBackend: AudioBackend {
    var onEvent: ((AudioBackendEvent) -> Void)?
    /// Short human-readable status lines (used by UI tests to explain a stuck player; never shown to users).
    var onDebug: ((String) -> Void)?

    private let player = AVPlayer()
    private var timeObserver: Any?
    private var statusObservation: NSKeyValueObservation?
    private var bufferObservation: NSKeyValueObservation?
    private var endObserver: NSObjectProtocol?
    private var failureObserver: NSObjectProtocol?
    private var startAt: TimeInterval = 0
    private var controlObservation: NSKeyValueObservation?

    init() {
        player.automaticallyWaitsToMinimizeStalling = true
        controlObservation = player.observe(\.timeControlStatus, options: [.new]) { [weak self] p, _ in
            let status = p.timeControlStatus.rawValue, reason = p.reasonForWaitingToPlay?.rawValue ?? "-"
            Task { @MainActor in self?.onDebug?("timeControl=\(status) waiting=\(reason)") }
        }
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
        onDebug?("load host=\(url.host ?? "local") file=\(url.lastPathComponent.prefix(24)) session=\(AudioSessionManager.isActive) route=\(AVAudioSession.sharedInstance().currentRoute.outputs.map { $0.portType.rawValue })")
        if ProcessInfo.processInfo.arguments.contains("-UITesting"), url.scheme?.hasPrefix("http") == true {
            // Diagnostic only: is the stream host reachable from this machine at all?
            var probe = URLRequest(url: url); probe.setValue("bytes=0-1", forHTTPHeaderField: "Range"); probe.timeoutInterval = 15
            Task { @MainActor [weak self] in
                do {
                    let (_, resp) = try await URLSession.shared.data(for: probe)
                    let http = resp as? HTTPURLResponse
                    self?.onDebug?("probe http=\(http?.statusCode ?? -1) type=\(http?.mimeType ?? "-")")
                } catch { self?.onDebug?("probe error=\((error as NSError).domain)/\((error as NSError).code)") }
            }
        }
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
        if ProcessInfo.processInfo.arguments.contains("-UITesting") {
            // Diagnostic only: what does AVFoundation think of the item a few seconds in?
            Task { @MainActor [weak self, weak item] in
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                guard let self, let item else { return }
                let ranges = item.loadedTimeRanges.count
                self.onDebug?("snap +8s item.status=\(item.status.rawValue) err=\(item.error?.localizedDescription ?? "-") rate=\(self.player.rate) tcs=\(self.player.timeControlStatus.rawValue) ranges=\(ranges) keepUp=\(item.isPlaybackLikelyToKeepUp)")
            }
        }
    }

    private func statusChanged(_ item: AVPlayerItem) {
        guard item === player.currentItem else { return }
        onDebug?("item.status=\(item.status.rawValue) error=\(item.error?.localizedDescription ?? "-")")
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
