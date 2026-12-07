import Foundation

/// Audius' public API (no login needed). Artists upload their own music there and it streams
/// full-length. It is mostly independent music: major-label catalogues are not on it.
public struct AudiusProvider: MusicProvider {
    public let id: ProviderID = .audius
    public let displayName = "Audius"
    public let capabilities: ProviderCapabilities = [.search, .charts, .albumDetail, .artistDetail, .playlistDetail, .genres, .fullPlayback]
    public let limitationsSummary = "Full-length songs uploaded by artists to Audius, mostly independent music. Major-label hits usually aren't there."

    /// Sent with every request, as Audius asks API clients to name themselves.
    static let appName = "MoonFocus"

    private let http: HTTPClient
    private let baseURL: URL

    public init(http: HTTPClient = URLSessionHTTPClient(), baseURL: URL = URL(string: "https://api.audius.co/v1")!) {
        self.http = http
        self.baseURL = baseURL
    }

    // MARK: DTOs

    struct Lossy<T: Decodable>: Decodable {
        let value: T?
        init(from decoder: Decoder) throws { value = try? T(from: decoder) }
    }
    /// Audius wraps everything in `data`, which is an object for some lookups and a list for others.
    struct Envelope<T: Decodable>: Decodable {
        let items: [T]
        enum CodingKeys: String, CodingKey { case data }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            if let list = try? c.decode([Lossy<T>].self, forKey: .data) { items = list.compactMap(\.value) }
            else if let one = try c.decodeIfPresent(T.self, forKey: .data) { items = [one] }
            else { items = [] }
        }
    }
    struct Images: Decodable {
        let small: String?; let medium: String?; let large: String?
        enum CodingKeys: String, CodingKey { case small = "150x150", medium = "480x480", large = "1000x1000" }
        var best: URL? { (large ?? medium ?? small).flatMap(URL.init(string:)) }
    }
    struct AUUser: Decodable {
        let id: String; let name: String?; let handle: String?
        let follower_count: Int?
        let profile_picture: Images?
    }
    struct AUAccess: Decodable { let stream: Bool? }
    struct AUTrack: Decodable {
        let id: String; let title: String?; let duration: Int?
        let is_streamable: Bool?; let is_stream_gated: Bool?; let is_delete: Bool?
        let access: AUAccess?
        let artwork: Images?
        let user: AUUser?
    }
    struct AUPlaylist: Decodable {
        let id: String; let playlist_name: String?; let description: String?
        let is_album: Bool?; let track_count: Int?; let release_date: String?
        let artwork: Images?
        let user: AUUser?
    }

    // MARK: Mapping

    private func endpoint(_ path: String, _ query: [String: String] = [:]) -> URL {
        var comps = URLComponents(url: baseURL.appendingPathComponent(path), resolvingAgainstBaseURL: false)!
        let all = query.merging(["app_name": Self.appName]) { mine, _ in mine }
        comps.queryItems = all.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        return comps.url!
    }

    func map(_ u: AUUser) -> Artist {
        Artist(provider: .audius, remoteID: u.id, name: u.name ?? u.handle ?? "Unknown Artist",
               imageURL: u.profile_picture?.best, fanCount: u.follower_count)
    }

    func map(_ t: AUTrack) -> Track {
        // Gated (paid / follower-only) and removed uploads can't be streamed anonymously.
        let playable = (t.is_streamable ?? true) && (t.access?.stream ?? true)
            && !(t.is_stream_gated ?? false) && !(t.is_delete ?? false)
        return Track(provider: .audius, remoteID: t.id, title: t.title ?? "Unknown Track",
                     artistName: t.user?.name ?? t.user?.handle ?? "Unknown Artist", artistID: t.user?.id,
                     artworkURL: t.artwork?.best, duration: TimeInterval(t.duration ?? 0),
                     // A stable API address that redirects to a freshly signed file each time it is opened.
                     streamURL: playable ? endpoint("tracks/\(t.id)/stream") : nil,
                     rights: playable ? .full : .unavailable, resolvedAt: Date())
    }

    func map(_ p: AUPlaylist) -> ProviderPlaylist {
        ProviderPlaylist(provider: .audius, remoteID: p.id, title: p.playlist_name ?? "Playlist",
                         details: p.description.flatMap { $0.isEmpty ? nil : $0 }, artworkURL: p.artwork?.best,
                         trackCount: p.track_count, creatorName: p.user?.name ?? p.user?.handle)
    }

    func mapAlbum(_ p: AUPlaylist) -> Album {
        Album(provider: .audius, remoteID: p.id, title: p.playlist_name ?? "Album",
              artistName: p.user?.name ?? p.user?.handle ?? "Unknown Artist", artistID: p.user?.id,
              artworkURL: p.artwork?.best, releaseDate: p.release_date.map { String($0.prefix(10)) },
              trackCount: p.track_count, kind: .album)
    }

    // MARK: Transport

    private func get<T: Decodable>(_ path: String, _ query: [String: String] = [:], as type: T.Type) async throws -> [T] {
        var request = URLRequest(url: endpoint(path, query))
        request.timeoutInterval = 12
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await http.data(for: request)
        guard (200..<300).contains(response.statusCode) else {
            if response.statusCode == 404 { throw ProviderError.notFound }
            throw ProviderError.http(response.statusCode)
        }
        do { return try JSONDecoder().decode(Envelope<T>.self, from: data).items }
        catch { throw ProviderError.decoding(String(describing: error)) }
    }

    private func first<T: Decodable>(_ path: String, as type: T.Type) async throws -> T {
        guard let item = try await get(path, as: T.self).first else { throw ProviderError.notFound }
        return item
    }

    // MARK: MusicProvider

    public func isFresh(_ track: Track) -> Bool { track.streamURL != nil }

    public func search(_ query: String, scopes: Set<SearchScope>, limit: Int) async throws -> SearchResults {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return SearchResults() }
        let params = ["query": q, "limit": String(limit)]
        var out = SearchResults()
        if scopes.contains(.tracks) {
            out.tracks = try await get("tracks/search", params, as: AUTrack.self).map { map($0) }.filter(\.isPlayable)
        }
        if scopes.contains(.artists) {
            out.artists = try await get("users/search", params, as: AUUser.self).map { map($0) }
        }
        if scopes.contains(.albums) || scopes.contains(.playlists) {
            // Albums and playlists share one endpoint on Audius, told apart by `is_album`.
            let lists = try await get("playlists/search", params, as: AUPlaylist.self)
            if scopes.contains(.albums) { out.albums = lists.filter { $0.is_album == true }.map { mapAlbum($0) } }
            if scopes.contains(.playlists) { out.playlists = lists.filter { $0.is_album != true }.map { map($0) } }
        }
        return out
    }

    /// Trending uploads. `genreID` is an Audius genre name such as "Electronic".
    public func charts(genreID: String?) async throws -> Charts {
        var params = ["limit": "30"]
        if let genreID { params["genre"] = genreID }
        let uploads = try await get("tracks/trending", params, as: AUTrack.self)
        let tracks = uploads.map { map($0) }.filter(\.isPlayable)
        var seen = Set<String>()
        let artists = uploads.compactMap(\.user).filter { seen.insert($0.id).inserted }.map { map($0) }
        // Playlists are an enrichment of the front page: their failure must not hide the songs.
        let playlists = genreID == nil
            ? ((try? await get("playlists/trending", ["limit": "12"], as: AUPlaylist.self)) ?? []).filter { $0.is_album != true }.map { map($0) }
            : []
        return Charts(tracks: tracks, artists: artists, playlists: playlists)
    }

    /// Audius has a fixed set of genre names and no endpoint that lists them.
    static let genreNames = ["Electronic", "Hip-Hop/Rap", "Pop", "Rock", "R&B/Soul", "Alternative", "House", "Lo-Fi",
                             "Techno", "Trap", "Jazz", "Latin", "Classical", "Ambient"]

    public func genres() async throws -> [Genre] {
        Self.genreNames.map { Genre(provider: .audius, id: $0, name: $0) }
    }

    public func track(id: String) async throws -> Track { map(try await first("tracks/\(id)", as: AUTrack.self)) }

    public func album(id: String) async throws -> AlbumDetail {
        let info = try await first("playlists/\(id)", as: AUPlaylist.self)
        let tracks = try await get("playlists/\(id)/tracks", as: AUTrack.self).map { map($0) }
        return AlbumDetail(album: mapAlbum(info), tracks: tracks)
    }

    public func playlist(id: String) async throws -> PlaylistDetail {
        let info = try await first("playlists/\(id)", as: AUPlaylist.self)
        let tracks = try await get("playlists/\(id)/tracks", as: AUTrack.self).map { map($0) }
        return PlaylistDetail(playlist: map(info), tracks: tracks)
    }

    public func artist(id: String) async throws -> ArtistDetail {
        let user = try await first("users/\(id)", as: AUUser.self)
        // Tracks are an enrichment: a failure there shouldn't hide the artist page.
        let top = (try? await topTracks(artistID: id, limit: 20)) ?? []
        return ArtistDetail(artist: map(user), topTracks: top, albums: [], related: [])
    }

    public func topTracks(artistID: String, limit: Int) async throws -> [Track] {
        try await get("users/\(artistID)/tracks", ["limit": String(limit), "sort": "plays"], as: AUTrack.self).map { map($0) }
    }
}
