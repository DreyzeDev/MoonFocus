import MoonCore
import SwiftUI

@MainActor @Observable
final class HomeModel {
    var charts: LoadState<Charts> = .idle
    var releases: LoadState<[Album]> = .idle
    var mixes: [Mix] = []
    /// Trending full-length uploads; empty if that source is unreachable.
    var fullSongs: [Track] = []
    /// Genre entry points for the first-launch screen (real provider genres; empty if unavailable).
    var genres: [Genre] = []
    private var loadedSeedSignature = ""

    func load(app: AppModel, force: Bool = false) async {
        guard let provider = app.provider(with: .charts) else {
            charts = .failed("No music source with a catalogue is configured."); return
        }
        if charts.value == nil || force { charts = .loading }
        if releases.value == nil || force { releases = .loading }
        async let c = Self.fetch { try await provider.charts(genreID: nil) }
        async let r = Self.fetch { try await provider.newReleases() }
        async let g = Self.fetch { try await (app.provider(with: .genres) ?? provider).genres() }
        async let f = Self.fetch { try await app.registry.provider(.audius)?.charts(genreID: nil).tracks ?? [] }
        let (cr, rr, gr, fr) = await (c, r, g, f)
        fullSongs = fr.mapSuccess { $0 } ?? fullSongs
        genres = gr.mapSuccess { Array($0.prefix(14)) } ?? genres
        charts = cr.mapSuccess { LoadState<Charts>.loaded($0) } ?? .failed(Self.message(cr))
        releases = rr.mapSuccess { LoadState<[Album]>.loaded($0) } ?? .failed(Self.message(rr))
        await loadMixes(app: app)
    }

    func loadMixes(app: AppModel) async {
        let sig = RecommendationService.seedArtists(liked: app.library.likedTracks, history: app.library.history, limit: 3)
            .map(\.artistID).joined(separator: ",")
        guard sig != loadedSeedSignature else { return }
        loadedSeedSignature = sig
        mixes = await app.recommendations.personalMixes(liked: app.library.likedTracks, history: app.library.history)
    }

    private static func fetch<T>(_ work: @escaping () async throws -> T) async -> Result<T, Error> {
        do { return .success(try await work()) } catch { return .failure(error) }
    }
    private static func message<T>(_ r: Result<T, Error>) -> String {
        if case .failure(let e) = r { return (e as? LocalizedError)?.errorDescription ?? e.localizedDescription }
        return ""
    }
}

extension Result {
    func mapSuccess<T>(_ f: (Success) -> T) -> T? { if case .success(let v) = self { return f(v) }; return nil }
}

