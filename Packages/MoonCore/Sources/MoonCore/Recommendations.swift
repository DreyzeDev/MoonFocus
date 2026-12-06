import Foundation

public struct Mix: Identifiable, Hashable, Sendable {
    public let id: String
    public let title: String
    public let subtitle: String
    public let artworkURL: URL?
    public let tracks: [Track]
    public init(id: String, title: String, subtitle: String, artworkURL: URL?, tracks: [Track]) {
        self.id = id; self.title = title; self.subtitle = subtitle; self.artworkURL = artworkURL; self.tracks = tracks
    }
    public static func == (l: Mix, r: Mix) -> Bool { l.id == r.id }
    public func hash(into h: inout Hasher) { h.combine(id) }
}

/// Builds "made for you" mixes from what the user actually listens to / likes.
/// There is no machine-learning here: seeds are the most-played artists, expanded through the
/// provider's own top-tracks and related-artist endpoints.
public struct RecommendationService: Sendable {
    private let registry: ProviderRegistry
    public init(registry: ProviderRegistry) { self.registry = registry }

    public static func seedArtists(liked: [Track], history: [HistoryEntry], limit: Int) -> [(provider: ProviderID, artistID: String, name: String)] {
        var counts: [String: (ProviderID, String, String, Int)] = [:]
        func add(_ t: Track, weight: Int) {
            guard let aid = t.artistID else { return }
            let k = "\(t.provider):\(aid)"
            var e = counts[k] ?? (t.provider, aid, t.artistName, 0); e.3 += weight; counts[k] = e
        }
        liked.forEach { add($0, weight: 3) }
        history.forEach { add($0.track, weight: 1) }
        return counts.values.sorted { $0.3 != $1.3 ? $0.3 > $1.3 : $0.2 < $1.2 }
            .prefix(limit).map { ($0.0, $0.1, $0.2) }
    }

    public func personalMixes(liked: [Track], history: [HistoryEntry], count: Int = 3) async -> [Mix] {
        let seeds = Self.seedArtists(liked: liked, history: history, limit: count)
        var mixes: [(Int, Mix)] = []
        await withTaskGroup(of: (Int, Mix?).self) { group in
            for (i, seed) in seeds.enumerated() {
                group.addTask { (i, await self.buildMix(seed: seed)) }
            }
            for await (i, m) in group { if let m { mixes.append((i, m)) } }
        }
        return mixes.sorted { $0.0 < $1.0 }.map(\.1)
    }

    func buildMix(seed: (provider: ProviderID, artistID: String, name: String)) async -> Mix? {
        guard let p = registry.provider(seed.provider) else { return nil }
        guard let own = try? await p.topTracks(artistID: seed.artistID, limit: 12), !own.isEmpty else { return nil }
        var related: [Track] = []
        if let artists = try? await p.relatedArtists(id: seed.artistID) {
            for a in artists.prefix(4) {
                if let t = try? await p.topTracks(artistID: a.remoteID, limit: 5) { related += t }
            }
        }
        // Interleave: roughly one related track after every two from the seed artist.
        var out: [Track] = []; var seen = Set<String>()
        var o = own.makeIterator(); var r = related.makeIterator()
        while out.count < 40 {
            var drawn = false
            for _ in 0..<2 {
                if let t = o.next() { drawn = true; if seen.insert(t.id).inserted { out.append(t) } }
            }
            if let t = r.next() { drawn = true; if seen.insert(t.id).inserted { out.append(t) } }
            if !drawn { break }
        }
        let playable = out.filter(\.isPlayable)
        guard !playable.isEmpty else { return nil }
        return Mix(id: "mix:\(seed.provider):\(seed.artistID)", title: "\(seed.name) Mix",
                   subtitle: "Because you listen to \(seed.name)", artworkURL: playable.first?.artworkURL, tracks: playable)
    }
}
