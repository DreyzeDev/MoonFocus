import MoonCore
import SwiftUI

// MARK: Navigation routes

enum Route: Hashable {
    case album(Album)
    case artist(Artist)
    case playlist(ProviderPlaylist)
    case userPlaylist(UUID)
    case genre(Genre)
    case mix(Mix)
    case settings
}

extension View {
    func appDestinations() -> some View {
        navigationDestination(for: Route.self) { route in
            Group {
                switch route {
                case .album(let a): AlbumView(album: a)
                case .artist(let a): ArtistView(artist: a)
                case .playlist(let p): ProviderPlaylistView(playlist: p)
                case .userPlaylist(let id): UserPlaylistView(playlistID: id)
                case .genre(let g): GenreView(genre: g)
                case .mix(let m): MixView(mix: m)
                case .settings: SettingsView()
                }
            }
            .themedScreen()
        }
    }

    /// Paints the theme background; navigation stacks would otherwise show the plain system one.
    func themedScreen() -> some View { modifier(ThemedScreen()) }
}

private struct ThemedScreen: ViewModifier {
    @Environment(AppModel.self) private var app

    func body(content: Content) -> some View {
        content.background(Theme.background.ignoresSafeArea())
            // A newly shown screen starts with the tab bar available.
            .onAppear { app.isTabBarHidden = false }
    }
}

// MARK: Section scaffolding

struct SectionHeader: View {
    let title: String
    var subtitle: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(AppFont.title).foregroundStyle(Theme.textPrimary).accessibilityAddTraits(.isHeader)
            if let subtitle { Text(subtitle).font(AppFont.subhead).foregroundStyle(Theme.textSecondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Spacing.page)
    }
}

/// Renders a loading skeleton, an error with retry, or the content.
struct LoadStateView<T, Content: View>: View {
    let state: LoadState<T>
    var retry: (() -> Void)?
    let content: (T) -> Content

    init(state: LoadState<T>, retry: (() -> Void)? = nil, @ViewBuilder content: @escaping (T) -> Content) {
        self.state = state; self.retry = retry; self.content = content
    }

    var body: some View {
        switch state {
        case .idle, .loading:
            ShelfSkeleton().accessibilityElement(children: .ignore).accessibilityLabel("Loading")
        case .failed(let message):
            ErrorStateView(message: message, retry: retry)
        case .loaded(let value):
            content(value)
        }
    }
}

struct ErrorStateView: View {
    let message: String
    var retry: (() -> Void)?
    var body: some View {
        VStack(spacing: Spacing.m) {
            Image(systemName: "wifi.exclamationmark").font(.largeTitle).foregroundStyle(Theme.textTertiary)
            Text(message).font(AppFont.subhead).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center)
            if let retry { Button("Try Again", action: retry).buttonStyle(PrimaryButtonStyle(filled: false)) }
        }
        .padding(Spacing.xl)
        .frame(maxWidth: .infinity)
    }
}

struct EmptyStateView: View {
    let symbol: String
    let title: String
    let message: String
    var body: some View {
        VStack(spacing: Spacing.s) {
            Image(systemName: symbol).font(.system(size: 40)).foregroundStyle(Theme.textTertiary)
            Text(title).font(AppFont.headline).foregroundStyle(Theme.textPrimary)
            Text(message).font(AppFont.subhead).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center)
        }
        .padding(Spacing.xxl)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

// MARK: Cards

struct MediaCard: View {
    let title: String
    var subtitle: String?
    let artworkURL: URL?
    var width: CGFloat = 148
    var isCircle = false

    var body: some View {
        VStack(alignment: isCircle ? .center : .leading, spacing: Spacing.s) {
            ArtworkView(url: artworkURL, cornerRadius: Radius.l, pixelSize: width, isCircle: isCircle)
                .frame(width: width, height: width)
            Text(title).font(AppFont.subhead.weight(.semibold)).foregroundStyle(Theme.textPrimary).lineLimit(1)
            if let subtitle { Text(subtitle).font(AppFont.caption).foregroundStyle(Theme.textSecondary).lineLimit(1) }
        }
        .frame(width: width, alignment: isCircle ? .center : .leading)
        .accessibilityElement(children: .combine)
    }
}

struct HorizontalShelf<Content: View>: View {
    let content: Content
    init(@ViewBuilder content: () -> Content) { self.content = content() }
    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: Spacing.l) { content }
                .padding(.horizontal, Spacing.page)
        }
    }
}

// MARK: Track row

struct TrackRow: View {
    @Environment(AppModel.self) private var app
    let track: Track
    var list: [Track] = []
    var showArtwork = true
    var index: Int?

    private var isCurrent: Bool { app.playback.current?.id == track.id }

