import MoonCore
import Observation
import SwiftUI

struct StoredSettings: Codable {
    var accent: AccentTheme = .moon
    var hapticsEnabled = true
    var username = "Listener"
    var avatarFilename: String?
    var recordsHistory = true
    /// Optional so settings saved by earlier builds still decode.
    var theme: AppTheme?
}

@MainActor @Observable
final class AppSettings {
    @ObservationIgnored private let store: KeyValueStore
    private var values: StoredSettings

    init(store: KeyValueStore) {
        self.store = store
        values = store.load(StoredSettings.self, key: "settings") ?? StoredSettings()
        Haptics.enabled = values.hapticsEnabled
        ThemeStore.shared.current = values.theme ?? .moon
    }

    var theme: AppTheme {
        get { values.theme ?? .moon }
        set { values.theme = newValue; ThemeStore.shared.current = newValue; save() }
    }

    var accent: AccentTheme {
        get { values.accent }
        set { values.accent = newValue; save() }
    }
    var hapticsEnabled: Bool {
        get { values.hapticsEnabled }
        set { values.hapticsEnabled = newValue; Haptics.enabled = newValue; save() }
    }
    var username: String {
        get { values.username }
        set { values.username = newValue; save() }
    }
    var avatarFilename: String? {
        get { values.avatarFilename }
        set { values.avatarFilename = newValue; save() }
    }
    var recordsHistory: Bool {
        get { values.recordsHistory }
        set { values.recordsHistory = newValue; save() }
    }

    private func save() { try? store.save(values, key: "settings") }
}

/// Composition root: owns every long-lived service and wires them together.
@MainActor @Observable
final class AppModel {
    let store: JSONFileStore
    let settings: AppSettings
    let registry: ProviderRegistry
    let local: LocalFilesProvider
    let library: LibraryStore
    let playback: PlaybackController
    let search: SearchModel
    let recommendations: RecommendationService
    let lyrics = LRCLIBClient()
    let youtube = ProcessInfo.processInfo.arguments.contains("-UITestYouTube")
        ? YouTubeLookup(http: FixedYouTubeAnswer()) : YouTubeLookup()
    let youtubePlayer = YouTubeBackend()

    var selectedTab: AppTab = .home
    var isPlayerPresented = false
    /// Set while the user scrolls down, cleared on scrolling back up or changing screens.
    var isTabBarHidden = false
    /// Set by screens that take the whole display: the tab bar and the mini player both leave.
    var isChromeHidden = false
    /// Where the full player wants YouTube's player, in screen coordinates.
    var videoSlot: CGRect?
    var palette = ArtworkPalette.neutral
    /// Track currently being added to a playlist (drives the sheet).
    var trackToAdd: Track?
    var toast: String?
    /// Latest AVPlayer status line; surfaced only to UI tests through an accessibility value.
    var audioDebug = ""
    /// Bumped whenever the imported-files list changes so views that show it refresh.
    private(set) var localFilesRevision = 0

    @ObservationIgnored private let systemAudio = SystemAudio()
    @ObservationIgnored private let backend = AVPlayerBackend()
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var paletteURL: URL?
    @ObservationIgnored private var paletteTask: Task<Void, Never>?

    init() {
        CacheManager.configureURLCache()
        // UI tests launch with `-UITesting` and get an empty, throwaway data directory.
        let isUITesting = ProcessInfo.processInfo.arguments.contains("-UITesting")
        let support = (isUITesting
            ? FileManager.default.temporaryDirectory.appendingPathComponent("MoonFocusUITest-\(UUID().uuidString)", isDirectory: true)
            : FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0])
            .appendingPathComponent("MoonFocus", isDirectory: true)
        let files = support.appendingPathComponent("Files", isDirectory: true)
        try? FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
        LocalFileLocator.baseDirectory = files

        store = JSONFileStore(directory: support.appendingPathComponent("Data", isDirectory: true))
        settings = AppSettings(store: store)
        local = LocalFilesProvider(store: store)
        registry = ProviderRegistry([local, AudiusProvider()])
        library = LibraryStore(store: store, persistence: .debounced(milliseconds: 400))
        library.recordsHistory = settings.recordsHistory
        playback = PlaybackController(backend: RoutingBackend(audio: backend, video: youtubePlayer), resolver: registry)
        let reg = registry
        search = SearchModel(store: store) { q, scopes, limit in try await reg.search(q, scopes: scopes, limit: limit) }
        recommendations = RecommendationService(registry: registry)

