import AVFoundation
import MediaPlayer
import MoonCore
import UIKit

/// Audio session, interruptions, route changes, Lock Screen metadata and remote commands.
@MainActor
final class SystemAudio: NowPlayingSink {
    private weak var controller: PlaybackController?
    private var observers: [NSObjectProtocol] = []
    private var artworkURL: URL?
    private var artwork: MPMediaItemArtwork?
    private var artworkTask: Task<Void, Never>?
    private var sessionIsActive = false

    func attach(to controller: PlaybackController) {
        self.controller = controller
        controller.nowPlaying = self
        configureSession()
        observeNotifications()
        configureRemoteCommands()
    }

    private func configureSession() {
        let session = AVAudioSession.sharedInstance()
        do {
            // Only the category is set at launch. The session is activated when playback actually starts,
            // so merely opening the app does not interrupt music playing from another app.
            try session.setCategory(.playback, mode: .default, policy: .longFormAudio, options: [])
        } catch {
            // Falls back to the default category; playback still works in the foreground.
            print("Audio session setup failed: \(error)")
        }
    }

    private func activateSessionIfNeeded() {
        guard !sessionIsActive else { return }
        do { try AVAudioSession.sharedInstance().setActive(true); sessionIsActive = true }
        catch { print("Audio session activation failed: \(error)") }
    }

    private func observeNotifications() {
        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let typeValue = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let optionValue = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            MainActor.assumeIsolated { self?.handleInterruption(typeValue, optionValue) }
        })
        observers.append(nc.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            // The audio daemon restarted: every session setting is lost and must be re-applied.
            MainActor.assumeIsolated {
                self?.sessionIsActive = false
                self?.configureSession()
                self?.activateSessionIfNeeded()
            }
        })
        observers.append(nc.addObserver(forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main) { [weak self] note in
            let reasonValue = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            MainActor.assumeIsolated {
                if let reasonValue, AVAudioSession.RouteChangeReason(rawValue: reasonValue) == .oldDeviceUnavailable {
                    self?.controller?.handleOldDeviceUnavailable()
                }
            }
        })
    }

    private func handleInterruption(_ typeValue: UInt?, _ optionValue: UInt?) {
        guard let typeValue, let type = AVAudioSession.InterruptionType(rawValue: typeValue) else { return }
        switch type {
        case .began:
            sessionIsActive = false
            controller?.handleInterruption(.began)
        case .ended:
            let options = AVAudioSession.InterruptionOptions(rawValue: optionValue ?? 0)
            if options.contains(.shouldResume) { sessionIsActive = false; activateSessionIfNeeded() }
            controller?.handleInterruption(.ended(shouldResume: options.contains(.shouldResume)))
        @unknown default: break
        }
    }

    private func configureRemoteCommands() {
        let c = MPRemoteCommandCenter.shared()
        c.playCommand.addTarget(handler: handler { $0.resume() })
        c.pauseCommand.addTarget(handler: handler { $0.pause() })
        c.togglePlayPauseCommand.addTarget(handler: handler { $0.togglePlayPause() })
        c.nextTrackCommand.addTarget(handler: handler { $0.next() })
        c.previousTrackCommand.addTarget(handler: handler { $0.previous() })
        c.skipForwardCommand.preferredIntervals = [15]
        c.skipBackwardCommand.preferredIntervals = [15]
        c.skipForwardCommand.addTarget(handler: handler { $0.skip(by: 15) })
        c.skipBackwardCommand.addTarget(handler: handler { $0.skip(by: -15) })
        c.changePlaybackPositionCommand.addTarget { [weak self] event in
            guard let e = event as? MPChangePlaybackPositionCommandEvent, let self else { return .commandFailed }
            return MainActor.assumeIsolated { self.perform { $0.seek(to: e.positionTime) } }
        }
    }

    private func handler(_ action: @escaping (PlaybackController) -> Void) -> (MPRemoteCommandEvent) -> MPRemoteCommandHandlerStatus {
        { [weak self] _ in
            guard let self else { return .commandFailed }
            // Remote command handlers are delivered on the main thread.
            return MainActor.assumeIsolated { self.perform(action) }
        }
    }

    private func perform(_ action: (PlaybackController) -> Void) -> MPRemoteCommandHandlerStatus {
        guard let controller else { return .commandFailed }
        action(controller)
        return .success
    }

    // MARK: NowPlayingSink

    func update(_ state: NowPlayingState?) {
        let center = MPNowPlayingInfoCenter.default()
        guard let state else {
            center.nowPlayingInfo = nil
            center.playbackState = .stopped
            return
        }
        if state.isPlaying { activateSessionIfNeeded() }
        var info: [String: Any] = [
            MPMediaItemPropertyTitle: state.track.title,
            MPMediaItemPropertyArtist: state.track.artistName,
            MPMediaItemPropertyPlaybackDuration: state.duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime: state.elapsed,
            MPNowPlayingInfoPropertyPlaybackRate: state.isPlaying ? 1.0 : 0.0,
            MPNowPlayingInfoPropertyDefaultPlaybackRate: 1.0
        ]
        if let album = state.track.albumTitle { info[MPMediaItemPropertyAlbumTitle] = album }
        if state.track.artworkURL == artworkURL, let artwork { info[MPMediaItemPropertyArtwork] = artwork }
        center.nowPlayingInfo = info
        center.playbackState = state.isPlaying ? .playing : .paused
        loadArtworkIfNeeded(for: state.track)
    }

    private func loadArtworkIfNeeded(for track: Track) {
        guard track.artworkURL != artworkURL else { return }
        artworkURL = track.artworkURL
        artwork = nil
        artworkTask?.cancel()
        guard let url = track.artworkURL else { return }
        artworkTask = Task { [weak self] in
            guard let image = await ImageLoader.shared.image(for: url, maxPixel: 600), !Task.isCancelled else { return }
            guard let self, self.artworkURL == url else { return }
            let art = MPMediaItemArtwork(boundsSize: image.size) { _ in image }
            self.artwork = art
            var info = MPNowPlayingInfoCenter.default().nowPlayingInfo ?? [:]
            info[MPMediaItemPropertyArtwork] = art
            MPNowPlayingInfoCenter.default().nowPlayingInfo = info
        }
    }
}
