import MoonCore
import SwiftUI

/// Any song that Audius does not carry, found on YouTube. What it finds are ordinary songs: queue, likes
/// and playlists all work. The search runs only when asked, because the daily quota is small.
struct YouTubeSection: View {
    @Environment(AppModel.self) private var app
    let query: String
    /// Changes when the keyboard's Search key is pressed.
    let submitted: Int

    @State private var state: LoadState<[Track]> = .idle

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(title: "YouTube", subtitle: "Any song, in YouTube's player")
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
            case .loaded(let tracks):
                if tracks.isEmpty { note("Nothing found on YouTube.") }
                VStack(spacing: Spacing.s) {
                    ForEach(tracks) { track in TrackRow(track: track, list: tracks, identifier: "youtubeResult") }
                }
                .padding(.horizontal, Spacing.page)
            }
        }
        .onChange(of: query) { _, _ in state = .idle }
        .onChange(of: submitted) { _, _ in Task { await search() } }
    }

    private func note(_ text: String) -> some View {
        Text(text).font(AppFont.subhead).foregroundStyle(Theme.textSecondary)
            .padding(.horizontal, Spacing.page)
            .accessibilityIdentifier("youtubeMessage")
    }

    private func search() async {
        let asked = query
        guard !asked.isEmpty, !state.isLoading else { return }
        state = .loading
        do {
            let videos = try await app.youtube.search(asked)
            if asked == query { state = .loaded(videos.map(\.track)) }
        } catch {
            if asked == query { state = .failed((error as? LocalizedError)?.errorDescription ?? "YouTube search isn't available right now.") }
        }
    }
}

/// UI tests only (`-UITestYouTube`): a fixed search answer, so playback can be tested without the quota.
struct FixedYouTubeAnswer: HTTPClient {
    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let body = #"{"videos":[{"videoId":"dQw4w9WgXcQ","title":"Rick Astley - Never Gonna Give You Up (Official Music Video)","channel":"Rick Astley","durationSec":213},{"videoId":"YQHsXMglC9A","title":"Adele - Hello (Official Music Video)","channel":"AdeleVEVO","durationSec":367}]}"#
        let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!
        return (Data(body.utf8), response)
    }
}
