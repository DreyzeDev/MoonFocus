import Foundation

/// Deezer's public API (no login needed). Licensing note: the API only exposes 30-second preview
/// clips for catalogue tracks; full-length streaming requires Deezer's own SDK/app and is not
/// available here. The provider reports this honestly via `PlaybackRights.preview`.
public struct DeezerProvider: MusicProvider {
    public let id: ProviderID = .deezer
    public let displayName = "Deezer"
    public let capabilities: ProviderCapabilities = [.search, .charts, .albumDetail, .artistDetail, .playlistDetail,
                                                     .genres, .relatedArtists, .previewPlayback, .newReleases]
    public let limitationsSummary = "Catalogue browsing and 30-second previews through Deezer's public API. Full-length streaming isn't available to third-party apps through this API."

    private let http: HTTPClient
    private let baseURL: URL

    public init(http: HTTPClient = URLSessionHTTPClient(), baseURL: URL = URL(string: "https://api.deezer.com")!) {
        self.http = http
        self.baseURL = baseURL
    }

    // MARK: DTOs

    struct Lossy<T: Decodable>: Decodable {
        let value: T?
        init(from decoder: Decoder) throws { value = try? T(from: decoder) }
    }
    struct List<T: Decodable>: Decodable {
        let data: [T]
        let total: Int?
        enum CodingKeys: String, CodingKey { case data, total }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            let raw = try c.decodeIfPresent([Lossy<T>].self, forKey: .data) ?? []
            data = raw.compactMap(\.value)
            total = try? c.decodeIfPresent(Int.self, forKey: .total)
        }
    }
    struct DZArtist: Decodable {
        let id: Int; let name: String?
        let picture_xl: String?; let picture_big: String?; let picture_medium: String?
        let nb_fan: Int?
    }
    struct DZAlbum: Decodable {
        let id: Int; let title: String?
        let cover_xl: String?; let cover_big: String?; let cover_medium: String?
        let release_date: String?; let nb_tracks: Int?; let record_type: String?
        let artist: DZArtist?
        let tracks: List<DZTrack>?
    }
    struct DZTrack: Decodable {
        let id: Int; let title: String?; let title_short: String?
        let duration: Int?; let preview: String?; let explicit_lyrics: Bool?
        let readable: Bool?; let track_position: Int?
        let artist: DZArtist?; let album: DZAlbum?
    }
    struct DZUser: Decodable { let name: String? }
    struct DZPlaylist: Decodable {
        let id: Int; let title: String?; let description: String?
        let nb_tracks: Int?
        let picture_xl: String?; let picture_big: String?; let picture_medium: String?
        let user: DZUser?; let creator: DZUser?
        let tracks: List<DZTrack>?
    }
    struct DZGenre: Decodable { let id: Int; let name: String?; let picture_xl: String?; let picture_big: String? }
    struct DZChart: Decodable {
        let tracks: List<DZTrack>?; let albums: List<DZAlbum>?
        let artists: List<DZArtist>?; let playlists: List<DZPlaylist>?
    }
    struct DZErrorEnvelope: Decodable {
        struct Body: Decodable { let type: String?; let message: String?; let code: Int? }
        let error: Body
    }

    // MARK: Mapping

    static func url(_ s: String?) -> URL? {
        guard let s, !s.isEmpty else { return nil }
        return URL(string: s)
    }

    func map(_ a: DZArtist) -> Artist {
        Artist(provider: .deezer, remoteID: String(a.id), name: a.name ?? "Unknown Artist",
               imageURL: Self.url(a.picture_xl ?? a.picture_big ?? a.picture_medium), fanCount: a.nb_fan)
    }

    func map(_ a: DZAlbum, fallbackArtist: DZArtist? = nil) -> Album {
        let kind: AlbumKind
        switch a.record_type {
        case "album": kind = .album
        case "single": kind = .single
        case "ep": kind = .ep
        case "compile": kind = .compilation
        default: kind = .unknown
        }
        let artist = a.artist ?? fallbackArtist
        return Album(provider: .deezer, remoteID: String(a.id), title: a.title ?? "Unknown Album",
                     artistName: artist?.name ?? "Unknown Artist", artistID: artist.map { String($0.id) },
                     artworkURL: Self.url(a.cover_xl ?? a.cover_big ?? a.cover_medium),
                     releaseDate: a.release_date, trackCount: a.nb_tracks, kind: kind)
    }

    func map(_ p: DZPlaylist) -> ProviderPlaylist {
        let d = p.description.flatMap { $0.isEmpty ? nil : $0 }
        return ProviderPlaylist(provider: .deezer, remoteID: String(p.id), title: p.title ?? "Playlist", details: d,
                                artworkURL: Self.url(p.picture_xl ?? p.picture_big ?? p.picture_medium),
                                trackCount: p.nb_tracks, creatorName: (p.user ?? p.creator)?.name)
    }

    func map(_ t: DZTrack, album albumOverride: DZAlbum? = nil, artist artistOverride: DZArtist? = nil, now: Date = Date()) -> Track {
        let album = t.album ?? albumOverride
        let artist = t.artist ?? artistOverride
        let preview = Self.url(t.preview)
        let playable = preview != nil && (t.readable ?? true)
        return Track(provider: .deezer, remoteID: String(t.id), title: t.title ?? t.title_short ?? "Unknown Track",
                     artistName: artist?.name ?? "Unknown Artist", artistID: artist.map { String($0.id) },
                     albumTitle: album?.title, albumID: album.map { String($0.id) },
                     artworkURL: Self.url(album?.cover_xl ?? album?.cover_big ?? album?.cover_medium),
                     duration: TimeInterval(t.duration ?? 0), streamURL: playable ? preview : nil,
                     rights: playable ? .preview : .unavailable, isExplicit: t.explicit_lyrics ?? false,
                     trackNumber: t.track_position, resolvedAt: now)
    }

    // MARK: Transport

    func get<T: Decodable>(_ path: String, query: [String: String] = [:]) async throws -> T {
        try await get(path, query: query, as: T.self)
    }

    func get<T: Decodable>(_ path: String, query: [String: String] = [:], as type: T.Type) async throws -> T {
        var comps = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        if !query.isEmpty {
            comps.queryItems = query.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        }
        var request = URLRequest(url: comps.url!)
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await http.data(for: request)
        guard (200..<300).contains(response.statusCode) else {
            if response.statusCode == 404 { throw ProviderError.notFound }
            throw ProviderError.http(response.statusCode)
        }
        // Deezer reports many failures as HTTP 200 with an {"error": …} body.
        if let env = try? JSONDecoder().decode(DZErrorEnvelope.self, from: data) {
            if env.error.code == 800 || env.error.type == "DataException" { throw ProviderError.notFound }
            throw ProviderError.api(env.error.message ?? "Deezer reported an error.")
        }
        do { return try JSONDecoder().decode(T.self, from: data) }
        catch { throw ProviderError.decoding(String(describing: error)) }
    }

    // MARK: MusicProvider

    public func search(_ query: String, scopes: Set<SearchScope>, limit: Int) async throws -> SearchResults {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return SearchResults() }
        let params = ["q": q, "limit": String(limit)]
        return try await withThrowingTaskGroup(of: SearchResults.self) { group in
            if scopes.contains(.tracks) {
                group.addTask { SearchResults(tracks: try await self.get("search", query: params, as: List<DZTrack>.self).data.map { self.map($0) }) }
            }
            if scopes.contains(.artists) {
                group.addTask { SearchResults(artists: try await self.get("search/artist", query: params, as: List<DZArtist>.self).data.map { self.map($0) }) }
            }
            if scopes.contains(.albums) {
                group.addTask { SearchResults(albums: try await self.get("search/album", query: params, as: List<DZAlbum>.self).data.map { self.map($0) }) }
            }
            if scopes.contains(.playlists) {
                group.addTask { SearchResults(playlists: try await self.get("search/playlist", query: params, as: List<DZPlaylist>.self).data.map { self.map($0) }) }
            }
            var out = SearchResults()
            var parts: [SearchResults] = []
            for try await r in group { parts.append(r) }
            parts.forEach { out.merge($0) }
            return out
        }
    }

    public func charts(genreID: String?) async throws -> Charts {
        let c: DZChart = try await get("chart/\(genreID ?? "0")")
        return Charts(tracks: (c.tracks?.data ?? []).map { map($0) },
                      albums: (c.albums?.data ?? []).map { map($0) },
                      artists: (c.artists?.data ?? []).map { self.map($0) },
                      playlists: (c.playlists?.data ?? []).map { self.map($0) })
    }

    public func newReleases() async throws -> [Album] {
        try await get("editorial/0/releases", query: ["limit": "30"], as: List<DZAlbum>.self).data.map { map($0) }
    }

    public func genres() async throws -> [Genre] {
        try await get("genre", as: List<DZGenre>.self).data
            .filter { $0.id != 0 }
            .map { Genre(provider: .deezer, id: String($0.id), name: $0.name ?? "Genre", imageURL: Self.url($0.picture_xl ?? $0.picture_big)) }
    }

    public func track(id: String) async throws -> Track { map(try await get("track/\(id)", as: DZTrack.self)) }

    public func album(id: String) async throws -> AlbumDetail {
        let a: DZAlbum = try await get("album/\(id)")
        let tracks = (a.tracks?.data ?? []).map { map($0, album: a, artist: a.artist) }
        return AlbumDetail(album: map(a), tracks: tracks)
    }

    public func artist(id: String) async throws -> ArtistDetail {
        async let info: DZArtist = get("artist/\(id)")
        async let top: List<DZTrack> = get("artist/\(id)/top", query: ["limit": "20"])
        async let albums: List<DZAlbum> = get("artist/\(id)/albums", query: ["limit": "100"])
        async let related: List<DZArtist> = get("artist/\(id)/related", query: ["limit": "20"])
        let artistDTO = try await info
        // Top/related/albums are enrichments: a failure there shouldn't hide the artist page.
        let topTracks = ((try? await top)?.data ?? []).map { map($0, artist: artistDTO) }
        let albumList = ((try? await albums)?.data ?? []).map { map($0, fallbackArtist: artistDTO) }
        let relatedList = ((try? await related)?.data ?? []).map { self.map($0) }
        return ArtistDetail(artist: map(artistDTO), topTracks: topTracks, albums: albumList, related: relatedList)
    }

    public func playlist(id: String) async throws -> PlaylistDetail {
        let p: DZPlaylist = try await get("playlist/\(id)")
        return PlaylistDetail(playlist: map(p), tracks: (p.tracks?.data ?? []).map { map($0) })
    }

    public func relatedArtists(id: String) async throws -> [Artist] {
        try await get("artist/\(id)/related", query: ["limit": "20"], as: List<DZArtist>.self).data.map { self.map($0) }
    }

    public func topTracks(artistID: String, limit: Int) async throws -> [Track] {
        try await get("artist/\(artistID)/top", query: ["limit": String(limit)], as: List<DZTrack>.self).data.map { map($0) }
    }
}
