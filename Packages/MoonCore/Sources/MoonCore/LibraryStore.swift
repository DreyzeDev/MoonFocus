import Foundation
import Observation

public struct UserPlaylist: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var details: String
    public var tracks: [Track]
    /// Filename of user-chosen artwork inside the app's artwork directory (managed by the app layer).
    public var customArtworkFilename: String?
    public var createdAt: Date
    public var updatedAt: Date

    public init(id: UUID = UUID(), name: String, details: String = "", tracks: [Track] = [],
                customArtworkFilename: String? = nil, now: Date = Date()) {
        self.id = id; self.name = name; self.details = details; self.tracks = tracks
        self.customArtworkFilename = customArtworkFilename
        self.createdAt = now; self.updatedAt = now
    }
    public var totalDuration: TimeInterval { tracks.reduce(0) { $0 + $1.duration } }
    /// Up to four distinct covers for a mosaic when there is no custom artwork.
    public var coverURLs: [URL] {
        var seen = Set<URL>(); var out: [URL] = []
        for u in tracks.compactMap(\.artworkURL) where seen.insert(u).inserted { out.append(u); if out.count == 4 { break } }
        return out
    }
}

public struct HistoryEntry: Identifiable, Codable, Hashable, Sendable {
    public var id: UUID
    public var track: Track
    public var playedAt: Date
    public init(id: UUID = UUID(), track: Track, playedAt: Date = Date()) { self.id = id; self.track = track; self.playedAt = playedAt }
}

public struct LibrarySnapshot: Codable, Sendable {
    public var likedTracks: [Track] = []          // newest first
    public var savedAlbums: [Album] = []
    public var followedArtists: [Artist] = []
    public var playlists: [UserPlaylist] = []
    public var history: [HistoryEntry] = []      // newest first
    public init() {}
}

public enum LibrarySort: String, CaseIterable, Identifiable, Sendable {
    case recentlyAdded, title, artist
    public var id: String { rawValue }
    public var label: String {
        switch self { case .recentlyAdded: return "Recently Added"; case .title: return "Title"; case .artist: return "Artist" }
    }
}

@MainActor @Observable
public final class LibraryStore {
    public private(set) var likedTracks: [Track] = []
    public private(set) var savedAlbums: [Album] = []
    public private(set) var followedArtists: [Artist] = []
    public private(set) var playlists: [UserPlaylist] = []
    public private(set) var history: [HistoryEntry] = []
    /// Privacy switch: when false, plays are not recorded.
    public var recordsHistory = true
    public static let historyLimit = 1000

    /// How changes reach disk. `immediate` encodes and writes on the calling thread (simple, used by tests);
    /// `debounced` coalesces bursts and writes on a background queue so the main thread never pays for
    /// encoding a 1000-entry history on every track start. Call `flush()` when the app leaves the foreground.
    public enum PersistenceMode: Sendable { case immediate, debounced(milliseconds: Int) }

    @ObservationIgnored private let store: KeyValueStore
    @ObservationIgnored private let key = "library"
    @ObservationIgnored private var likedIDs = Set<String>()
    @ObservationIgnored private let mode: PersistenceMode
    @ObservationIgnored private let writeQueue = DispatchQueue(label: "moonfocus.library.write", qos: .utility)
    @ObservationIgnored private var pendingWrite: Task<Void, Never>?
    @ObservationIgnored private var dirty = false

    public init(store: KeyValueStore, persistence: PersistenceMode = .immediate) {
        self.store = store
        self.mode = persistence
        if let s = store.load(LibrarySnapshot.self, key: key) {
            // Entries from the removed preview source would only be dead rows, so they are left behind.
            likedTracks = s.likedTracks.filter { !$0.isRetired }
            savedAlbums = s.savedAlbums.filter { $0.provider != .deezer }
            followedArtists = s.followedArtists.filter { $0.provider != .deezer }
            playlists = s.playlists.map { playlist in
                var kept = playlist
                kept.tracks = playlist.tracks.filter { !$0.isRetired }
                return kept
            }
            history = s.history.filter { !$0.track.isRetired }
            likedIDs = Set(likedTracks.map(\.id))
        }
    }

    private func snapshot() -> LibrarySnapshot {
        var s = LibrarySnapshot()
        s.likedTracks = likedTracks; s.savedAlbums = savedAlbums; s.followedArtists = followedArtists
        s.playlists = playlists; s.history = history
        return s
    }

    private func persist() {
        switch mode {
        case .immediate:
            try? store.save(snapshot(), key: key)
        case .debounced(let ms):
            dirty = true
            pendingWrite?.cancel()
            pendingWrite = Task { [weak self] in
                try? await Task.sleep(nanoseconds: UInt64(max(ms, 0)) * 1_000_000)
                guard !Task.isCancelled else { return }
                self?.writeInBackground()
            }
        }
    }

    private func writeInBackground() {
        guard dirty else { return }
        dirty = false
        let snap = UncheckedBox(snapshot()), store = store, key = key
        writeQueue.async { try? store.save(snap.value, key: key) }
    }

    /// Writes any pending change right now and waits for it. Cheap when nothing is pending.
    public func flush() {
        pendingWrite?.cancel(); pendingWrite = nil
        guard dirty else { writeQueue.sync {}; return }
        dirty = false
        let snap = snapshot(), store = store, key = key
        writeQueue.sync { try? store.save(snap, key: key) }
    }

