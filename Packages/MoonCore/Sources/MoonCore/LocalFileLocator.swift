import Foundation

/// App containers can move between launches/updates, so user-imported files are referenced with
/// a stable `moonlocal://<filename>` URL and resolved against the current base directory at use time.
public enum LocalFileLocator {
    public static let scheme = "moonlocal"
    public static var baseDirectory: URL = FileManager.default.temporaryDirectory

    public static func url(forFilename name: String) -> URL {
        var c = URLComponents()
        c.scheme = scheme
        c.host = "file"
        c.path = "/" + name
        return c.url!
    }

    /// Returns a real file URL for `moonlocal://` URLs; any other URL is returned unchanged.
    public static func resolve(_ url: URL) -> URL {
        guard url.scheme == scheme else { return url }
        return baseDirectory.appendingPathComponent(url.lastPathComponent)
    }
}
