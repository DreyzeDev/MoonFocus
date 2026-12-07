import AVFoundation
import Foundation
import MoonCore

/// The user's own audio files, copied into the app's sandbox. Full-length, offline, no licensing issues.
final class LocalFilesProvider: MusicProvider, @unchecked Sendable {
    let id: ProviderID = .local
    let displayName = "My Files"
    let capabilities: ProviderCapabilities = [.search, .fullPlayback]
    let limitationsSummary = "Audio files you import yourself (MP3, M4A, AAC, WAV, FLAC where supported by iOS). Plays in full, works offline."

    private let store: KeyValueStore
    private let key = "localTracks"
    private let lock = NSLock()
    private var _tracks: [Track]

    init(store: KeyValueStore) {
        self.store = store
        self._tracks = store.load([Track].self, key: key) ?? []
    }

    var tracks: [Track] { lock.lock(); defer { lock.unlock() }; return _tracks }

    private func mutate(_ change: (inout [Track]) -> Void) {
        lock.lock(); change(&_tracks); let snapshot = _tracks; lock.unlock()
        try? store.save(snapshot, key: key)
    }

    // MARK: MusicProvider

    func isFresh(_ track: Track) -> Bool { true }

    func search(_ query: String, scopes: Set<SearchScope>, limit: Int) async throws -> SearchResults {
        guard scopes.contains(.tracks) else { return SearchResults() }
        return SearchResults(tracks: Array(LibraryStore.filtered(tracks, matching: query).prefix(limit)))
    }

    func track(id: String) async throws -> Track {
        guard let t = tracks.first(where: { $0.remoteID == id }) else { throw ProviderError.notFound }
        return t
    }

    // MARK: Importing

    struct ImportReport { var imported = 0; var failed: [String] = [] }

    func importFiles(_ urls: [URL]) async -> ImportReport {
        var report = ImportReport()
        for url in urls {
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let track = try await importOne(url)
                mutate { $0.insert(track, at: 0) }
                report.imported += 1
            } catch {
                report.failed.append(url.lastPathComponent)
            }
        }
        return report
    }

    private func importOne(_ source: URL) async throws -> Track {
        let ext = source.pathExtension.lowercased()
        let name = UUID().uuidString + (ext.isEmpty ? "" : ".\(ext)")
        let dest = LocalFileLocator.baseDirectory.appendingPathComponent(name)
        try FileManager.default.copyItem(at: source, to: dest)
        // Anything that fails after the copy must not leave an orphaned file in the sandbox.
        do { return try await describe(dest, name: name, source: source) }
        catch { try? FileManager.default.removeItem(at: dest); throw error }
    }

    private func describe(_ dest: URL, name: String, source: URL) async throws -> Track {
        let asset = AVURLAsset(url: dest)
        let (isPlayable, duration, metadata) = try await asset.load(.isPlayable, .duration, .commonMetadata)
        guard isPlayable else {
            try? FileManager.default.removeItem(at: dest)
            throw ProviderError.trackUnavailable
        }
        func string(_ identifier: AVMetadataIdentifier) async -> String? {
            guard let item = AVMetadataItem.metadataItems(from: metadata, filteredByIdentifier: identifier).first else { return nil }
            return try? await item.load(.stringValue)
        }
        let title = await string(.commonIdentifierTitle) ?? source.deletingPathExtension().lastPathComponent
        let artist = await string(.commonIdentifierArtist) ?? "Unknown Artist"
        let album = await string(.commonIdentifierAlbumName)

        var artworkURL: URL?
        if let item = AVMetadataItem.metadataItems(from: metadata, filteredByIdentifier: .commonIdentifierArtwork).first,
           let data = try? await item.load(.dataValue) {
            let artName = name + ".art"
            try? data.write(to: LocalFileLocator.baseDirectory.appendingPathComponent(artName))
            artworkURL = LocalFileLocator.url(forFilename: artName)
        }
        return Track(provider: .local, remoteID: name, title: title, artistName: artist, albumTitle: album,
                     artworkURL: artworkURL, duration: duration.isNumeric ? duration.seconds : 0,
                     streamURL: LocalFileLocator.url(forFilename: name), rights: .full, resolvedAt: Date())
    }

    func remove(_ track: Track) {
        mutate { $0.removeAll { $0.id == track.id } }
        let base = LocalFileLocator.baseDirectory
        try? FileManager.default.removeItem(at: base.appendingPathComponent(track.remoteID))
        try? FileManager.default.removeItem(at: base.appendingPathComponent(track.remoteID + ".art"))
    }
}
