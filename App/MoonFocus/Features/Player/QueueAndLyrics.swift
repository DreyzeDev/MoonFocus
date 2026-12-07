import MoonCore
import SwiftUI

struct QueueView: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        let pb = app.playback
        let q = pb.queue
        let base = (q.index ?? -1) + 1
        List {
            if !q.played.isEmpty {
                Section("Played") {
                    ForEach(Array(q.played.enumerated()), id: \.offset) { i, t in
                        row(t).onTapGesture { pb.jump(toOrderIndex: i) }
                            .listRowBackground(Color.clear)
                            .deleteDisabled(true).moveDisabled(true)
                    }
                }
            }
            if let cur = q.current {
                Section("Now playing") {
                    row(cur, highlighted: true).listRowBackground(Color.clear).deleteDisabled(true).moveDisabled(true)
                }
            }
            Section {
                if q.upNext.isEmpty {
                    Text("Nothing queued. Use “Play Next” or “Add to Queue” on any track.").font(AppFont.subhead).foregroundStyle(Theme.textSecondary)
                        .listRowBackground(Color.clear)
                }
                ForEach(Array(q.upNext.enumerated()), id: \.offset) { i, t in
                    HStack {
                        row(t).onTapGesture { pb.jump(toOrderIndex: base + i) }
                        Button { pb.removeFromQueue(orderIndex: base + i) } label: {
                            Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(Theme.textSecondary).frame(width: 32, height: 32)
                        }
                        .buttonStyle(.plain).accessibilityLabel("Remove \(t.title) from queue")
                    }
                    .listRowBackground(Color.clear)
                    .deleteDisabled(true)
                }
                .onMove { from, to in
                    guard let f = from.first else { return }
                    pb.moveUpNext(from: f, to: to > f ? to - 1 : to)
                }
            } header: {
                HStack {
                    Text("Up next")
                    Spacer()
                    if !q.upNext.isEmpty { Button("Clear") { pb.clearUpNext() }.font(AppFont.caption) }
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.editMode, .constant(.active))
    }

    private func row(_ t: Track, highlighted: Bool = false) -> some View {
        HStack(spacing: Spacing.m) {
            ArtworkView(url: t.artworkURL, cornerRadius: Radius.s, pixelSize: 44).frame(width: 44, height: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(t.title).font(AppFont.body).foregroundStyle(highlighted ? Color.accentColor : Theme.textPrimary).lineLimit(1)
                Text(t.artistName).font(AppFont.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

@MainActor @Observable
final class LyricsModel {
    var state: LoadState<Lyrics> = .idle
    private(set) var loadedTrackID: String?
    /// Answers survive closing and reopening the Lyrics page (the model is recreated each time), so toggling
    /// the page does not repeat the request. Only definite answers are kept, never errors.
    private static var cache: [String: Lyrics] = [:]
    private static var cacheOrder: [String] = []

    func load(for track: Track, using client: LRCLIBClient) async {
        guard loadedTrackID != track.id || state.value == nil else { return }
        loadedTrackID = track.id
        if let fixture = Self.uiTestLyrics(for: track) { state = .loaded(fixture); return }
        if let hit = Self.cache[track.id] { state = .loaded(hit); return }
        state = .loading
        do {
            let result = try await client.lyrics(for: track)
            Self.cache[track.id] = result
            Self.cacheOrder.append(track.id)
            if Self.cacheOrder.count > 30 { Self.cache[Self.cacheOrder.removeFirst()] = nil }
            state = .loaded(result)
        }
        catch is CancellationError { loadedTrackID = nil }
        catch { state = .failed(error.localizedDescription) }
    }

    /// The UI tests' generated tone has no entry in any lyrics database; these placeholder lines let them
    /// check the synced layout. Only active under the `-UITesting` launch argument.
    private static func uiTestLyrics(for track: Track) -> Lyrics? {
        guard ProcessInfo.processInfo.arguments.contains("-UITesting"), track.title == "UITest Tone" else { return nil }
        let words = ["This is the first line", "A second line follows it", "The third one is a little longer than the others",
                     "Fourth line", "Fifth line keeps going", "Sixth line of the test", "Seventh line", "The last line"]
        return .synced(words.enumerated().map { LyricLine(time: Double($0.offset) * 2, text: $0.element) })
    }
}

struct LyricsView: View {
    @Environment(AppModel.self) private var app
    @State private var model = LyricsModel()
    let track: Track

    var body: some View {
        Group {
            switch model.state {
            case .idle, .loading:
                VStack(spacing: Spacing.m) {
                    ProgressView()
                    Text("Looking for lyrics…").font(AppFont.subhead).foregroundStyle(Theme.textSecondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityElement(children: .combine)
            case .failed(let m): ErrorStateView(message: m) { Task { await model.load(for: track, using: app.lyrics) } }
            case .loaded(let lyrics): content(lyrics)
            }
        }
        .task(id: track.id) { await model.load(for: track, using: app.lyrics) }
    }

    @ViewBuilder private func content(_ lyrics: Lyrics) -> some View {
        switch lyrics {
        case .synced(let lines): SyncedLyrics(lines: lines, canSync: track.rights == .full)
        case .plain(let text): plainView(text)
        case .instrumental: unavailable("Instrumental", "This track has no lyrics.")
        case .unavailable: unavailable("No lyrics found", "The lyrics database has nothing for this track.")
        }
    }

    private func plainView(_ text: String) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                Text("Lyrics are not time-synced for this track.").font(AppFont.caption).foregroundStyle(.white.opacity(0.8))
                Text(text).font(.system(size: 26, weight: .bold)).lineSpacing(10).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 28).padding(.vertical, Spacing.xl)
        }
        .scrollIndicators(.hidden)
    }

    private func unavailable(_ title: String, _ message: String) -> some View {
        EmptyStateView(symbol: "quote.bubble", title: title, message: message).frame(maxHeight: .infinity)
    }
}

/// Time-synced lyrics: sung lines are white, upcoming ones black on the artwork colour; tapping a line seeks
/// (only when the track is full-length, since 30 s previews do not line up with the timestamps).
/// Manual scrolling pauses auto-follow until the user taps "Current line" or the lyrics sit idle for 5 s.
struct SyncedLyrics: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let lines: [LyricLine]
    let canSync: Bool
    @State private var active: Int?
    @State private var isFollowing = true
    @State private var resumeTask: Task<Void, Never>?

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    if !canSync {
                        Label("30-second preview: lyrics are shown without highlighting.", systemImage: "info.circle")
                            .font(AppFont.caption).foregroundStyle(.white.opacity(0.8))
                    }
                    ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                        LyricLineView(text: line.text, state: lineState(i), canSync: canSync) {
                            guard canSync else { return }
                            Haptics.tap()
                            isFollowing = true
                            app.playback.seek(to: line.time)
                        }
                        .id(i)
                    }
                }
                .padding(.horizontal, 24).padding(.top, 48).padding(.bottom, 200)
            }
            .scrollIndicators(.hidden)
            // Any manual drag pauses auto-follow; it comes back after 5 s of stillness.
            .simultaneousGesture(DragGesture(minimumDistance: 8).onChanged { _ in
                isFollowing = false
                resumeTask?.cancel()
                resumeTask = Task {
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                    if !Task.isCancelled { isFollowing = true }
                }
            })
            .onChange(of: active) { _, new in
                guard let new, isFollowing else { return }
                scroll(proxy, to: new)
            }
            .onChange(of: isFollowing) { _, following in
                if following, let active { scroll(proxy, to: active) }
            }
            .overlay(alignment: .bottom) {
                if canSync, !isFollowing, let active {
                    Button {
                        Haptics.selection()
                        resumeTask?.cancel()
                        isFollowing = true
                        scroll(proxy, to: active)
                    } label: {
                        Label("Current line", systemImage: "arrow.down.to.line").font(AppFont.subhead.weight(.semibold))
                            .foregroundStyle(.black).padding(.horizontal, 16).padding(.vertical, 10)
                            .background(.white, in: Capsule())
                    }
                    .padding(.bottom, Spacing.s)
                    .transition(.opacity)
                }
            }
            .animation(Motion.respecting(reduceMotion, Motion.fade), value: isFollowing)
        }
        .background { LyricIndexProbe(lines: lines, enabled: canSync, active: $active) }
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.07),
                                     .init(color: .black, location: 0.93), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
    }

    private func scroll(_ proxy: ScrollViewProxy, to index: Int) {
        withAnimation(Motion.respecting(reduceMotion, .easeInOut(duration: 0.5))) { proxy.scrollTo(index, anchor: UnitPoint(x: 0.5, y: 0.4)) }
    }

    private func lineState(_ i: Int) -> LyricLineView.LineState {
        guard canSync, let active else { return canSync ? .upcoming : .plain }
        return i == active ? .current : (i < active ? .past : .upcoming)
    }
}

