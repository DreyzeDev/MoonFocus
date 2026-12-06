import AVKit
import MediaPlayer
import MoonCore
import SwiftUI

enum PlayerPage { case artwork, lyrics, queue }

struct PlayerView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let namespace: Namespace.ID
    let onDismiss: () -> Void

    @State private var page: PlayerPage = .artwork
    @State private var dragOffset: CGFloat = 0

    var body: some View {
        let pb = app.playback
        ZStack {
            PlayerBackground(palette: app.palette)
            if let track = pb.current {
                VStack(spacing: 0) {
                    topBar(track)
                    pageContent(track)
                        .frame(maxHeight: .infinity)
                    VStack(spacing: Spacing.l) {
                        titleRow(track)
                        scrubber
                        transport
                        bottomBar(track)
                    }
                    .padding(.horizontal, Spacing.xl)
                    .padding(.bottom, Spacing.l)
                }
            }
        }
        .offset(y: max(dragOffset, 0))
        .gesture(
            DragGesture(minimumDistance: 12)
                .onChanged { if $0.translation.height > 0 && page == .artwork { dragOffset = $0.translation.height } }
                .onEnded { value in
                    if value.translation.height > 140 || value.predictedEndTranslation.height > 400 { onDismiss() }
                    withAnimation(Motion.respecting(reduceMotion, Motion.spring)) { dragOffset = 0 }
                }
        )
        .accessibilityAction(.escape, onDismiss)
        .onChange(of: pb.current == nil) { _, empty in if empty { onDismiss() } }
    }

    // MARK: Pieces

    private func topBar(_ track: Track) -> some View {
        HStack {
            GlassIconButton(systemName: "chevron.down", label: "Close player", size: 40, action: onDismiss)
            Spacer()
            VStack(spacing: 2) {
                Text(page == .queue ? "Queue" : page == .lyrics ? "Lyrics" : "Now Playing").font(AppFont.caption2Medium).textCase(.uppercase)
                    .foregroundStyle(Theme.textSecondary)
                if let album = track.albumTitle, page == .artwork { Text(album).font(AppFont.subhead.weight(.semibold)).foregroundStyle(Theme.textPrimary).lineLimit(1) }
            }
            Spacer()
            Menu { TrackActions(track: track) } label: {
                Image(systemName: "ellipsis").font(.system(size: 16, weight: .semibold)).foregroundStyle(Theme.textPrimary)
                    .frame(width: 40, height: 40).glass(in: Circle(), interactive: true)
            }.accessibilityLabel("More options")
        }
        .padding(.horizontal, Spacing.l).padding(.top, Spacing.s)
    }

    @ViewBuilder private func pageContent(_ track: Track) -> some View {
        switch page {
        case .artwork:
            let paused = !app.playback.isPlaying
            ArtworkView(url: track.artworkURL, cornerRadius: Radius.xl, pixelSize: 700)
                .matchedGeometryEffect(id: "artwork", in: namespace)
                .shadow(color: app.palette.primary.opacity(0.55), radius: 40, y: 24)
                .scaleEffect(paused && !reduceMotion ? 0.86 : 1)
                .animation(Motion.respecting(reduceMotion, Motion.spring), value: paused)
                .padding(.horizontal, Spacing.xl).padding(.vertical, Spacing.l)
                .id(track.id)
                .transition(.opacity)
                .accessibilityHidden(true)
        case .lyrics:
            LyricsView(track: track)
        case .queue:
            QueueView()
        }
    }

    private func titleRow(_ track: Track) -> some View {
        HStack(spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: 4) {
                Text(track.title).font(.system(.title2, weight: .bold)).foregroundStyle(Theme.textPrimary).lineLimit(2)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 6) {
                    Text(track.artistName).font(AppFont.body).foregroundStyle(Theme.textSecondary).lineLimit(1)
                    if track.rights == .preview {
                        Text("30s PREVIEW").font(.system(size: 9, weight: .bold)).foregroundStyle(Theme.textSecondary)
                            .padding(.horizontal, 6).padding(.vertical, 2).overlay(Capsule().stroke(Theme.textTertiary, lineWidth: 1))
                            .accessibilityLabel("30 second preview")
                    }
                }
            }
            Spacer(minLength: 0)
            let liked = app.library.isLiked(track)
            Button { app.toggleLike(track) } label: {
                Image(systemName: liked ? "heart.fill" : "heart").font(.title2)
                    .foregroundStyle(liked ? Color.accentColor : Theme.textPrimary)
                    .symbolEffect(.bounce, value: liked)
                    .frame(width: 44, height: 44)
            }
            .accessibilityLabel(liked ? "Unlike" : "Like")
        }
    }

    private var scrubber: some View { PlayerScrubber() }

    private var transport: some View {
        let pb = app.playback
        return HStack {
            Button { Haptics.selection(); pb.toggleShuffle() } label: {
                Image(systemName: "shuffle").font(.title3).foregroundStyle(pb.isShuffled ? Color.accentColor : Theme.textSecondary).frame(width: 48, height: 48)
            }
            .accessibilityLabel("Shuffle").accessibilityValue(pb.isShuffled ? "On" : "Off")
            Spacer()
            Button { Haptics.tap(); pb.previous() } label: { Image(systemName: "backward.fill").font(.system(size: 30)).foregroundStyle(Theme.textPrimary).frame(width: 56, height: 56) }
                .accessibilityLabel("Previous track")
            Button { Haptics.medium(); pb.togglePlayPause() } label: {
                ZStack {
                    if pb.state == .loading { ProgressView().controlSize(.large) }
                    else { Image(systemName: pb.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 32)).contentTransition(.symbolEffect(.replace)) }
                }
                .foregroundStyle(Theme.textPrimary).frame(width: 76, height: 76)
                .glass(in: Circle(), tint: app.palette.primary, interactive: true)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(pb.isPlaying ? "Pause" : "Play")
            .accessibilityIdentifier("playerPlayPause")
            Button { Haptics.tap(); pb.next() } label: { Image(systemName: "forward.fill").font(.system(size: 30)).foregroundStyle(Theme.textPrimary).frame(width: 56, height: 56) }
                .accessibilityLabel("Next track")
            Spacer()
            Button { Haptics.selection(); pb.cycleRepeat() } label: {
                Image(systemName: pb.repeatMode == .one ? "repeat.1" : "repeat").font(.title3)
                    .foregroundStyle(pb.repeatMode == .off ? Theme.textSecondary : Color.accentColor).frame(width: 48, height: 48)
            }
            .accessibilityLabel("Repeat").accessibilityValue(pb.repeatMode == .off ? "Off" : pb.repeatMode == .all ? "All" : "One")
        }
        .animation(.default, value: pb.isPlaying)
    }

    private func bottomBar(_ track: Track) -> some View {
        VStack(spacing: Spacing.m) {
            if page == .artwork {
                HStack(spacing: Spacing.s) {
                    Image(systemName: "speaker.fill").font(.caption).foregroundStyle(Theme.textTertiary)
                    SystemVolumeSlider().frame(height: 24)
                    Image(systemName: "speaker.wave.3.fill").font(.caption).foregroundStyle(Theme.textTertiary)
                }
                .accessibilityElement(children: .contain).accessibilityLabel("Volume")
            }
            HStack {
                pageButton(.lyrics, "quote.bubble", "Lyrics")
                Spacer()
                AirPlayButton().frame(width: 44, height: 44).accessibilityLabel("AirPlay")
                Spacer()
                pageButton(.queue, "list.bullet", "Queue")
            }
        }
    }

    private func pageButton(_ target: PlayerPage, _ symbol: String, _ label: String) -> some View {
        Button {
            Haptics.selection()
            withAnimation(Motion.respecting(reduceMotion, Motion.spring)) { page = page == target ? .artwork : target }
        } label: {
            Image(systemName: page == target ? "\(symbol).fill" : symbol).font(.title3)
                .foregroundStyle(page == target ? Color.accentColor : Theme.textPrimary).frame(width: 44, height: 44)
        }
        .accessibilityLabel(label).accessibilityAddTraits(page == target ? .isSelected : [])
    }
}

