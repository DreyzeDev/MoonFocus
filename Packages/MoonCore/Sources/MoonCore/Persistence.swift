import Foundation

/// Simple atomic JSON persistence. Corrupt files are quarantined rather than silently discarded.
public protocol KeyValueStore: Sendable {
    func load<T: Decodable>(_ type: T.Type, key: String) -> T?
    func save<T: Encodable>(_ value: T, key: String) throws
    func remove(key: String)
}

public final class JSONFileStore: KeyValueStore, @unchecked Sendable {
    private let directory: URL
    private let lock = NSLock()

    public init(directory: URL) {
        self.directory = directory
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    private func url(_ key: String) -> URL { directory.appendingPathComponent(key).appendingPathExtension("json") }

    public func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        lock.lock(); defer { lock.unlock() }
        let u = url(key)
        guard let data = try? Data(contentsOf: u) else { return nil }
        do { return try JSONDecoder.moon.decode(T.self, from: data) }
        catch {
            let bad = u.deletingPathExtension().appendingPathExtension("corrupt.json")
            try? FileManager.default.removeItem(at: bad)
            try? FileManager.default.moveItem(at: u, to: bad)
            return nil
        }
    }

    public func save<T: Encodable>(_ value: T, key: String) throws {
        lock.lock(); defer { lock.unlock() }
        let data = try JSONEncoder.moon.encode(value)
        try data.write(to: url(key), options: .atomic)
    }

    public func remove(key: String) {
        lock.lock(); defer { lock.unlock() }
        try? FileManager.default.removeItem(at: url(key))
    }
}

/// In-memory store for tests and previews.
public final class MemoryStore: KeyValueStore, @unchecked Sendable {
    private var items: [String: Data] = [:]
    private let lock = NSLock()
    public init() {}
    public func load<T: Decodable>(_ type: T.Type, key: String) -> T? {
        lock.lock(); defer { lock.unlock() }
        return items[key].flatMap { try? JSONDecoder.moon.decode(T.self, from: $0) }
    }
    public func save<T: Encodable>(_ value: T, key: String) throws {
        let d = try JSONEncoder.moon.encode(value)
        lock.lock(); items[key] = d; lock.unlock()
    }
    public func remove(key: String) { lock.lock(); items[key] = nil; lock.unlock() }
}

extension JSONEncoder {
    static var moon: JSONEncoder { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e }
}
extension JSONDecoder {
    static var moon: JSONDecoder { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }
}
