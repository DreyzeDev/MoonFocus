import Foundation

public enum RepeatMode: String, Codable, Sendable, CaseIterable {
    case off, all, one
    public var next: RepeatMode {
        switch self { case .off: return .all; case .all: return .one; case .one: return .off }
    }
}

/// Pure value-type queue. `order` is the play order; `original` is the user's order (used to undo shuffle).
public struct PlayQueue: Codable, Equatable, Sendable {
    public private(set) var original: [Track] = []
    public private(set) var order: [Track] = []
    public private(set) var index: Int?
    public private(set) var isShuffled = false
    public var repeatMode: RepeatMode = .off

    public init() {}

    public var current: Track? {
        guard let i = index, order.indices.contains(i) else { return nil }
        return order[i]
    }
    public var played: [Track] { guard let i = index else { return [] }; return Array(order[..<i]) }
    public var upNext: [Track] { guard let i = index, i + 1 <= order.count else { return [] }; return Array(order[(i + 1)...]) }
    public var isEmpty: Bool { order.isEmpty }
    public var hasNext: Bool { guard let i = index else { return false }; return i + 1 < order.count || (repeatMode == .all && !order.isEmpty) }

    // MARK: Setting

    public mutating func set<G: RandomNumberGenerator>(tracks: [Track], startAt: Int = 0, shuffle: Bool, using g: inout G) {
        original = tracks
        guard !tracks.isEmpty else { order = []; index = nil; isShuffled = shuffle; return }
        let start = min(max(startAt, 0), tracks.count - 1)
        isShuffled = shuffle
        if shuffle {
            var rest = tracks
            let first = rest.remove(at: start)
            rest.shuffle(using: &g)
            order = [first] + rest
            index = 0
        } else {
            order = tracks
            index = start
        }
    }

    public mutating func set(tracks: [Track], startAt: Int = 0, shuffle: Bool = false) {
        var g = SystemRandomNumberGenerator()
        set(tracks: tracks, startAt: startAt, shuffle: shuffle, using: &g)
    }

    public mutating func setShuffle<G: RandomNumberGenerator>(_ on: Bool, using g: inout G) {
        guard on != isShuffled else { return }
        isShuffled = on
        guard let i = index, let cur = current else { return }
        if on {
            var rest = Array(order[(i + 1)...])
            rest.shuffle(using: &g)
            order = Array(order[...i]) + rest
        } else {
            order = original
            index = original.firstIndex(of: cur) ?? 0
        }
    }

    public mutating func setShuffle(_ on: Bool) {
        var g = SystemRandomNumberGenerator()
        setShuffle(on, using: &g)
    }

    // MARK: Navigation

    /// Moves forward. Returns the new current track, or nil if the queue has finished (index unchanged).
    @discardableResult
    public mutating func advance(userInitiated: Bool) -> Track? {
        guard let i = index else { return nil }
        if repeatMode == .one && !userInitiated { return current }
        if i + 1 < order.count { index = i + 1; return current }
        if repeatMode != .off { index = 0; return current }
        return nil
    }

    /// Moves back. At the start of the queue it stays on the first track (or wraps with repeat-all).
    @discardableResult
    public mutating func retreat() -> Track? {
        guard let i = index else { return nil }
        if i > 0 { index = i - 1 } else if repeatMode == .all, order.count > 1 { index = order.count - 1 }
        return current
    }

    @discardableResult
    public mutating func jump(toOrderIndex i: Int) -> Track? {
        guard order.indices.contains(i) else { return nil }
        index = i
        return current
    }

    // MARK: Editing

    public mutating func playNext(_ track: Track) {
        guard let i = index else { set(tracks: [track]); return }
        order.insert(track, at: i + 1)
        if isShuffled {
            if let cur = current, let o = original.firstIndex(of: cur) { original.insert(track, at: o + 1) } else { original.append(track) }
        } else { original = order }
    }

    public mutating func append(_ track: Track) {
        guard index != nil else { set(tracks: [track]); return }
        order.append(track)
        if isShuffled { original.append(track) } else { original = order }
    }

    /// Removes the item at `orderIndex`. The currently playing item can't be removed here.
    @discardableResult
    public mutating func remove(orderIndex i: Int) -> Bool {
        guard order.indices.contains(i), i != index else { return false }
        let removed = order.remove(at: i)
        if let cur = index, i < cur { index = cur - 1 }
        if isShuffled {
            if let o = original.firstIndex(of: removed) { original.remove(at: o) }
        } else { original = order }
        return true
    }

    /// Reorders within "Up Next". `from`/`to` are offsets into `upNext`; `to` is the final position.
    public mutating func moveUpNext(from: Int, to: Int) {
        guard let i = index else { return }
        let base = i + 1
        let count = order.count - base
        guard from >= 0, from < count, to >= 0, to < count, from != to else { return }
        let item = order.remove(at: base + from)
        order.insert(item, at: base + to)
        if !isShuffled { original = order }
    }

    public mutating func clearUpNext() {
        guard let i = index else { return }
        let removed = Set(order[(i + 1)...].map(\.id))
        order = Array(order[...i])
        original = isShuffled ? original.filter { !removed.contains($0.id) || $0 == current } : order
    }
}