// MARK: Background

struct PlayerBackground: View {
    let palette: ArtworkPalette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var drift = false

    var body: some View {
        ZStack {
            Theme.background
            GeometryReader { geo in
                let size = geo.size
                Circle().fill(palette.primary).frame(width: size.width * 1.3).blur(radius: 90)
                    .offset(x: drift ? -size.width * 0.35 : -size.width * 0.15, y: drift ? -size.height * 0.28 : -size.height * 0.1)
                Circle().fill(palette.secondary).frame(width: size.width * 1.2).blur(radius: 100)
                    .offset(x: drift ? size.width * 0.1 : size.width * 0.35, y: drift ? size.height * 0.55 : size.height * 0.4)
            }
            .opacity(0.9)
            LinearGradient(colors: [.black.opacity(0.1), .black.opacity(0.55)], startPoint: .top, endPoint: .bottom)
        }
        .animation(.easeInOut(duration: 0.8), value: palette)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 9).repeatForever(autoreverses: true)) { drift = true }
        }
        .drawingGroup()
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

// MARK: Scrub slider

struct ScrubSlider: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    var tint: Color = .white
    var onEditingChanged: (Bool) -> Void = { _ in }
    @State private var isDragging = false
    @State private var lastHapticStep = -1

    var body: some View {
        GeometryReader { geo in
            let span = range.upperBound - range.lowerBound
            let fraction = span > 0 ? min(max((value - range.lowerBound) / span, 0), 1) : 0
            let height: CGFloat = isDragging ? 12 : 6
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.22))
                Capsule().fill(tint).frame(width: max(height, geo.size.width * fraction))
            }
            .frame(height: height)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        if !isDragging { isDragging = true; onEditingChanged(true); Haptics.tap() }
                        let f = min(max(g.location.x / max(geo.size.width, 1), 0), 1)
                        value = range.lowerBound + span * f
                        let step = Int(f * 20)
                        if step != lastHapticStep { lastHapticStep = step; if step % 5 == 0 { Haptics.selection() } }
                    }
                    .onEnded { _ in isDragging = false; lastHapticStep = -1; onEditingChanged(false) }
            )
            .animation(.easeOut(duration: 0.15), value: isDragging)
        }
        .frame(height: 24)
        .accessibilityElement()
        .accessibilityLabel("Playback position")
        .accessibilityValue("\(Format.time(value)) of \(Format.time(range.upperBound))")
        .accessibilityAdjustableAction { direction in
            let step = 10.0
            switch direction {
            case .increment: value = min(value + step, range.upperBound); onEditingChanged(true); onEditingChanged(false)
            case .decrement: value = max(value - step, range.lowerBound); onEditingChanged(true); onEditingChanged(false)
            @unknown default: break
            }
        }
    }
}

