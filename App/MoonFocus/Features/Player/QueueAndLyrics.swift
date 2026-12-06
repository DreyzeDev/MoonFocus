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

    func load(for track: Track, using client: LRCLIBClient) async {
        guard loadedTrackID != track.id || state.value == nil else { return }
        loadedTrackID = track.id
        state = .loading
        do { state = .loaded(try await client.lyrics(for: track)) }
        catch is CancellationError { loadedTrackID = nil }
        catch { state = .failed(error.localizedDescription) }
    }
}

struct LyricsView: View {
    @Environment(AppModel.self) private var app
    @State private var model = LyricsModel()
    let track: Track

    var body: some View {
        Group {
            switch model.state {
            case .idle, .loading: ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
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
        case .unavailable: unavailable("Lyrics unavailable", "No lyrics were found for this track in the lyrics database.")
        }
    }

    private func plainView(_ text: String) -> some View {
        ScrollView {
            Text(text).font(.system(.title3, weight: .semibold)).foregroundStyle(Theme.textPrimary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(Spacing.xl)
        }
    }

    private func unavailable(_ title: String, _ message: String) -> some View {
        EmptyStateView(symbol: "quote.bubble", title: title, message: message).frame(maxHeight: .infinity)
    }
}

struct SyncedLyrics: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let lines: [LyricLine]
    /// Only full-length playback can be matched to timestamps; 30s previews are excerpts of the song.
    let canSync: Bool
    @State private var isUserScrolling = false
    @State private var resumeTask: Task<Void, Never>?
    @State private var active: Int?

    var body: some View {
        let pb = app.playback
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Spacing.l) {
                    if !canSync {
                        Label("Lyrics shown without highlighting: this is a 30-second preview, which doesn't line up with the song's timestamps.", systemImage: "info.circle")
                            .font(AppFont.caption).foregroundStyle(Theme.textTertiary)
                    }
                    ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                        Text(line.text.isEmpty ? "♪" : line.text)
                            .font(.system(size: 28, weight: .bold))
                            .foregroundStyle(canSync ? (i == active ? Theme.textPrimary : Theme.textPrimary.opacity(i < (active ?? -1) ? 0.4 : 0.3)) : Theme.textPrimary.opacity(0.85))
                            .scaleEffect(i == active && !reduceMotion ? 1.0 : 0.96, anchor: .leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(i)
                            .contentShape(Rectangle())
                            .onTapGesture { if canSync { Haptics.tap(); pb.seek(to: line.time) } }
                            .accessibilityAddTraits(i == active ? .isSelected : [])
                    }
                }
                .padding(.horizontal, Spacing.xl).padding(.vertical, Spacing.xl)
                .animation(Motion.respecting(reduceMotion, Motion.spring), value: active)
            }
            .scrollIndicators(.hidden)
            // Manual scrolling pauses auto-follow for a few seconds.
            .simultaneousGesture(DragGesture(minimumDistance: 8).onChanged { _ in
                isUserScrolling = true
                resumeTask?.cancel()
                resumeTask = Task {
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                    if !Task.isCancelled { isUserScrolling = false }
                }
            })
            .onChange(of: active) { _, new in
                guard let new, !isUserScrolling else { return }
                withAnimation(Motion.respecting(reduceMotion, .easeInOut(duration: 0.45))) { proxy.scrollTo(new, anchor: .center) }
            }
        }
        .background { LyricIndexProbe(lines: lines, enabled: canSync, active: $active) }
        .mask(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: .black, location: 0.08),
                                     .init(color: .black, location: 0.92), .init(color: .clear, location: 1)], startPoint: .top, endPoint: .bottom))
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
