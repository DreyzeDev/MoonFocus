import Foundation

public struct LyricLine: Hashable, Sendable {
    public let time: TimeInterval
    public let text: String
    public init(time: TimeInterval, text: String) { self.time = time; self.text = text }
}

public enum Lyrics: Equatable, Sendable {
    case synced([LyricLine])
    case plain(String)
    case instrumental
    case unavailable
}

public enum LRCParser {
    /// Parses `[mm:ss.xx] text` lines. Supports several timestamps per line and the `[offset:ms]` tag.
    /// Metadata tags (`[ar:]`, `[ti:]`, …) are ignored. Result is sorted by time.
    public static func parse(_ text: String) -> [LyricLine] {
        var offset: TimeInterval = 0
        var lines: [LyricLine] = []
        for raw in text.components(separatedBy: .newlines) {
            var rest = Substring(raw.trimmingCharacters(in: .whitespaces))
            var stamps: [TimeInterval] = []
            while rest.first == "[", let close = rest.firstIndex(of: "]") {
                let tag = String(rest[rest.index(after: rest.startIndex)..<close])
                rest = rest[rest.index(after: close)...]
                if let t = timestamp(tag) { stamps.append(t) }
                else if tag.lowercased().hasPrefix("offset:"), let ms = Double(tag.dropFirst(7).trimmingCharacters(in: .whitespaces)) {
                    offset = ms / 1000
                }
            }
            guard !stamps.isEmpty else { continue }
            let body = rest.trimmingCharacters(in: .whitespaces)
            stamps.forEach { lines.append(LyricLine(time: $0, text: body)) }
        }
        // LRC offset: positive value makes lyrics appear earlier.
        return lines.map { LyricLine(time: max(0, $0.time - offset), text: $0.text) }.sorted { $0.time < $1.time }
    }

    static func timestamp(_ tag: String) -> TimeInterval? {
        let parts = tag.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, let m = Double(parts[0]), let s = Double(parts[1]), m >= 0, s >= 0 else { return nil }
        return m * 60 + s
    }

    /// Index of the line being sung at `time`, or nil before the first line.
    public static func currentIndex(in lines: [LyricLine], at time: TimeInterval) -> Int? {
        var lo = 0, hi = lines.count - 1, found: Int?
        while lo <= hi {
            let mid = (lo + hi) / 2
            if lines[mid].time <= time { found = mid; lo = mid + 1 } else { hi = mid - 1 }
        }
        return found
    }
}

/// LRCLIB (lrclib.net): a free, community lyrics database with an open API. Returns time-synced
/// lyrics only when the database has them; nothing is generated or guessed here.
public struct LRCLIBClient: Sendable {
    private let http: HTTPClient
    private let base: URL

    public init(http: HTTPClient = URLSessionHTTPClient(), base: URL = URL(string: "https://lrclib.net")!) {
        self.http = http; self.base = base
    }

    struct Entry: Decodable {
        let duration: Double?
        let instrumental: Bool?
        let plainLyrics: String?
        let syncedLyrics: String?
    }

    public func lyrics(for track: Track) async throws -> Lyrics {
        var comps = URLComponents(url: base.appendingPathComponent("api/get"), resolvingAgainstBaseURL: false)!
        var items = [URLQueryItem(name: "track_name", value: track.title), URLQueryItem(name: "artist_name", value: track.artistName)]
        if let album = track.albumTitle { items.append(URLQueryItem(name: "album_name", value: album)) }
        if track.duration > 0 { items.append(URLQueryItem(name: "duration", value: String(Int(track.duration.rounded())))) }
        comps.queryItems = items
        if let e: Entry = try await fetch(comps.url!) { return Self.map(e) }

        // Exact lookup missed (e.g. album/duration differ): fall back to a looser search.
        var s = URLComponents(url: base.appendingPathComponent("api/search"), resolvingAgainstBaseURL: false)!
        s.queryItems = [URLQueryItem(name: "track_name", value: track.title), URLQueryItem(name: "artist_name", value: track.artistName)]
        guard let list: [Entry] = try await fetch(s.url!) else { return .unavailable }
        let close = list.filter { track.duration <= 0 || abs(($0.duration ?? 0) - track.duration) <= 4 }
        if let best = close.first(where: { $0.syncedLyrics?.isEmpty == false }) ?? close.first(where: { $0.plainLyrics?.isEmpty == false }) {
            return Self.map(best)
        }
        return .unavailable
    }

    static func map(_ e: Entry) -> Lyrics {
        if let s = e.syncedLyrics, !s.isEmpty {
            let lines = LRCParser.parse(s)
            if !lines.isEmpty { return .synced(lines) }
        }
        if let p = e.plainLyrics, !p.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return .plain(p) }
        return e.instrumental == true ? .instrumental : .unavailable
    }

    private func fetch<T: Decodable>(_ url: URL) async throws -> T? {
        var r = URLRequest(url: url)
        r.timeoutInterval = 15
        r.setValue("MoonFocus/1.0", forHTTPHeaderField: "User-Agent")
        let (data, resp) = try await http.data(for: r)
        if resp.statusCode == 404 { return nil }
        guard (200..<300).contains(resp.statusCode) else { throw ProviderError.http(resp.statusCode) }
        do { return try JSONDecoder().decode(T.self, from: data) } catch { throw ProviderError.decoding(String(describing: error)) }
    }
}