// MARK: UIKit bridges (AirPlay route picker, system volume)

struct AirPlayButton: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let v = AVRoutePickerView()
        v.tintColor = .white
        v.activeTintColor = .systemBlue
        v.prioritizesVideoDevices = false
        return v
    }
    func updateUIView(_ uiView: AVRoutePickerView, context: Context) {}
}

struct SystemVolumeSlider: UIViewRepresentable {
    func makeUIView(context: Context) -> MPVolumeView {
        let v = MPVolumeView(frame: .zero)
        // Deprecated since iOS 13 (the player shows its own AVRoutePickerView), but still the only way to
        // hide MPVolumeView's built-in route button; this single warning is known and accepted.
        v.showsRouteButton = false
        return v
    }
    func updateUIView(_ uiView: MPVolumeView, context: Context) {}
}

/// Owns the scrub state and is the only player subview that reads `currentTime`, so the artwork,
/// title and controls are not re-rendered on every playback tick.
private struct PlayerScrubber: View {
    @Environment(AppModel.self) private var app
    @State private var scrubValue: Double?

    var body: some View {
        let pb = app.playback
        let shown = scrubValue ?? pb.currentTime
        VStack(spacing: 6) {
            ScrubSlider(value: Binding(get: { scrubValue ?? pb.currentTime }, set: { scrubValue = $0 }),
                        range: 0...max(pb.duration, 1), tint: Theme.textPrimary) { editing in
                if !editing, let v = scrubValue { pb.seek(to: v); scrubValue = nil }
            }
            HStack {
                Text(Format.time(shown)).font(AppFont.mono).foregroundStyle(Theme.textSecondary)
                Spacer()
                Text("-" + Format.time(max(pb.duration - shown, 0))).font(AppFont.mono).foregroundStyle(Theme.textSecondary)
            }
            .accessibilityHidden(true)
        }
    }
}
