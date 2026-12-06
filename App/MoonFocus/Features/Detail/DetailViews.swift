import MoonCore
import SwiftUI

/// Shared layout: big artwork, title block, Play/Shuffle, then rows.
struct TrackListScreen<Extra: View>: View {
    @Environment(AppModel.self) private var app
    let title: String
    var subtitle: String?
    var detail: String?
    var artworkURL: URL?
    let tracks: [Track]
    var numbered = false
    let extra: Extra

    init(title: String, subtitle: String? = nil, detail: String? = nil, artworkURL: URL?, tracks: [Track],
         numbered: Bool = false, @ViewBuilder extra: () -> Extra) {
        self.title = title; self.subtitle = subtitle; self.detail = detail; self.artworkURL = artworkURL
        self.tracks = tracks; self.numbered = numbered; self.extra = extra()
    }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Spacing.l) {
                ArtworkView(url: artworkURL, cornerRadius: Radius.l, pixelSize: 300)
                    .frame(width: 260, height: 260)
                    .shadow(color: app.palette.primary.opacity(0.4), radius: 30, y: 16)
                    .frame(maxWidth: .infinity).padding(.top, Spacing.m)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(AppFont.largeTitle).foregroundStyle(Theme.textPrimary).accessibilityAddTraits(.isHeader)
                    if let subtitle { Text(subtitle).font(AppFont.headline).foregroundStyle(Color.accentColor) }
                    if let detail { Text(detail).font(AppFont.caption).foregroundStyle(Theme.textSecondary) }
                }
                .padding(.horizontal, Spacing.page)
                extra
                PlayShuffleButtons(tracks: tracks)
                if tracks.isEmpty {
                    EmptyStateView(symbol: "music.note.list", title: "No tracks", message: "This collection has no playable tracks.")
                } else {
                    VStack(spacing: Spacing.s) {
                        ForEach(Array(tracks.enumerated()), id: \.offset) { i, t in
                            TrackRow(track: t, list: tracks, showArtwork: !numbered, index: numbered ? (t.trackNumber ?? i + 1) : nil)
                        }
                    }
                    .padding(.horizontal, Spacing.page)
                }
                if tracks.contains(where: { $0.rights == .preview }) { PreviewNotice().padding(.horizontal, Spacing.page) }
            }
            .padding(.bottom, Spacing.xl)
        }
        .navigationBarTitleDisplayMode(.inline)
        .scrollIndicators(.hidden)
    }
}

extension TrackListScreen where Extra == EmptyView {
    init(title: String, subtitle: String? = nil, detail: String? = nil, artworkURL: URL?, tracks: [Track], numbered: Bool = false) {
        self.init(title: title, subtitle: subtitle, detail: detail, artworkURL: artworkURL, tracks: tracks, numbered: numbered) { EmptyView() }
    }
}

/// Honest labelling: shown wherever catalogue tracks are only previews.
struct PreviewNotice: View {
    var body: some View {
        Label("Catalogue tracks play as 30-second previews. Full-length streaming isn't available through this music source.",
              systemImage: "info.circle")
            .font(AppFont.caption).foregroundStyle(Theme.textTertiary)
    }
}

struct AlbumView: View {
    @Environment(AppModel.self) private var app
    let album: Album
    @State private var state: LoadState<AlbumDetail> = .idle

    var body: some View {
        Group {
            switch state {
            case .idle, .loading: ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let m): ErrorStateView(message: m) { Task { await load() } }
            case .loaded(let d):
                TrackListScreen(title: d.album.title, subtitle: d.album.artistName,
                                detail: [d.album.releaseYear, "\(d.tracks.count) tracks", Format.longDuration(d.tracks.reduce(0) { $0 + $1.duration })]
                                    .compactMap { $0 }.joined(separator: " · "),
                                artworkURL: d.album.artworkURL, tracks: d.tracks, numbered: true) {
                    HStack {
                        if let aid = d.album.artistID {
                            NavigationLink(value: Route.artist(Artist(provider: d.album.provider, remoteID: aid, name: d.album.artistName))) {
                                Label("Artist", systemImage: "person.fill")
                            }.buttonStyle(PrimaryButtonStyle(filled: false))
                        }
                        Button { app.library.toggleSaved(d.album); Haptics.success() } label: {
                            Label(app.library.isSaved(d.album) ? "Saved" : "Save Album", systemImage: app.library.isSaved(d.album) ? "checkmark" : "plus")
                        }.buttonStyle(PrimaryButtonStyle(filled: false))
                    }
                    .padding(.horizontal, Spacing.page)
                }
            }
        }
        .background(Theme.background)
        .task { if state.value == nil { await load() } }
    }

    private func load() async {
        state = .loading
        guard let p = app.registry.provider(album.provider) else { state = .failed("This music source isn't available."); return }
        do { state = .loaded(try await p.album(id: album.remoteID)) }
        catch is CancellationError { return }
        catch { state = .failed(error.localizedDescription) }
    }
}

