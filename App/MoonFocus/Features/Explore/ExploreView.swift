import MoonCore
import SwiftUI

@MainActor @Observable
final class ExploreModel {
    var genres: LoadState<[Genre]> = .idle
    var electronic: LoadState<Charts> = .idle
    var hiphop: LoadState<Charts> = .idle
    var remixes: LoadState<[Track]> = .idle
    var djMixes: LoadState<[Track]> = .idle
    var rising: LoadState<[Artist]> = .idle

    func load(app: AppModel) async {
        guard let p = app.provider(with: .genres) else {
            genres = .failed("No music source with genre browsing is configured."); return
        }
        genres = .loading; electronic = .loading; hiphop = .loading
        remixes = .loading; djMixes = .loading; rising = .loading

        async let list: [Genre]? = try? await p.genres()
        async let remixResult: SearchResults? = try? await app.registry.search("remix", scopes: [.tracks], limit: 30)
        async let djResult: SearchResults? = try? await app.registry.search("dj mix", scopes: [.tracks], limit: 30)
        let (g, rm, dj) = await (list, remixResult, djResult)

        if let g { genres = .loaded(g) } else { genres = .failed("Couldn't load genres. Check your connection.") }
        if let rm { remixes = .loaded(rm.tracks.filter(\.isPlayable)) } else { remixes = .failed("Couldn't load remixes.") }
        if let dj { djMixes = .loaded(dj.tracks.filter(\.isPlayable)) } else { djMixes = .failed("Couldn't load DJ mixes.") }

        // Genre shelves are looked up by name, never by hard-coded provider IDs.
        let all = g ?? []
        @Sendable func chart(matching needles: [String]) async -> Charts? {
            guard let genre = all.first(where: { genre in needles.contains { genre.name.localizedCaseInsensitiveContains($0) } }) else { return nil }
            return try? await p.charts(genreID: genre.id)
        }
        async let e = chart(matching: ["electro", "dance"])
        async let h = chart(matching: ["rap", "hip"])
        let (er, hr) = await (e, h)
        if let er { electronic = .loaded(er) } else { electronic = .failed("") }
        if let hr { hiphop = .loaded(hr) } else { hiphop = .failed("") }

        await loadRising(app: app, provider: p)
    }

    /// "Rising artists": related artists of what you follow/play (or what's charting), smallest audiences first.
    private func loadRising(app: AppModel, provider p: MusicProvider) async {
        // Artist ids only mean something to the source that issued them.
        var seedIDs = Array(app.library.followedArtists.filter { $0.provider == p.id }.prefix(3).map(\.remoteID))
        if seedIDs.isEmpty {
            seedIDs = Array(RecommendationService.seedArtists(liked: app.library.likedTracks, history: app.library.history, limit: 10)
                .filter { $0.provider == p.id }.prefix(3).map(\.artistID))
        }
        if seedIDs.isEmpty, let charts = try? await p.charts(genreID: nil) { seedIDs = charts.artists.prefix(4).map(\.remoteID) }
        var found: [String: Artist] = [:]
        for id in seedIDs {
            if let rel = try? await p.relatedArtists(id: id) { rel.forEach { found[$0.id] = $0 } }
        }
        let sorted = found.values.filter { $0.fanCount != nil }.sorted { ($0.fanCount ?? 0) < ($1.fanCount ?? 0) }
        rising = sorted.isEmpty ? .failed("") : .loaded(Array(sorted.prefix(15)))
    }
}