/// One lyric line. Only colour animates (cheap); no per-line scaling or blur.
private struct LyricLineView: View {
    enum LineState { case current, past, upcoming, plain }
    let text: String
    let state: LineState
    let canSync: Bool
    let onTap: () -> Void

    var body: some View {
        Text(text.isEmpty ? "♪" : text)
            .font(.system(size: 28, weight: .bold))
            .lineSpacing(4)
            .foregroundStyle(color)
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture(perform: onTap)
            .animation(.easeOut(duration: 0.25), value: state)
            .accessibilityAddTraits(state == .current ? .isSelected : [])
            .accessibilityHint(canSync ? "Double tap to jump to this line" : "")
    }

    private var color: Color {
        switch state {
        case .current: return .white
        case .past: return .white.opacity(0.75)
        case .upcoming: return .black.opacity(0.85)
        case .plain: return .white
        }
    }
}

/// Reads the 4 Hz playback clock on behalf of `SyncedLyrics`, and only writes to its binding when the
/// highlighted line actually changes, so the lyric list re-renders once per line instead of every tick.
private struct LyricIndexProbe: View {
    @Environment(AppModel.self) private var app
    let lines: [LyricLine]
    let enabled: Bool
    @Binding var active: Int?

    var body: some View {
        let index = enabled ? LRCParser.currentIndex(in: lines, at: app.playback.currentTime) : nil
        Color.clear.frame(width: 0, height: 0)
            .onAppear { if active != index { active = index } }
            .onChange(of: index) { _, new in active = new }
    }
}
