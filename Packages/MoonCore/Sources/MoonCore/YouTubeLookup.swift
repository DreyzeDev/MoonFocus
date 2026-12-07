import Foundation

public struct YouTubeVideo: Decodable, Identifiable, Equatable, Sendable {
    public let videoId: String
    public let title: String
    public let channel: String
    public let durationSec: Int

    public var id: String { videoId }
    public var thumbnailURL: URL? { URL(string: "https://i.ytimg.com/vi/\(videoId)/mqdefault.jpg") }
}

public enum YouTubeLookupError: Error, LocalizedError, Equatable {
    case dailyLimit
    case unavailable

    public var errorDescription: String? {
        switch self {
        case .dailyLimit: return "Today's YouTube search limit is used up. Try again tomorrow."
        case .unavailable: return "YouTube search isn't available right now."
        }
    }
}

/// Searches YouTube through the MoonFocus server. The API key lives on that server, never in the app.
/// Videos are only ever played in YouTube's own embedded player.
public struct YouTubeLookup: Sendable {
    private let http: HTTPClient
    private let endpoint: URL

    public init(http: HTTPClient = URLSessionHTTPClient(),
                endpoint: URL = URL(string: "https://moonfocus.moonfacet.com/api/youtube")!) {
        self.http = http
        self.endpoint = endpoint
    }

    private struct Answer: Decodable { let videos: [YouTubeVideo] }

    public func search(_ query: String) async throws -> [YouTubeVideo] {
        var components = URLComponents(url: endpoint, resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "q", value: query)]
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 20
        let (data, response) = try await http.data(for: request)
        if response.statusCode == 429 { throw YouTubeLookupError.dailyLimit }
        guard response.statusCode == 200, let answer = try? JSONDecoder().decode(Answer.self, from: data) else {
            throw YouTubeLookupError.unavailable
        }
        // The id is placed into the player page, so only YouTube's id alphabet is accepted.
        return answer.videos.filter { Self.isVideoID($0.videoId) }
    }

    static func isVideoID(_ id: String) -> Bool {
        id.count == 11 && id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
    }
}