    // MARK: Favorites

    public func isLiked(_ track: Track) -> Bool { likedIDs.contains(track.id) }

    @discardableResult
    public func toggleLike(_ track: Track) -> Bool {
        if likedIDs.remove(track.id) != nil {
            likedTracks.removeAll { $0.id == track.id }
            persist(); return false
        }
        likedIDs.insert(track.id)
        likedTracks.insert(track, at: 0)
        persist(); return true
    }

    public func isSaved(_ album: Album) -> Bool { savedAlbums.contains { $0.id == album.id } }
    public func toggleSaved(_ album: Album) {
        if let i = savedAlbums.firstIndex(where: { $0.id == album.id }) { savedAlbums.remove(at: i) } else { savedAlbums.insert(album, at: 0) }
        persist()
    }
    public func isFollowing(_ artist: Artist) -> Bool { followedArtists.contains { $0.id == artist.id } }
    public func toggleFollow(_ artist: Artist) {
        if let i = followedArtists.firstIndex(where: { $0.id == artist.id }) { followedArtists.remove(at: i) } else { followedArtists.insert(artist, at: 0) }
        persist()
    }

    // MARK: Playlists

    @discardableResult
    public func createPlaylist(name: String, details: String = "", tracks: [Track] = []) -> UserPlaylist {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let p = UserPlaylist(name: trimmed.isEmpty ? "New Playlist" : trimmed, details: details, tracks: tracks)
        playlists.insert(p, at: 0)
        persist()
        return p
    }

    public func playlist(_ id: UUID) -> UserPlaylist? { playlists.first { $0.id == id } }

    private func mutate(_ id: UUID, _ change: (inout UserPlaylist) -> Void) {
        guard let i = playlists.firstIndex(where: { $0.id == id }) else { return }
        change(&playlists[i])
        playlists[i].updatedAt = Date()
        persist()
    }

    public func renamePlaylist(_ id: UUID, to name: String) {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        mutate(id) { $0.name = t }
    }
    public func setDescription(_ id: UUID, _ text: String) { mutate(id) { $0.details = text } }
    public func setArtwork(_ id: UUID, filename: String?) { mutate(id) { $0.customArtworkFilename = filename } }
    public func deletePlaylist(_ id: UUID) { playlists.removeAll { $0.id == id }; persist() }

    /// Returns false if the track is already in the playlist and `allowDuplicates` is false.
    @discardableResult
    public func add(_ track: Track, to id: UUID, allowDuplicates: Bool = false) -> Bool {
        guard let p = playlist(id) else { return false }
        if !allowDuplicates && p.tracks.contains(track) { return false }
        mutate(id) { $0.tracks.append(track) }
        return true
    }
    public func add(_ tracks: [Track], to id: UUID) {
        mutate(id) { p in
            let have = Set(p.tracks.map(\.id))
            p.tracks += tracks.filter { !have.contains($0.id) }
        }
    }
    public func removeTracks(at offsets: [Int], from id: UUID) {
        mutate(id) { p in
            for i in Set(offsets).sorted(by: >) where p.tracks.indices.contains(i) { p.tracks.remove(at: i) }
        }
    }
    /// `to` is the final index of the moved item.
    public func moveTrack(in id: UUID, from: Int, to: Int) {
        mutate(id) { p in
            guard p.tracks.indices.contains(from), p.tracks.indices.contains(to) else { return }
            let t = p.tracks.remove(at: from)
            p.tracks.insert(t, at: to)
        }
    }

    // MARK: History

    public func recordPlay(_ track: Track, at date: Date = Date()) {
        guard recordsHistory else { return }
        history.insert(HistoryEntry(track: track, playedAt: date), at: 0)
        if history.count > Self.historyLimit { history.removeLast(history.count - Self.historyLimit) }
        persist()
    }
    public func clearHistory() { history = []; persist() }

    /// Distinct recently played tracks, newest first.
    public func recentTracks(limit: Int = 20) -> [Track] {
        var seen = Set<String>(); var out: [Track] = []
        for e in history where seen.insert(e.track.id).inserted { out.append(e.track); if out.count == limit { break } }
        return out
    }

    // MARK: Sorting / filtering

    public nonisolated static func sorted(_ tracks: [Track], by sort: LibrarySort) -> [Track] {
        switch sort {
        case .recentlyAdded: return tracks
        case .title: return tracks.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        case .artist: return tracks.sorted { $0.artistName.localizedCaseInsensitiveCompare($1.artistName) == .orderedAscending }
        }
    }
    public nonisolated static func filtered(_ tracks: [Track], matching text: String) -> [Track] {
        let q = text.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return tracks }
        return tracks.filter {
            $0.title.localizedCaseInsensitiveContains(q) || $0.artistName.localizedCaseInsensitiveContains(q)
                || ($0.albumTitle?.localizedCaseInsensitiveContains(q) ?? false)
        }
    }
}

/// Carries a value across a queue hop; the value is an immutable snapshot that is never touched again by the sender.
private struct UncheckedBox<T>: @unchecked Sendable { let value: T; init(_ v: T) { value = v } }
