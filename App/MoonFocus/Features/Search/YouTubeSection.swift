import MoonCore
import SwiftUI
import WebKit

/// Well-known songs that Audius does not carry, found on YouTube. The search runs only when asked,
/// because the daily quota is small.
struct YouTubeSection: View {
    @Environment(AppModel.self) private var app
    let query: String

    @State private var state: LoadState<[YouTubeVideo]> = .idle
    @State private var playing: YouTubeVideo?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(title: "YouTube", subtitle: "Full songs and videos in YouTube's player")
            switch state {
            case .idle:
                Button { Task { await search() } } label: {
                    Label("Search YouTube for “\(query)”", systemImage: "play.rectangle.fill")
                        .lineLimit(1).frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle(filled: false))
                .accessibilityIdentifier("youtubeSearch")
                .padding(.horizontal, Spacing.page)
            case .loading:
                ProgressView().frame(maxWidth: .infinity, minHeight: 64)
            case .failed(let text):
                note(text)
            case .loaded(let videos):
                if videos.isEmpty { note("Nothing found on YouTube.") }
                ForEach(videos) { video in
                    Button { app.playback.pause(); playing = video } label: { YouTubeRow(video: video) }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("youtubeResult")
                }
            }
        }
        .onChange(of: query) { _, _ in state = .idle }
        .sheet(item: $playing) { YouTubeSheet(video: $0) }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(AppFont.subhead).foregroundStyle(Theme.textSecondary)
            .padding(.horizontal, Spacing.page)
            .accessibilityIdentifier("youtubeMessage")
    }

    private func search() async {
        state = .loading
        let asked = query
        do {
            let videos = try await app.youtube.search(asked)
            if asked == query { state = .loaded(videos) }
        } catch {
            if asked == query { state = .failed((error as? LocalizedError)?.errorDescription ?? "YouTube search isn't available right now.") }
        }
    }
}

private struct YouTubeRow: View {
    let video: YouTubeVideo

    var body: some View {
        HStack(spacing: Spacing.m) {
            ArtworkView(url: video.thumbnailURL, cornerRadius: Radius.s, pixelSize: 160)
                .frame(width: 96, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: Radius.s, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(video.title).font(AppFont.subhead.weight(.semibold)).foregroundStyle(Theme.textPrimary).lineLimit(2)
                Text("\(video.channel) · \(Format.time(TimeInterval(video.durationSec)))")
                    .font(AppFont.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Spacing.page)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The video stays visible with YouTube's own controls, as YouTube's terms require; closing stops it.
private struct YouTubeSheet: View {
    @Environment(\.dismiss) private var dismiss
    let video: YouTubeVideo

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.l) {
            HStack {
                Spacer()
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.textPrimary)
                        .frame(width: 40, height: 40).background(Theme.surfaceRaised, in: Circle())
                }
                .accessibilityLabel("Close video")
            }
            YouTubePlayer(videoID: video.videoId)
                .aspectRatio(16 / 9, contentMode: .fit)
                .frame(minHeight: 200)
                .clipShape(RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
            Text(video.title).font(AppFont.headline).foregroundStyle(Theme.textPrimary)
            Text(video.channel).font(AppFont.subhead).foregroundStyle(Theme.textSecondary)
            Spacer(minLength: 0)
        }
        .padding(Spacing.page)
        .background(Theme.background.ignoresSafeArea())
    }
}

private struct YouTubePlayer: UIViewRepresentable {
    let videoID: String

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.allowsInlineMediaPlayback = true
        configuration.mediaTypesRequiringUserActionForPlayback = []
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.isOpaque = false
        view.backgroundColor = .black
        view.scrollView.isScrollEnabled = false
        let page = """
        <!doctype html><meta name="viewport" content="width=device-width,initial-scale=1">
        <style>html,body{margin:0;height:100%;background:#000}iframe{width:100%;height:100%;border:0}</style>
        <iframe src="https://www.youtube.com/embed/\(videoID)?playsinline=1&autoplay=1&rel=0"
          allow="autoplay; encrypted-media; fullscreen" allowfullscreen referrerpolicy="strict-origin-when-cross-origin"></iframe>
        """
        // YouTube refuses embeds that arrive without a referring page, so the page has the app's own address.
        view.loadHTMLString(page, baseURL: URL(string: "https://moonfocus.moonfacet.com"))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {}

    static func dismantleUIView(_ view: WKWebView, coordinator: ()) {
        view.loadHTMLString("", baseURL: nil)
    }
}
