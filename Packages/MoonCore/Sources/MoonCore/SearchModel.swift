import Foundation
import Observation

public enum SearchState: Equatable, Sendable {
    case idle, loading
    case loaded(SearchResults)
    case failed(String)
}

public typealias SearchFunction = @Sendable (String, Set<SearchScope>, Int) async throws -> SearchResults

@MainActor @Observable
public final class SearchModel {
    public private(set) var query = ""
    public private(set) var state: SearchState = .idle
    public private(set) var recents: [String] = []
    /// nil = all categories.
    public var scope: SearchScope?

    @ObservationIgnored private let search: SearchFunction
    @ObservationIgnored private let store: KeyValueStore
    @ObservationIgnored private let debounce: UInt64
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let historyKey = "searchHistory"
    public static let maxRecents = 15

    public init(store: KeyValueStore, debounceMilliseconds: UInt64 = 300, search: @escaping SearchFunction) {
        self.search = search
        self.store = store
        self.debounce = debounceMilliseconds * 1_000_000
        self.recents = store.load([String].self, key: historyKey) ?? []
    }

    /// Call on every keystroke. Cancels the previous in-flight request.
    public func updateQuery(_ text: String) {
        query = text
        task?.cancel()
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { state = .idle; return }
        state = .loading
        task = Task { [weak self, search, debounce] in
            do {
                try await Task.sleep(nanoseconds: debounce)
                let r = try await search(q, Set(SearchScope.allCases), 25)
                try Task.checkCancellation()
                self?.state = .loaded(r)
            } catch is CancellationError {
                return
            } catch {
                guard !Task.isCancelled else { return }
                self?.state = .failed(error.localizedDescription)
            }
        }
    }

    /// Re-runs the current query immediately (e.g. "Try again").
    public func retry() { updateQuery(query) }

    /// Records the query in history (call when the user submits or opens a result).
    public func commit(_ text: String? = nil) {
        let q = (text ?? query).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        recents.removeAll { $0.caseInsensitiveCompare(q) == .orderedSame }
        recents.insert(q, at: 0)
        if recents.count > Self.maxRecents { recents.removeLast(recents.count - Self.maxRecents) }
        try? store.save(recents, key: historyKey)
    }

    public func removeRecent(_ text: String) {
        recents.removeAll { $0 == text }
        try? store.save(recents, key: historyKey)
    }
    public func clearRecents() { recents = []; store.remove(key: historyKey) }

    /// History entries that start with / contain what the user is typing.
    public func suggestions(for text: String) -> [String] {
        let q = text.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return recents }
        return recents.filter { $0.localizedCaseInsensitiveContains(q) && $0.caseInsensitiveCompare(q) != .orderedSame }
    }
}
