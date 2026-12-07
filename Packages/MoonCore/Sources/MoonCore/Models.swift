import Foundation

/// Identifies a music source (Audius, local files, ...).
public struct ProviderID: Hashable, Codable, Sendable, ExpressibleByStringLiteral, CustomStringConvertible {
    public let rawValue: String
    public init(_ rawValue: String) { self.rawValue = rawValue }
    public init(stringLiteral value: String) { self.rawValue = value }
    public init(from decoder: Decoder) throws {
        rawValue = try decoder.singleValueContainer().decode(String.self)
    }
    public func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(rawValue)
    }
    public var description: String { rawValue }

    /// No longer a source. Kept so that data saved by earlier versions can be recognised and dropped.
    public static let deezer: ProviderID = "deezer"
    public static let local: ProviderID = "local"
    public static let audius: ProviderID = "audius"
}

/// What the user is actually allowed to hear for a track.
public enum PlaybackRights: String, Codable, Sendable {
    /// Full-length playback.
    case full
    /// Retired 30-second clips. Only found in data saved by earlier versions.
    case preview
    /// No audio can be played through this app.
    case unavailable
}

public struct Track: Identifiable, Codable, Hashable, Sendable {
    /// Globally unique: "<provider>:<remoteID>".
    public var id: String
    public var provider: ProviderID
    public var remoteID: String
    public var title: String
    public var artistName: String
    public var artistID: String?
    public var albumTitle: String?
    public var albumID: String?
    public var artworkURL: URL?
    public var duration: TimeInterval
    public var streamURL: URL?
    public var rights: PlaybackRights
    public var isExplicit: Bool
    public var trackNumber: Int?
    /// When `streamURL` was obtained. Provider stream URLs are often signed and expire.
    public var resolvedAt: Date?

    public init(provider: ProviderID, remoteID: String, title: String, artistName: String,
                artistID: String? = nil, albumTitle: String? = nil, albumID: String? = nil,
                artworkURL: URL? = nil, duration: TimeInterval = 0, streamURL: URL? = nil,
                rights: PlaybackRights = .unavailable, isExplicit: Bool = false,
                trackNumber: Int? = nil, resolvedAt: Date? = nil) {
        self.id = "\(provider.rawValue):\(remoteID)"
        self.provider = provider
        self.remoteID = remoteID
        self.title = title
        self.artistName = artistName
        self.artistID = artistID
        self.albumTitle = albumTitle
        self.albumID = albumID
        self.artworkURL = artworkURL
        self.duration = duration
        self.streamURL = streamURL
        self.rights = rights
        self.isExplicit = isExplicit
        self.trackNumber = trackNumber
        self.resolvedAt = resolvedAt
    }

    public var isPlayable: Bool { rights != .unavailable && streamURL != nil }
    /// Saved by an earlier version from the removed preview source; it can no longer be played.
    public var isRetired: Bool { provider == .deezer || rights == .preview }

    public static func == (l: Track, r: Track) -> Bool { l.id == r.id }
    public func hash(into h: inout Hasher) { h.combine(id) }
}

public struct Artist: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var provider: ProviderID
    public var remoteID: String
    public var name: String
    public var imageURL: URL?
    public var fanCount: Int?

    public init(provider: ProviderID, remoteID: String, name: String, imageURL: URL? = nil, fanCount: Int? = nil) {
        self.id = "\(provider.rawValue):\(remoteID)"
        self.provider = provider
        self.remoteID = remoteID
        self.name = name
        self.imageURL = imageURL
        self.fanCount = fanCount
    }
}

public enum AlbumKind: String, Codable, Sendable { case album, single, ep, compilation, unknown }