struct ProviderPlaylistView: View {
    @Environment(AppModel.self) private var app
    let playlist: ProviderPlaylist
    @State private var state: LoadState<PlaylistDetail> = .idle

    var body: some View {
        Group {
            switch state {
            case .idle, .loading: ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            case .failed(let m): ErrorStateView(message: m) { Task { await load() } }
            case .loaded(let d):
                TrackListScreen(title: d.playlist.title, subtitle: d.playlist.creatorName,
                                detail: d.playlist.details ?? "\(d.tracks.count) tracks",
                                artworkURL: d.playlist.artworkURL, tracks: d.tracks) {
                    Button {
                        let created = app.library.createPlaylist(name: d.playlist.title, details: d.playlist.details ?? "", tracks: d.tracks)
                        app.showToast("Saved “\(created.name)” to your playlists")
                    } label: { Label("Save to My Playlists", systemImage: "square.and.arrow.down") }
                        .buttonStyle(PrimaryButtonStyle(filled: false)).padding(.horizontal, Spacing.page)
                }
            }
        }
        .background(Theme.background)
        .task { if state.value == nil { await load() } }
    }

    private func load() async {
        state = .loading
        guard let p = app.registry.provider(playlist.provider) else { state = .failed("This music source isn't available."); return }
        do { state = .loaded(try await p.playlist(id: playlist.remoteID)) }
        catch is CancellationError { return }
        catch { state = .failed(error.localizedDescription) }
    }
}

struct ArtistView: View {
    @Environment(AppModel.self) private var app
    let artist: Artist
    @State private var state: LoadState<ArtistDetail> = .idle

    var body: some View {
        ScrollView {
            switch state {
            case .idle, .loading: ProgressView().frame(maxWidth: .infinity, minHeight: 300)
            case .failed(let m): ErrorStateView(message: m) { Task { await load() } }
            case .loaded(let d): content(d)
            }
        }
        .scrollIndicators(.hidden)
        .background(Theme.background)
        .navigationBarTitleDisplayMode(.inline)
        .task { if state.value == nil { await load() } }
    }

    private func content(_ d: ArtistDetail) -> some View {
        LazyVStack(alignment: .leading, spacing: Spacing.xl) {
            VStack(spacing: Spacing.m) {
                ArtworkView(url: d.artist.imageURL, pixelSize: 260, isCircle: true).frame(width: 200, height: 200)
                    .shadow(color: app.palette.primary.opacity(0.4), radius: 24, y: 12)
                Text(d.artist.name).font(AppFont.largeTitle).foregroundStyle(Theme.textPrimary).multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                if let fans = d.artist.fanCount { Text("\(Format.compact(fans)) fans").font(AppFont.subhead).foregroundStyle(Theme.textSecondary) }
                HStack {
                    Button { app.library.toggleFollow(d.artist); Haptics.success() } label: {
                        Label(app.library.isFollowing(d.artist) ? "Following" : "Follow", systemImage: app.library.isFollowing(d.artist) ? "checkmark" : "plus")
                    }.buttonStyle(PrimaryButtonStyle(filled: !app.library.isFollowing(d.artist)))
                    Button { app.play(d.topTracks) } label: { Label("Play", systemImage: "play.fill") }
                        .buttonStyle(PrimaryButtonStyle(filled: false)).disabled(d.topTracks.filter(\.isPlayable).isEmpty)
                }
            }
            .frame(maxWidth: .infinity)

            if !d.topTracks.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.m) {
                    SectionHeader(title: "Popular")
                    VStack(spacing: Spacing.s) {
                        ForEach(Array(d.topTracks.prefix(10).enumerated()), id: \.element.id) { i, t in
                            TrackRow(track: t, list: d.topTracks, index: i + 1)
                        }
                    }.padding(.horizontal, Spacing.page)
                }
            }
            albumShelf("Albums", d.albums.filter { $0.kind == .album || $0.kind == .unknown })
            albumShelf("Singles & EPs", d.albums.filter { $0.kind == .single || $0.kind == .ep })
            albumShelf("Compilations", d.albums.filter { $0.kind == .compilation })

