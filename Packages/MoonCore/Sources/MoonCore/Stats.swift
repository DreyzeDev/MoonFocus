import Foundation

public struct ListeningStats: Sendable, Equatable {
    public var totalPlays: Int
    public var totalListeningSeconds: TimeInterval
    public var topArtists: [(name: String, id: String?, plays: Int)]
    public var topTracks: [(track: Track, plays: Int)]

    public static func == (l: ListeningStats, r: ListeningStats) -> Bool {
        l.totalPlays == r.totalPlays && l.totalListeningSeconds == r.totalListeningSeconds
            && l.topArtists.map(\.name) == r.topArtists.map(\.name) && l.topTracks.map(\.track) == r.topTracks.map(\.track)
    }

    /// Note: listening time is approximated from each track's duration (preview clips count as their clip length).
    public static func compute(from history: [HistoryEntry], since: Date? = nil, topCount: Int = 5) -> ListeningStats {
        let entries = since.map { d in history.filter { $0.playedAt >= d } } ?? history
        var artistCounts: [String: (name: String, id: String?, plays: Int)] = [:]
        var trackCounts: [String: (track: Track, plays: Int)] = [:]
        var seconds: TimeInterval = 0
        for e in entries {
            let t = e.track
            seconds += t.rights == .preview ? min(t.duration, 30) : t.duration
            let key = t.artistID.map { "\(t.provider):\($0)" } ?? t.artistName.lowercased()
            var a = artistCounts[key] ?? (t.artistName, t.artistID, 0); a.plays += 1; artistCounts[key] = a
            var c = trackCounts[t.id] ?? (t, 0); c.plays += 1; trackCounts[t.id] = c
        }
        let artists = artistCounts.values.sorted { $0.plays != $1.plays ? $0.plays > $1.plays : $0.name < $1.name }
        let tracks = trackCounts.values.sorted { $0.plays != $1.plays ? $0.plays > $1.plays : $0.track.title < $1.track.title }
        return ListeningStats(totalPlays: entries.count, totalListeningSeconds: seconds,
                              topArtists: Array(artists.prefix(topCount)), topTracks: Array(tracks.prefix(topCount)))
    }
}
