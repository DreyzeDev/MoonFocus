import Foundation
import XCTest
@testable import MoonCore

func makeTrack(_ n: Int, artist: String = "Artist", artistID: String? = nil, rights: PlaybackRights = .preview,
               provider: ProviderID = .deezer, duration: TimeInterval = 200) -> Track {
    Track(provider: provider, remoteID: String(n), title: "Track \(n)", artistName: artist,
          artistID: artistID, albumTitle: "Album", artworkURL: URL(string: "https://img/\(n).jpg"),
          duration: duration, streamURL: rights == .unavailable ? nil : URL(string: "https://audio/\(n).mp3"),
          rights: rights, resolvedAt: Date())
}

/// Deterministic RNG for shuffle tests.
struct SeededRNG: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state
    }
}

@MainActor
final class MockBackend: AudioBackend {
    var onEvent: ((AudioBackendEvent) -> Void)?
    private(set) var loaded: [URL] = []
    private(set) var isPlaying = false
    private(set) var seeks: [TimeInterval] = []
    private(set) var stopCount = 0
    func load(url: URL, startAt: TimeInterval) { loaded.append(url); isPlaying = false; if startAt > 0 { seeks.append(startAt) } }
    func play() { isPlaying = true }
    func pause() { isPlaying = false }
    func seek(to time: TimeInterval) { seeks.append(time) }
    func stop() { isPlaying = false; stopCount += 1 }
    func emit(_ e: AudioBackendEvent) { onEvent?(e) }
}

struct PassthroughResolver: TrackResolving {
    func resolve(_ track: Track) async throws -> Track { track }
}

struct FailingResolver: TrackResolving {
    let failing: Set<String>
    func resolve(_ track: Track) async throws -> Track {
        if failing.contains(track.id) { throw ProviderError.trackUnavailable }
        return track
    }
}

final class MockNowPlaying: NowPlayingSink {
    var last: NowPlayingState?
    var updates = 0
    func update(_ state: NowPlayingState?) { last = state; updates += 1 }
}

/// Canned HTTP responses keyed by URL path (+ query substring).
final class MockHTTP: HTTPClient, @unchecked Sendable {
    var routes: [String: (Int, String)] = [:]
    private(set) var requests: [URL] = []
    private let lock = NSLock()
    func data(for request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let url = request.url!
        lock.lock(); requests.append(url); lock.unlock()
        let full = url.absoluteString
        guard let key = routes.keys.sorted(by: { $0.count > $1.count }).first(where: { full.contains($0) }) else {
            return (Data("{}".utf8), HTTPURLResponse(url: url, statusCode: 404, httpVersion: nil, headerFields: nil)!)
        }
        let (code, body) = routes[key]!
        return (Data(body.utf8), HTTPURLResponse(url: url, statusCode: code, httpVersion: nil, headerFields: nil)!)
    }
}

struct StubProvider: MusicProvider {
    var id: ProviderID = "stub"
    var displayName = "Stub"
    var capabilities: ProviderCapabilities = [.search, .artistDetail, .relatedArtists]
    var limitationsSummary = ""
    var searchResult: Result<SearchResults, ProviderError> = .success(SearchResults())
    var tops: [String: [Track]] = [:]
    var related: [String: [Artist]] = [:]

    func search(_ query: String, scopes: Set<SearchScope>, limit: Int) async throws -> SearchResults { try searchResult.get() }
    func topTracks(artistID: String, limit: Int) async throws -> [Track] { Array((tops[artistID] ?? []).prefix(limit)) }
    func relatedArtists(id: String) async throws -> [Artist] { related[id] ?? [] }
    func track(id: String) async throws -> Track { makeTrack(Int(id) ?? 0, provider: self.id) }
}

@MainActor
func waitUntil(timeout: TimeInterval = 2, _ condition: @MainActor () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(timeout)
    while Date() < deadline {
        if condition() { return true }
        try? await Task.sleep(nanoseconds: 10_000_000)
    }
    return condition()
}

/// Simulates a provider re-signing an expired stream URL.
struct RefreshingResolver: TrackResolving {
    func resolve(_ track: Track) async throws -> Track {
        var t = track
        t.streamURL = URL(string: "https://audio/fresh-\(track.remoteID).mp3")
        t.resolvedAt = Date()
        return t
    }
}