            if !d.related.isEmpty {
                VStack(alignment: .leading, spacing: Spacing.m) {
                    SectionHeader(title: "Fans also like")
                    HorizontalShelf {
                        ForEach(d.related) { a in
                            NavigationLink(value: Route.artist(a)) { MediaCard(title: a.name, artworkURL: a.imageURL, width: 112, isCircle: true) }
                                .buttonStyle(PressableStyle(scale: 0.96))
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: Spacing.s) {
                SectionHeader(title: "About")
                Text("This music source doesn't provide artist biographies.").font(AppFont.subhead).foregroundStyle(Theme.textSecondary)
                    .padding(.horizontal, Spacing.page)
            }
            if d.topTracks.contains(where: { $0.rights == .preview }) { PreviewNotice().padding(.horizontal, Spacing.page) }
        }
        .padding(.vertical, Spacing.l)
    }

    @ViewBuilder private func albumShelf(_ title: String, _ albums: [Album]) -> some View {
        if !albums.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.m) {
                SectionHeader(title: title)
                HorizontalShelf {
                    ForEach(albums) { a in
                        NavigationLink(value: Route.album(a)) { MediaCard(title: a.title, subtitle: a.releaseYear, artworkURL: a.artworkURL, width: 140) }
                            .buttonStyle(PressableStyle(scale: 0.96))
                            .accessibilityIdentifier("albumCard")
                    }
                }
            }
        }
    }

    private func load() async {
        state = .loading
        guard let p = app.registry.provider(artist.provider) else { state = .failed("This music source isn't available."); return }
        do { state = .loaded(try await p.artist(id: artist.remoteID)) }
        catch is CancellationError { return }
        catch { state = .failed(error.localizedDescription) }
    }
}

struct GenreView: View {
    @Environment(AppModel.self) private var app
    let genre: Genre
    @State private var state: LoadState<Charts> = .idle

    var body: some View {
        ScrollView {
            LoadStateView(state: state, retry: { Task { await load() } }) { c in
                LazyVStack(alignment: .leading, spacing: Spacing.xl) {
                    VStack(alignment: .leading, spacing: Spacing.m) {
                        PlayShuffleButtons(tracks: c.tracks)
                        VStack(spacing: Spacing.s) {
                            ForEach(Array(c.tracks.prefix(25).enumerated()), id: \.element.id) { i, t in TrackRow(track: t, list: c.tracks, index: i + 1) }
                        }.padding(.horizontal, Spacing.page)
                    }
                    if !c.artists.isEmpty {
                        VStack(alignment: .leading, spacing: Spacing.m) {
                            SectionHeader(title: "Artists")
                            HorizontalShelf {
                                ForEach(c.artists) { a in
                                    NavigationLink(value: Route.artist(a)) { MediaCard(title: a.name, artworkURL: a.imageURL, width: 112, isCircle: true) }
                                        .buttonStyle(PressableStyle(scale: 0.96))
                                }
                            }
                        }
                    }
                    if !c.albums.isEmpty {
                        VStack(alignment: .leading, spacing: Spacing.m) {
                            SectionHeader(title: "Albums")
                            HorizontalShelf {
                                ForEach(c.albums) { a in
                                    NavigationLink(value: Route.album(a)) { MediaCard(title: a.title, subtitle: a.artistName, artworkURL: a.artworkURL, width: 140) }
                                        .buttonStyle(PressableStyle(scale: 0.96))
                                }
                            }
                        }
                    }
                }
            }
            .padding(.vertical, Spacing.l)
        }
        .scrollIndicators(.hidden)
        .background(Theme.background)
        .navigationTitle(genre.name)
        .navigationBarTitleDisplayMode(.large)
        .task { if state.value == nil { await load() } }
    }

    private func load() async {
        state = .loading
        guard let p = app.registry.provider(genre.provider) else { state = .failed("This music source isn't available."); return }
        do { state = .loaded(try await p.charts(genreID: genre.id)) }
        catch is CancellationError { return }
        catch { state = .failed(error.localizedDescription) }
    }
}