    var body: some View {
        HStack(spacing: 0) {
            Button {
                app.play(track, in: list.isEmpty ? [track] : list)
            } label: {
                HStack(spacing: Spacing.m) {
                    if let index {
                        Text("\(index)").font(AppFont.mono).foregroundStyle(Theme.textTertiary).frame(width: 24)
                    }
                    if showArtwork { ArtworkView(url: track.artworkURL, cornerRadius: Radius.s, pixelSize: 52).frame(width: 52, height: 52) }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title).font(AppFont.body).foregroundStyle(isCurrent ? Color.accentColor : Theme.textPrimary).lineLimit(1)
                        HStack(spacing: 4) {
                            if track.isExplicit { Image(systemName: "e.square.fill").font(.caption2).foregroundStyle(Theme.textTertiary).accessibilityLabel("Explicit") }
                            Text(track.artistName).font(AppFont.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    if isCurrent && app.playback.isPlaying {
                        Image(systemName: "waveform").symbolEffect(.variableColor.iterative, isActive: true).foregroundStyle(Color.accentColor)
                    } else if !track.isPlayable {
                        Image(systemName: "nosign").foregroundStyle(Theme.textTertiary).accessibilityLabel("Not available")
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(track.title), \(track.artistName)\(track.isPlayable ? "" : ", not available")")
            .accessibilityHint("Double tap to play")
            .accessibilityIdentifier("trackRow")
            TrackMenu(track: track)
        }
        .opacity(track.isPlayable ? 1 : 0.5)
        .accessibilityAction(named: "Play next") { app.playback.playNext(track) }
        .accessibilityAction(named: "Add to queue") { app.playback.addToQueue(track) }
        .accessibilityAction(named: app.library.isLiked(track) ? "Unlike" : "Like") { app.toggleLike(track) }
    }
}

struct TrackMenu: View {
    @Environment(AppModel.self) private var app
    let track: Track

    var body: some View {
        Menu {
            TrackActions(track: track)
        } label: {
            Image(systemName: "ellipsis").font(.body.weight(.semibold)).foregroundStyle(Theme.textSecondary)
                .frame(width: 36, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel("More options for \(track.title)")
    }
}

struct TrackActions: View {
    @Environment(AppModel.self) private var app
    let track: Track

    var body: some View {
        Button { app.playback.playNext(track); app.showToast("Playing next") } label: { Label("Play Next", systemImage: "text.insert") }
        Button { app.playback.addToQueue(track); app.showToast("Added to queue") } label: { Label("Add to Queue", systemImage: "text.append") }
        Button { app.toggleLike(track) } label: {
            Label(app.library.isLiked(track) ? "Remove from Liked Songs" : "Add to Liked Songs",
                  systemImage: app.library.isLiked(track) ? "heart.slash" : "heart")
        }
        Button { app.trackToAdd = track } label: { Label("Add to Playlist…", systemImage: "plus.rectangle.on.rectangle") }
        if let url = track.shareURL { ShareLink(item: url) { Label("Share", systemImage: "square.and.arrow.up") } }
    }
}

extension Track {
    /// Only remote catalogue tracks have a shareable web page; local files have none.
    var shareURL: URL? {
        provider == .deezer ? URL(string: "https://www.deezer.com/track/\(remoteID)") : nil
    }
}

// MARK: Play / Shuffle header buttons

struct PlayShuffleButtons: View {
    @Environment(AppModel.self) private var app
    let tracks: [Track]

    var body: some View {
        HStack(spacing: Spacing.m) {
            Button { app.play(tracks) } label: { Label("Play", systemImage: "play.fill").frame(maxWidth: .infinity) }
                .buttonStyle(PrimaryButtonStyle())
            Button { app.play(tracks, startAt: Int.random(in: 0..<max(tracks.count, 1)), shuffle: true) } label: {
                Label("Shuffle", systemImage: "shuffle").frame(maxWidth: .infinity)
            }
            .buttonStyle(PrimaryButtonStyle(filled: false))
        }
        .disabled(tracks.filter(\.isPlayable).isEmpty)
        .padding(.horizontal, Spacing.page)
    }
}

// MARK: Toast

struct ToastView: View {
    let text: String
    var body: some View {
        Text(text).font(AppFont.subhead.weight(.medium)).foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 18).padding(.vertical, 10)
            .glassCapsule()
            .accessibilityAddTraits(.updatesFrequently)
    }
}

/// Placeholder with the same footprint as a shelf, so content does not push the page around when it arrives.
struct ShelfSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            RoundedRectangle(cornerRadius: 6).fill(Theme.surface).frame(width: 150, height: 22)
            HStack(spacing: Spacing.l) {
                ForEach(0..<3, id: \.self) { _ in
                    VStack(alignment: .leading, spacing: Spacing.s) {
                        RoundedRectangle(cornerRadius: Radius.l, style: .continuous).fill(Theme.surface).frame(width: 148, height: 148)
                        RoundedRectangle(cornerRadius: 5).fill(Theme.surface).frame(width: 110, height: 12)
                        RoundedRectangle(cornerRadius: 5).fill(Theme.surface).frame(width: 70, height: 10)
                    }
                }
            }
        }
        .padding(.horizontal, Spacing.page)
        .frame(maxWidth: .infinity, minHeight: 230, alignment: .topLeading)
    }
}