        systemAudio.attach(to: playback)
        backend.onDebug = { [weak self] line in
            guard let self else { return }
            self.audioDebug = String((self.audioDebug + " | " + line).suffix(600))
        }
        playback.onTrackStarted = { [weak self] track in self?.library.recordPlay(track) }
        playback.onQueueChanged = { [weak self] in self?.persistPlayback() }
        if let snap = store.load(PlaybackSnapshot.self, key: "playback") { playback.restore(snap) }
        updatePalette()
        if ProcessInfo.processInfo.arguments.contains("-UITestTone") { Task { await seedUITestTone() } }
    }

    /// UI tests only: imports a generated sine tone through the real "My Files" import path, so playback,
    /// the mini player and the full player can be exercised without depending on network streaming.
    /// Long enough that a slow CI simulator cannot reach the end of the track in the middle of a test.
    private func seedUITestTone() async {
        let rate = 8000, seconds = 180, count = rate * seconds
        var pcm = Data(capacity: count * 2)
        for i in 0..<count {
            let v = Int16(8000 * sin(2 * Double.pi * 440 * Double(i) / Double(rate)))
            withUnsafeBytes(of: v.littleEndian) { pcm.append(contentsOf: $0) }
        }
        func le32(_ n: Int) -> [UInt8] { (0..<4).map { UInt8((n >> (8 * $0)) & 0xFF) } }
        func le16(_ n: Int) -> [UInt8] { (0..<2).map { UInt8((n >> (8 * $0)) & 0xFF) } }
        var wav = Data("RIFF".utf8); wav.append(contentsOf: le32(36 + pcm.count)); wav.append(Data("WAVEfmt ".utf8))
        wav.append(contentsOf: le32(16)); wav.append(contentsOf: le16(1)); wav.append(contentsOf: le16(1))
        wav.append(contentsOf: le32(rate)); wav.append(contentsOf: le32(rate * 2)); wav.append(contentsOf: le16(2)); wav.append(contentsOf: le16(16))
        wav.append(Data("data".utf8)); wav.append(contentsOf: le32(pcm.count)); wav.append(pcm)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("UITest Tone.wav")
        guard (try? wav.write(to: url)) != nil else { return }
        await importFiles([url])
    }

    // MARK: Playback state

    func persistPlayback() {
        if let snap = playback.snapshot() { try? store.save(snap, key: "playback") } else { store.remove(key: "playback") }
    }

    func scenePhaseChanged(_ phase: ScenePhase) {
        if phase != .active { persistPlayback(); library.flush() }
    }

    func setRecordsHistory(_ on: Bool) {
        settings.recordsHistory = on
        library.recordsHistory = on
    }

    // MARK: Convenience actions used across screens

    func play(_ tracks: [Track], startAt: Int = 0, shuffle: Bool = false) {
        let playable = tracks.filter(\.isPlayable)
        guard !playable.isEmpty else { showToast("None of these tracks can be played."); return }
        // Keep the tapped track as the start even if unplayable neighbours were filtered out.
        let start = tracks.indices.contains(startAt) ? playable.firstIndex(of: tracks[startAt]) ?? 0 : 0
        playback.play(tracks: playable, startAt: start, shuffle: shuffle)
        Haptics.medium()
    }

    func play(_ track: Track, in list: [Track]) {
        guard track.isPlayable else { showToast("“\(track.title)” isn't available to play."); return }
        play(list, startAt: list.firstIndex(of: track) ?? 0)
    }

    func toggleLike(_ track: Track) {
        let liked = library.toggleLike(track)
        Haptics.success()
        showToast(liked ? "Added to Liked Songs" : "Removed from Liked Songs")
    }

    func showToast(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if !Task.isCancelled { self?.toast = nil }
        }
    }

    /// Imported files, observable: reading it registers a dependency on `localFilesRevision`.
    var localTracks: [Track] { _ = localFilesRevision; return local.tracks }

    func removeLocal(_ track: Track) {
        local.remove(track)
        localFilesRevision += 1
    }

    func importFiles(_ urls: [URL]) async {
        let report = await local.importFiles(urls)
        localFilesRevision += 1
        if report.failed.isEmpty { showToast("Imported \(report.imported) file\(report.imported == 1 ? "" : "s")") }
        else { showToast("Imported \(report.imported), couldn't read \(report.failed.count)") }
    }

    /// Re-derives the player tint from whatever is current.
    func updatePalette() {
        let url = playback.current?.artworkURL
        guard url != paletteURL else { return }
        paletteURL = url
        guard let url else { palette = .neutral; return }
        paletteTask?.cancel()
        paletteTask = Task {
            guard let image = await ImageLoader.shared.image(for: url, maxPixel: 48), !Task.isCancelled, paletteURL == url else { return }
            let p = ArtworkPalette.extract(from: image)
            withAnimation(.easeInOut(duration: 0.6)) { palette = p }
        }
    }

    // Artwork helpers
    func artworkURL(for playlist: UserPlaylist) -> URL? {
        playlist.customArtworkFilename.map { LocalFileLocator.url(forFilename: $0) }
    }

    func saveImageData(_ data: Data, name: String) -> String? {
        guard let image = UIImage(data: data), let jpeg = image.jpegData(compressionQuality: 0.85) else { return nil }
        let filename = "\(name)-\(UUID().uuidString.prefix(6)).jpg"
        do { try jpeg.write(to: LocalFileLocator.baseDirectory.appendingPathComponent(filename)); return filename }
        catch { return nil }
    }
}

// MARK: - Loading helper

enum LoadState<T> {
    case idle, loading
    case loaded(T)
    case failed(String)

    var value: T? { if case .loaded(let v) = self { return v }; return nil }
    var isLoading: Bool { if case .loading = self { return true }; return false }
    var error: String? { if case .failed(let m) = self { return m }; return nil }
}

extension AppModel {
    /// First provider that can serve catalogue content (charts, artist pages, ...).
    func provider(with capability: ProviderCapabilities) -> MusicProvider? {
        registry.providers(with: capability).first
    }
}
