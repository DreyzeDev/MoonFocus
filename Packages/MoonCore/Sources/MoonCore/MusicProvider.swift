import Foundation

public struct ProviderCapabilities: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let search          = ProviderCapabilities(rawValue: 1 << 0)
    public static let charts          = ProviderCapabilities(rawValue: 1 << 1)
    public static let albumDetail     = ProviderCapabilities(rawValue: 1 << 2)
    public static let artistDetail    = ProviderCapabilities(rawValue: 1 << 3)
    public static let playlistDetail  = ProviderCapabilities(rawValue: 1 << 4)
    public static let genres          = ProviderCapabilities(rawValue: 1 << 5)
    public static let relatedArtists  = ProviderCapabilities(rawValue: 1 << 6)
    public static let fullPlayback    = ProviderCapabilities(rawValue: 1 << 7)
    public static let newReleases     = ProviderCapabilities(rawValue: 1 << 9)
    public static let requiresLogin   = ProviderCapabilities(rawValue: 1 << 10)
}

public enum ProviderError: Error, LocalizedError, Equatable {
    case unsupported(String)
    case network(String)
    case http(Int)
    case invalidResponse
    case decoding(String)
    case notFound
    case api(String)
    case unauthorized
    case trackUnavailable

    public var errorDescription: String? {
        switch self {
        case .unsupported(let f): return "\(f) isn't offered by this music source."
        case .network(let m): return "Network problem: \(m)"
        case .http(let c): return "The music service returned an error (\(c))."
        case .invalidResponse: return "The music service sent an unexpected response."
        case .decoding(let m): return "Couldn't read the music service response: \(m)"
        case .notFound: return "That item couldn't be found."
        case .api(let m): return m
        case .unauthorized: return "Sign in to this music source to continue."
        case .trackUnavailable: return "This track isn't available for playback."
        }
    }
}

/// A source of music metadata and streams. Every provider declares what it can really do;
/// unsupported calls throw `ProviderError.unsupported` instead of returning invented data.
public protocol MusicProvider: Sendable {
    var id: ProviderID { get }
    var displayName: String { get }
    var capabilities: ProviderCapabilities { get }
    /// Plain-language statement of licensing / playback limits, shown in the UI.
    var limitationsSummary: String { get }

    func search(_ query: String, scopes: Set<SearchScope>, limit: Int) async throws -> SearchResults
    func charts(genreID: String?) async throws -> Charts
    func newReleases() async throws -> [Album]
    func genres() async throws -> [Genre]
    func track(id: String) async throws -> Track
    func album(id: String) async throws -> AlbumDetail
    func artist(id: String) async throws -> ArtistDetail
    func playlist(id: String) async throws -> PlaylistDetail
    func relatedArtists(id: String) async throws -> [Artist]
    func topTracks(artistID: String, limit: Int) async throws -> [Track]
    /// Whether a persisted track still has a usable stream URL.
    func isFresh(_ track: Track) -> Bool
}

public extension MusicProvider {
    func search(_ query: String, scopes: Set<SearchScope>, limit: Int) async throws -> SearchResults { throw ProviderError.unsupported("Search") }
    func charts(genreID: String?) async throws -> Charts { throw ProviderError.unsupported("Charts") }
    func newReleases() async throws -> [Album] { throw ProviderError.unsupported("New releases") }
    func genres() async throws -> [Genre] { throw ProviderError.unsupported("Genres") }
    func track(id: String) async throws -> Track { throw ProviderError.unsupported("Track lookup") }
    func album(id: String) async throws -> AlbumDetail { throw ProviderError.unsupported("Albums") }
    func artist(id: String) async throws -> ArtistDetail { throw ProviderError.unsupported("Artist pages") }
    func playlist(id: String) async throws -> PlaylistDetail { throw ProviderError.unsupported("Playlists") }
    func relatedArtists(id: String) async throws -> [Artist] { throw ProviderError.unsupported("Related artists") }
    func topTracks(artistID: String, limit: Int) async throws -> [Track] { throw ProviderError.unsupported("Top tracks") }
    func isFresh(_ track: Track) -> Bool {
        guard track.streamURL != nil, let at = track.resolvedAt else { return false }
        return Date().timeIntervalSince(at) < 600
    }
}

/// Holds the configured providers and routes requests between them.
public final class ProviderRegistry: @unchecked Sendable, TrackResolving {
    private let lock = NSLock()
    private var providers: [ProviderID: MusicProvider] = [:]
    private var order: [ProviderID] = []

    public init(_ providers: [MusicProvider] = []) { providers.forEach(register) }

    public func register(_ p: MusicProvider) {
        lock.lock(); defer { lock.unlock() }
        if providers[p.id] == nil { order.append(p.id) }
        providers[p.id] = p
    }

    public var all: [MusicProvider] {
        lock.lock(); defer { lock.unlock() }
        return order.compactMap { providers[$0] }
    }

    public func provider(_ id: ProviderID) -> MusicProvider? {
        lock.lock(); defer { lock.unlock() }
        return providers[id]
    }

    public func providers(with capability: ProviderCapabilities) -> [MusicProvider] {
        all.filter { $0.capabilities.contains(capability) }
    }

    /// Searches every provider that supports search, in parallel. A failing provider doesn't hide
    /// results from the others; if *all* fail the first error is thrown.
    public func search(_ query: String, scopes: Set<SearchScope>, limit: Int) async throws -> SearchResults {
        let searchable = providers(with: .search)
        guard !searchable.isEmpty else { throw ProviderError.unsupported("Search") }
        var merged: [IndexedResults] = []
        var firstError: Error?
        await withTaskGroup(of: IndexedOutcome.self) { group in
            for (i, p) in searchable.enumerated() {
                group.addTask {
                    do { return IndexedOutcome(index: i, results: try await p.search(query, scopes: scopes, limit: limit), error: nil) }
                    catch { return IndexedOutcome(index: i, results: nil, error: error) }
                }
            }
            for await outcome in group {
                if let r = outcome.results { merged.append(IndexedResults(index: outcome.index, results: r)) }
                else if firstError == nil { firstError = outcome.error }
            }
        }
        try Task.checkCancellation()
        if merged.isEmpty, let e = firstError { throw e }
        var out = SearchResults()
        merged.sorted { $0.index < $1.index }.forEach { out.merge($0.results) }
        return out
    }

    public func resolve(_ track: Track) async throws -> Track {
        // YouTube songs are played by YouTube's own player; there is no stream address to refresh.
        if track.provider == .youtube { return track }
        guard let p = provider(track.provider) else { throw ProviderError.trackUnavailable }
        if p.isFresh(track) { return track }
        return try await p.track(id: track.remoteID)
    }
}

private struct IndexedOutcome: @unchecked Sendable { let index: Int; let results: SearchResults?; let error: Error? }
private struct IndexedResults { let index: Int; let results: SearchResults }

public protocol TrackResolving: Sendable {
    func resolve(_ track: Track) async throws -> Track
}
