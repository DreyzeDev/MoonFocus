import MoonCore
import SwiftUI
import WebKit

/// Plays a YouTube song in YouTube's own embedded player, which `YouTubeDock` keeps on screen.
@MainActor
final class YouTubeBackend: NSObject, AudioBackend, WKScriptMessageHandler {
    var onEvent: ((AudioBackendEvent) -> Void)?

    private var videoID: String?
    private var wantsPlay = false
    private var isReady = false

    private(set) lazy var webView: WKWebView = {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        configuration.userContentController.add(WeakHandler(target: self), name: "moonfocus")
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.isOpaque = false
        view.backgroundColor = .black
        view.scrollView.isScrollEnabled = false
        return view
    }()

    func load(url: URL, startAt: TimeInterval) {
        let id = url.lastPathComponent
        guard YouTubeLookup.isVideoID(id) else { onEvent?(.failed("This video can't be played.")); return }
        AudioSessionManager.activateIfNeeded()
        videoID = id
        isReady = false
        wantsPlay = true
        // YouTube refuses embeds that arrive without a referring page, so the page has the app's own address.
        webView.loadHTMLString(Self.page(id: id, startAt: Int(startAt)), baseURL: URL(string: "https://moonfocus.moonfacet.com"))
    }

    func play() { wantsPlay = true; run("player.playVideo()") }
    func pause() { wantsPlay = false; run("player.pauseVideo()") }
    func seek(to time: TimeInterval) { run("player.seekTo(\(max(0, time)), true)") }

    func stop() {
        guard videoID != nil else { return }
        videoID = nil
        isReady = false
        wantsPlay = false
        webView.loadHTMLString("", baseURL: nil)
    }

    /// Before the player is ready only the intent is kept; it is applied when it answers.
    private func run(_ script: String) {
        guard isReady else { return }
        webView.evaluateJavaScript(script, completionHandler: nil)
    }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        // Messages carry the video they are about, so a late one from the previous song is ignored.
        guard let body = message.body as? [String: Any], let id = body["id"] as? String, id == videoID,
              let type = body["type"] as? String else { return }
        let value = (body["value"] as? NSNumber)?.doubleValue ?? 0
        switch type {
        case "ready":
            isReady = true
            run(wantsPlay ? "player.playVideo()" : "player.pauseVideo()")
            onEvent?(.ready(duration: value))
        case "time": onEvent?(.progress(value))
        case "state": stateChanged(Int(value))
        case "error": onEvent?(.failed("YouTube can't play this video here."))
        default: break
        }
    }

    /// YouTube's player states: 0 ended, 1 playing, 2 paused, 3 buffering.
    private func stateChanged(_ state: Int) {
        switch state {
        case 0: onEvent?(.finished)
        case 1: onEvent?(.buffering(false)); onEvent?(.playingChanged(true))
        case 2: onEvent?(.playingChanged(false))
        case 3: onEvent?(.buffering(true))
        default: break
        }
    }

    private static func page(id: String, startAt: Int) -> String {
        """
        <!doctype html><meta name="viewport" content="width=device-width,initial-scale=1">
        <style>html,body{margin:0;height:100%;background:#000}#player{width:100%;height:100%}</style>
        <div id="player"></div>
        <script>
        let player
        const send = (type, value) => webkit.messageHandlers.moonfocus.postMessage({ id: '\(id)', type, value })
        function onYouTubeIframeAPIReady() {
          player = new YT.Player('player', {
            width: '100%', height: '100%', videoId: '\(id)',
            playerVars: { playsinline: 1, autoplay: 1, rel: 0, start: \(startAt), origin: location.origin },
            events: {
              onReady: () => {
                send('ready', player.getDuration())
                setInterval(() => { if (player.getPlayerState() === 1) send('time', player.getCurrentTime()) }, 250)
              },
              onStateChange: (event) => send('state', event.data),
              onError: (event) => send('error', event.data)
            }
          })
        }
        </script>
        <script src="https://www.youtube.com/iframe_api"></script>
        """
    }
}

/// The web view keeps its message handlers alive, so the backend is held weakly.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: YouTubeBackend?
    init(target: YouTubeBackend) { self.target = target }

    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(controller, didReceive: message)
    }
}

/// Sends each song to the audio player or to YouTube's player, and listens only to the one in use.
@MainActor
final class RoutingBackend: AudioBackend {
    var onEvent: ((AudioBackendEvent) -> Void)?

    private let audio: AudioBackend
    private let video: AudioBackend
    private var active: AudioBackend

    init(audio: AudioBackend, video: AudioBackend) {
        self.audio = audio
        self.video = video
        active = audio
        audio.onEvent = { [weak self] event in
            guard let self, self.active === self.audio else { return }
            self.onEvent?(event)
        }
        video.onEvent = { [weak self] event in
            guard let self, self.active === self.video else { return }
            self.onEvent?(event)
        }
    }

    func load(url: URL, startAt: TimeInterval) {
        let isVideo = url.scheme == YouTubeVideo.scheme
        (isVideo ? audio : video).stop()
        active = isVideo ? video : audio
        active.load(url: url, startAt: startAt)
    }

    func play() { active.play() }
    func pause() { active.pause() }
    func seek(to time: TimeInterval) { active.seek(to: time) }
    func stop() { active.stop() }
}

/// YouTube's player stays visible while its song is current, as YouTube's terms require: in place of the
/// cover in the full player, otherwise in a corner. YouTube asks for at least 200 x 200 points.
struct YouTubeDock: View {
    @Environment(AppModel.self) private var app
    private static let corner = CGSize(width: 220, height: 200)
    /// Clear of the mini player, the tab bar and the home indicator.
    private static let bottomClearance: CGFloat = 170

    var body: some View {
        GeometryReader { screen in
            let origin = screen.frame(in: .global).origin
            let slot = app.isPlayerPresented ? app.videoSlot : nil
            let frame = slot?.offsetBy(dx: -origin.x, dy: -origin.y) ?? CGRect(
                x: screen.size.width - Self.corner.width - Spacing.l,
                y: screen.size.height - Self.corner.height - Self.bottomClearance,
                width: Self.corner.width, height: Self.corner.height)
            WebViewHost(webView: app.youtubePlayer.webView)
                .frame(width: frame.width, height: frame.height)
                .clipShape(RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
                .shadow(color: .black.opacity(0.4), radius: 14, y: 8)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("youtubeDock")
                .position(x: frame.midX, y: frame.midY)
        }
        .ignoresSafeArea()
    }
}

private struct WebViewHost: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        attach(to: container)
        return container
    }

    func updateUIView(_ container: UIView, context: Context) {
        if webView.superview !== container { attach(to: container) }
    }

    private func attach(to container: UIView) {
        webView.frame = container.bounds
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        container.addSubview(webView)
    }
}