public struct Album: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var provider: ProviderID
    public var remoteID: String
    public var title: String
    public var artistName: String
    public var artistID: String?
    public var artworkURL: URL?
    public var releaseDate: String?
    public var trackCount: Int?
    public var kind: AlbumKind

    public init(provider: ProviderID, remoteID: String, title: String, artistName: String,
                artistID: String? = nil, artworkURL: URL? = nil, releaseDate: String? = nil,
                trackCount: Int? = nil, kind: AlbumKind = .unknown) {
        self.id = "\(provider.rawValue):\(remoteID)"
        self.provider = provider
        self.remoteID = remoteID
        self.title = title
        self.artistName = artistName
        self.artistID = artistID
        self.artworkURL = artworkURL
        self.releaseDate = releaseDate
        self.trackCount = trackCount
        self.kind = kind
    }

    public var releaseYear: String? { releaseDate.map { String($0.prefix(4)) } }
}

public struct ProviderPlaylist: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var provider: ProviderID
    public var remoteID: String
    public var title: String
    public var details: String?
    public var artworkURL: URL?
    public var trackCount: Int?
    public var creatorName: String?

    public init(provider: ProviderID, remoteID: String, title: String, details: String? = nil,
                artworkURL: URL? = nil, trackCount: Int? = nil, creatorName: String? = nil) {
        self.id = "\(provider.rawValue):\(remoteID)"
        self.provider = provider
        self.remoteID = remoteID
        self.title = title
        self.details = details
        self.artworkURL = artworkURL
        self.trackCount = trackCount
        self.creatorName = creatorName
    }
}

public struct Genre: Identifiable, Codable, Hashable, Sendable {
    public var id: String
    public var provider: ProviderID
    public var name: String
    public var imageURL: URL?
    public init(provider: ProviderID, id: String, name: String, imageURL: URL? = nil) {
        self.provider = provider; self.id = id; self.name = name; self.imageURL = imageURL
    }
}

public struct AlbumDetail: Sendable { public var album: Album; public var tracks: [Track]
    public init(album: Album, tracks: [Track]) { self.album = album; self.tracks = tracks } }
public struct ArtistDetail: Sendable {
    public var artist: Artist; public var topTracks: [Track]; public var albums: [Album]; public var related: [Artist]
    public init(artist: Artist, topTracks: [Track], albums: [Album], related: [Artist]) {
        self.artist = artist; self.topTracks = topTracks; self.albums = albums; self.related = related }
}
public struct PlaylistDetail: Sendable { public var playlist: ProviderPlaylist; public var tracks: [Track]
    public init(playlist: ProviderPlaylist, tracks: [Track]) { self.playlist = playlist; self.tracks = tracks } }

public struct Charts: Sendable {
    public var tracks: [Track]; public var albums: [Album]; public var artists: [Artist]; public var playlists: [ProviderPlaylist]
    public init(tracks: [Track] = [], albums: [Album] = [], artists: [Artist] = [], playlists: [ProviderPlaylist] = []) {
        self.tracks = tracks; self.albums = albums; self.artists = artists; self.playlists = playlists }
}

public enum SearchScope: String, CaseIterable, Codable, Sendable, Identifiable {
    case tracks, artists, albums, playlists
    public var id: String { rawValue }
    public var title: String { rawValue.capitalized }
}

public struct SearchResults: Sendable, Equatable {
    public var tracks: [Track] = []
    public var artists: [Artist] = []
    public var albums: [Album] = []
    public var playlists: [ProviderPlaylist] = []
    public init(tracks: [Track] = [], artists: [Artist] = [], albums: [Album] = [], playlists: [ProviderPlaylist] = []) {
        self.tracks = tracks; self.artists = artists; self.albums = albums; self.playlists = playlists
    }
    public var isEmpty: Bool { tracks.isEmpty && artists.isEmpty && albums.isEmpty && playlists.isEmpty }
    public static func == (l: SearchResults, r: SearchResults) -> Bool {
        l.tracks == r.tracks && l.artists == r.artists && l.albums == r.albums && l.playlists == r.playlists
    }
    public mutating func merge(_ o: SearchResults) {
        tracks += o.tracks; artists += o.artists; albums += o.albums; playlists += o.playlists
    }
}