struct HomeView: View {
    @Environment(AppModel.self) private var app
    @State private var model = HomeModel()

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Spacing.xl) {
                header
                welcome
                continueListening
                localFiles
                recentlyPlayed
                mixes
                fullSongsSection
                chartSections
            }
            .padding(.vertical, Spacing.l)
        }
        .scrollIndicators(.hidden)
        .background(alignment: .top) { HomeBackdrop() }
        .navigationBarHidden(true)
        .task { await model.load(app: app) }
        .refreshable { await model.load(app: app, force: true) }
    }

    // MARK: Sections

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(Format.greeting()).font(AppFont.largeTitle).foregroundStyle(Theme.textPrimary)
                Text(app.settings.username).font(AppFont.subhead).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            NavigationLink(value: Route.settings) {
                Image(systemName: "gearshape").font(.title3).foregroundStyle(Theme.textSecondary)
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .accessibilityLabel("Settings")
        }
        .padding(.horizontal, Spacing.page)
    }

    @ViewBuilder private var continueListening: some View {
        if let track = app.playback.current {
            VStack(alignment: .leading, spacing: Spacing.m) {
                SectionHeader(title: "Continue listening")
                Button { app.isPlayerPresented = true } label: {
                    HStack(spacing: Spacing.l) {
                        ArtworkView(url: track.artworkURL, cornerRadius: Radius.m, pixelSize: 72).frame(width: 72, height: 72)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(track.title).font(AppFont.headline).foregroundStyle(Theme.textPrimary).lineLimit(2)
                            Text(track.artistName).font(AppFont.subhead).foregroundStyle(Theme.textSecondary).lineLimit(1)
                            ContinueProgress()
                        }
                        Image(systemName: "chevron.up").foregroundStyle(Theme.textSecondary)
                    }
                    .padding(Spacing.m)
                    .cardSurface(radius: Radius.l)
                    .padding(.horizontal, Spacing.page)
                }
                .buttonStyle(PressableStyle(scale: 0.98))
                .accessibilityLabel("Continue listening: \(track.title) by \(track.artistName)")
            }
        }
    }

    @ViewBuilder private var recentlyPlayed: some View {
        let recents = app.library.recentTracks(limit: 12)
        if !recents.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.m) {
                SectionHeader(title: "Recently played")
                HorizontalShelf {
                    ForEach(recents) { t in
                        Button { app.play(t, in: recents) } label: {
                            MediaCard(title: t.title, subtitle: t.artistName, artworkURL: t.artworkURL, width: 132)
                        }
                        .buttonStyle(PressableStyle(scale: 0.96))
                        .contextMenu { TrackActions(track: t) }
                    }
                }
            }
        }
    }

    @ViewBuilder private var mixes: some View {
        if !model.mixes.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.m) {
                SectionHeader(title: "Made for you")
                HorizontalShelf {
                    ForEach(model.mixes) { mix in
                        NavigationLink(value: Route.mix(mix)) {
                            MediaCard(title: mix.title, subtitle: "\(mix.tracks.count) tracks", artworkURL: mix.artworkURL, width: 168)
                        }
                        .buttonStyle(PressableStyle(scale: 0.96))
                    }
                }
            }
        }
    }

    private var isFirstRun: Bool {
        app.library.history.isEmpty && app.library.likedTracks.isEmpty && app.playback.current == nil
    }

    /// First-launch entry points. Everything shown comes from the provider (charts, genres);
    /// nothing is invented, and the 30-second-preview limit is stated up front.
    @ViewBuilder private var welcome: some View {
        if isFirstRun {
            VStack(alignment: .leading, spacing: Spacing.l) {
                VStack(alignment: .leading, spacing: Spacing.m) {
                    Text("Start listening").font(AppFont.title).foregroundStyle(Theme.textPrimary)
                    Text("Play full songs from independent artists on Audius, or pick a genre. Chart hits from Deezer play as 30-second previews; files you import play in full.")
                        .font(AppFont.subhead).foregroundStyle(Theme.textSecondary)
                    VStack(alignment: .leading, spacing: Spacing.m) {
                        // Full-length songs first; chart previews only if that source is unreachable.
                        if let tracks = model.fullSongs.isEmpty ? model.charts.value?.tracks : model.fullSongs, !tracks.isEmpty {
                            HStack(spacing: Spacing.m) {
                                Button { app.play(Array(tracks.prefix(25))) } label: {
                                    Label("Play", systemImage: "play.fill").frame(maxWidth: .infinity)
                                }
                                .buttonStyle(PrimaryButtonStyle())
                                .accessibilityIdentifier("welcomePlay")
                                .accessibilityLabel("Play top tracks")
                                Button { app.play(Array(tracks.prefix(25)), shuffle: true) } label: {
                                    Label("Shuffle", systemImage: "shuffle").frame(maxWidth: .infinity)
                                }
                                .buttonStyle(PrimaryButtonStyle(filled: false))
                            }
                        } else if model.charts.isLoading {
                            ProgressView().frame(maxWidth: .infinity).padding(.vertical, 12)
                        }
                        Button { app.selectedTab = .library } label: {
                            Label("Import your own files", systemImage: "folder.badge.plus").font(AppFont.subhead)
                        }
                        .buttonStyle(.plain).foregroundStyle(Theme.textSecondary)
                    }
                }
                .foregroundStyle(Theme.textPrimary)
                .padding(Spacing.l)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardSurface(radius: Radius.xl)
                .padding(.horizontal, Spacing.page)

                if !model.genres.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.m) {
                        SectionHeader(title: "Genres")
                        HorizontalShelf {
                            ForEach(model.genres) { g in
                                NavigationLink(value: Route.genre(g)) {
                                    Text(g.name).font(AppFont.subhead.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                                        .padding(.horizontal, Spacing.l).padding(.vertical, 12)
                                        .background(Theme.surfaceRaised, in: Capsule())
                                }
                                .buttonStyle(PressableStyle(scale: 0.96))
                            }
                        }
                    }
                }
                Text("Mixes made from your favourite artists appear here after you play or like a few tracks.")
                    .font(AppFont.caption).foregroundStyle(Theme.textTertiary).padding(.horizontal, Spacing.page)
            }
        }
    }

    @ViewBuilder private var chartSections: some View {
        LoadStateView(state: model.charts, retry: { Task { await model.load(app: app, force: true) } }) { charts in
            VStack(alignment: .leading, spacing: Spacing.xl) {
                if !charts.tracks.isEmpty { trending(charts.tracks) }
                if !charts.artists.isEmpty { popularArtists(charts.artists) }
                if let releases = model.releases.value, !releases.isEmpty { newReleases(releases) }
                if !charts.playlists.isEmpty { featuredPlaylists(charts.playlists) }
                if !charts.albums.isEmpty { recommendedAlbums(charts.albums) }
                discoverCard
            }
        }
    }

    @ViewBuilder private var fullSongsSection: some View {
        if !model.fullSongs.isEmpty {
            trackColumns("Full songs", subtitle: "Complete tracks, trending on Audius", model.fullSongs)
        }
    }

    private func trending(_ tracks: [Track]) -> some View {
        trackColumns("Trending now", subtitle: "Deezer charts · 30-second previews", tracks)
    }

    private func trackColumns(_ title: String, subtitle: String, _ tracks: [Track]) -> some View {
        let top = Array(tracks.prefix(15))
        let columns = stride(from: 0, to: top.count, by: 3).map { Array(top[$0..<min($0 + 3, top.count)]) }
        return VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(title: title, subtitle: subtitle)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: Spacing.l) {
                    ForEach(Array(columns.enumerated()), id: \.offset) { ci, group in
                        VStack(spacing: Spacing.s) {
                            ForEach(Array(group.enumerated()), id: \.element.id) { ri, t in
                                TrackRow(track: t, list: top, index: ci * 3 + ri + 1)
                            }
                        }
                        .frame(width: 310)
                    }
                }
                .padding(.horizontal, Spacing.page)
            }
        }
    }

    private func popularArtists(_ artists: [Artist]) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(title: "Popular artists")
            HorizontalShelf {
                ForEach(artists) { a in
                    NavigationLink(value: Route.artist(a)) {
                        MediaCard(title: a.name, subtitle: a.fanCount.map { "\(Format.compact($0)) fans" }, artworkURL: a.imageURL, width: 120, isCircle: true)
                    }
                    .buttonStyle(PressableStyle(scale: 0.96))
                }
            }
        }
    }

    private func newReleases(_ albums: [Album]) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(title: "New releases")
            HorizontalShelf {
                ForEach(albums) { a in
                    NavigationLink(value: Route.album(a)) { MediaCard(title: a.title, subtitle: a.artistName, artworkURL: a.artworkURL, width: 156) }
                        .buttonStyle(PressableStyle(scale: 0.96))
                }
            }
        }
    }

    private func featuredPlaylists(_ playlists: [ProviderPlaylist]) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(title: "Featured playlists")
            HorizontalShelf {
                ForEach(playlists) { p in
                    NavigationLink(value: Route.playlist(p)) { MediaCard(title: p.title, subtitle: p.trackCount.map { "\($0) tracks" }, artworkURL: p.artworkURL, width: 168) }
                        .buttonStyle(PressableStyle(scale: 0.96))
                }
            }
        }
    }

    private func recommendedAlbums(_ albums: [Album]) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(title: "Popular albums")
            HorizontalShelf {
                ForEach(albums) { a in
                    NavigationLink(value: Route.album(a)) { MediaCard(title: a.title, subtitle: a.artistName, artworkURL: a.artworkURL, width: 148) }
                        .buttonStyle(PressableStyle(scale: 0.96))
                }
            }
        }
    }

    private var discoverCard: some View {
        Button { app.selectedTab = .explore } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Go deeper").font(AppFont.headline).foregroundStyle(Theme.textPrimary)
                    Text("Genres, remixes, DJ mixes and rising artists in Explore.").font(AppFont.subhead).foregroundStyle(Theme.textSecondary)
                        .multilineTextAlignment(.leading)
                }
                Spacer()
                Image(systemName: "arrow.right.circle.fill").font(.title).foregroundStyle(Color.accentColor)
            }
            .padding(Spacing.l)
            .cardSurface(radius: Radius.l)
            .padding(.horizontal, Spacing.page)
        }
        .buttonStyle(PressableStyle(scale: 0.98))
    }

    @ViewBuilder private var localFiles: some View {
        let files = app.localTracks
        if !files.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.m) {
                SectionHeader(title: "Your files")
                HorizontalShelf {
                    ForEach(files.prefix(12)) { t in
                        Button { app.play(t, in: files) } label: { MediaCard(title: t.title, subtitle: t.artistName, artworkURL: t.artworkURL, width: 132) }
                            .buttonStyle(PressableStyle(scale: 0.96))
                    }
                }
            }
        }
    }
}

/// Soft glow behind the header, tinted by whatever is playing.
struct HomeBackdrop: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        // With no artwork colours to borrow, the glow comes from the theme.
        let theme = app.settings.theme
        let idle = app.palette == .neutral
        LinearGradient(colors: [(idle ? theme.glow : app.palette.primary).opacity(theme.isLight ? 0.22 : 0.45),
                                (idle ? theme.glow : app.palette.secondary).opacity(0.15), .clear], startPoint: .top, endPoint: .bottom)
            .frame(height: 360).ignoresSafeArea().allowsHitTesting(false)
            .animation(.easeInOut(duration: 0.8), value: app.palette)
            .accessibilityHidden(true)
    }
}

struct MixView: View {
    @Environment(AppModel.self) private var app
    let mix: Mix

    var body: some View {
        TrackListScreen(title: mix.title, subtitle: mix.subtitle, artworkURL: mix.artworkURL, tracks: mix.tracks)
    }
}

/// Isolated so playback-time ticks only re-render the thin progress bar, not the whole Home screen.
private struct ContinueProgress: View {
    @Environment(AppModel.self) private var app
    var body: some View { ProgressView(value: app.playback.progress).tint(app.palette.primary) }
}