struct ExploreView: View {
    @Environment(AppModel.self) private var app
    @State private var model = ExploreModel()

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Spacing.xl) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Explore").font(AppFont.largeTitle).foregroundStyle(Theme.textPrimary).accessibilityAddTraits(.isHeader)
                    Text("Go beyond the charts").font(AppFont.subhead).foregroundStyle(Theme.textSecondary)
                }.padding(.horizontal, Spacing.page)

                LoadStateView(state: model.genres, retry: { Task { await model.load(app: app) } }) { genres in
                    genreGrid(genres)
                }
                trackShelf("Electronic & dance", state: model.electronic.mapTracks())
                trackShelf("Hip-hop & rap", state: model.hiphop.mapTracks())
                trackShelf("Remixes", state: model.remixes)
                trackShelf("DJ mixes", state: model.djMixes)
                risingSection
                Text("Track comments aren't offered by the connected music sources, so they aren't shown here.")
                    .font(AppFont.caption).foregroundStyle(Theme.textTertiary).padding(.horizontal, Spacing.page)
            }
            .padding(.vertical, Spacing.l)
        }
        .scrollIndicators(.hidden)
        .navigationBarHidden(true)
        .task { if model.genres.value == nil { await model.load(app: app) } }
        .refreshable { await model.load(app: app) }
    }

    private func genreGrid(_ genres: [Genre]) -> some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            SectionHeader(title: "Genres")
            LazyVGrid(columns: [GridItem(.flexible(), spacing: Spacing.m), GridItem(.flexible())], spacing: Spacing.m) {
                ForEach(genres) { g in
                    NavigationLink(value: Route.genre(g)) {
                        GeometryReader { geo in
                            ZStack(alignment: .bottomLeading) {
                                // ArtworkView is square; centre it in the 2:1 tile and clip the overflow.
                                ArtworkView(url: g.imageURL, cornerRadius: 0, pixelSize: 300)
                                    .frame(width: geo.size.width, height: geo.size.width)
                                    .frame(width: geo.size.width, height: geo.size.height)
                                LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .top, endPoint: .bottom)
                                Text(g.name).font(AppFont.headline).foregroundStyle(.white).padding(Spacing.m).lineLimit(2)
                            }
                            .clipped()
                        }
                        .aspectRatio(2, contentMode: .fit)
                        .clipShape(RoundedRectangle(cornerRadius: Radius.l, style: .continuous))
                    }
                    .buttonStyle(PressableStyle(scale: 0.97))
                    .accessibilityLabel(g.name)
                }
            }
            .padding(.horizontal, Spacing.page)
        }
    }

    @ViewBuilder private func trackShelf(_ title: String, state: LoadState<[Track]>) -> some View {
        switch state {
        case .loaded(let tracks) where !tracks.isEmpty:
            VStack(alignment: .leading, spacing: Spacing.m) {
                SectionHeader(title: title)
                HorizontalShelf {
                    ForEach(tracks.prefix(20)) { t in
                        Button { app.play(t, in: tracks) } label: { MediaCard(title: t.title, subtitle: t.artistName, artworkURL: t.artworkURL, width: 140) }
                            .buttonStyle(PressableStyle(scale: 0.96))
                            .contextMenu { TrackActions(track: t) }
                    }
                }
            }
        case .loading, .idle:
            ProgressView().frame(maxWidth: .infinity, minHeight: 60)
        default:
            EmptyView()
        }
    }

    @ViewBuilder private var risingSection: some View {
        if let artists = model.rising.value {
            VStack(alignment: .leading, spacing: Spacing.m) {
                SectionHeader(title: "Rising artists", subtitle: "Smaller audiences, related to what you play")
                HorizontalShelf {
                    ForEach(artists) { a in
                        NavigationLink(value: Route.artist(a)) {
                            MediaCard(title: a.name, subtitle: a.fanCount.map { "\(Format.compact($0)) fans" }, artworkURL: a.imageURL, width: 120, isCircle: true)
                        }.buttonStyle(PressableStyle(scale: 0.96))
                    }
                }
            }
        }
    }
}

private extension LoadState where T == Charts {
    func mapTracks() -> LoadState<[Track]> {
        switch self {
        case .idle: return .idle
        case .loading: return .loading
        case .failed(let m): return .failed(m)
        case .loaded(let c): return .loaded(c.tracks.filter(\.isPlayable))
        }
    }
}
