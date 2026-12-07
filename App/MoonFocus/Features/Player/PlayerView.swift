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
            if page == .lyrics {
                LyricsBackground(palette: app.palette).transition(.opacity)
            } else {
                PlayerBackground(palette: app.palette).transition(.opacity)
            }
            if let track = pb.current {
                VStack(spacing: 0) {
                    header
                    pageContent(track)
                        .frame(maxHeight: .infinity)
                    Group {
                        if page == .lyrics { lyricsControls } else { controls(track) }
                    }
                        .padding(.horizontal, 28)
                        .padding(.top, page == .artwork ? 0 : Spacing.m)
                        .padding(.bottom, Spacing.m)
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

    /// Grabber, close button and (for the secondary pages) a quiet page title. No glass: it is content chrome.
    private var header: some View {
        ZStack {
            if page == .artwork {
                Capsule().fill(.white.opacity(0.35)).frame(width: 38, height: 5)
                    .accessibilityHidden(true)
            }
            HStack {
                Button {
                    // On the lyrics page the chevron steps back to the player, not out of it.
                    if page == .lyrics {
                        withAnimation(Motion.respecting(reduceMotion, Motion.spring)) { page = .artwork }
                    } else {
                        onDismiss()
                    }
                } label: {
                    Image(systemName: "chevron.down").font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary).frame(width: 44, height: 44).contentShape(Rectangle())
                }
                .accessibilityLabel(page == .lyrics ? "Close lyrics" : "Close player")
                Spacer()
                if page != .artwork {
                    VStack(spacing: 1) {
                        Text(page == .queue ? "Queue" : app.playback.current?.title ?? "Lyrics")
                            .font(AppFont.subhead.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                        if page == .lyrics, let artist = app.playback.current?.artistName {
                            Text(artist).font(AppFont.caption).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    .lineLimit(1)
                        .transition(.opacity)
                    Spacer()
                    Color.clear.frame(width: 44, height: 44)
                }
            }
        }
        .padding(.horizontal, Spacing.m).padding(.top, Spacing.xs)
        .animation(Motion.respecting(reduceMotion, Motion.fade), value: page)
    }

    @ViewBuilder private func pageContent(_ track: Track) -> some View {
        switch page {
        case .artwork where track.provider == .youtube:
            // Empty space that `YouTubeDock` covers with YouTube's player.
            Color.clear
                .frame(height: 220)
                .background {
                    GeometryReader { slot in
                        Color.clear
                            .onAppear { app.videoSlot = slot.frame(in: .global) }
                            .onChange(of: slot.frame(in: .global)) { _, frame in app.videoSlot = frame }
                    }
                }
                .onDisappear { app.videoSlot = nil }
                .padding(.horizontal, 20)
                .frame(maxHeight: .infinity)
        case .artwork:
            let paused = !app.playback.isPlaying
            ArtworkView(url: track.artworkURL, cornerRadius: 22, pixelSize: 700)
                .matchedGeometryEffect(id: "artwork", in: namespace)
                .shadow(color: .black.opacity(0.4), radius: 20, y: 12)
                .scaleEffect(paused && !reduceMotion ? 0.92 : 1)
                .animation(Motion.respecting(reduceMotion, Motion.spring), value: paused)
                .padding(.horizontal, 20).padding(.vertical, Spacing.m)
                .frame(maxHeight: .infinity)
                .id(track.id)
                .transition(.opacity)
                .accessibilityHidden(true)
        case .lyrics:
            LyricsView(track: track).transition(.opacity)
        case .queue:
            QueueView().transition(.opacity)
        }
    }

    /// The lyrics page keeps only the position bar and play/pause, so the words get the screen.
    private var lyricsControls: some View {
        let pb = app.playback
        let failed = { if case .failed = pb.state { return true }; return false }()
        return VStack(spacing: Spacing.s) {
            if case .failed(let message) = pb.state {
                Label(message, systemImage: "exclamationmark.triangle.fill")
                    .font(AppFont.caption).foregroundStyle(Theme.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            PlayerScrubber()
            Button { Haptics.medium(); pb.togglePlayPause() } label: {
                ZStack {
                    if pb.state == .loading { ProgressView().tint(.black) }
                    else if failed { Image(systemName: "arrow.clockwise").font(.system(size: 24, weight: .semibold)) }
                    else { Image(systemName: pb.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 26)).contentTransition(.symbolEffect(.replace)) }
                }
                .foregroundStyle(.black).frame(width: 64, height: 64)
                .background(.white, in: Circle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(failed ? "Retry" : pb.isPlaying ? "Pause" : "Play")
            .accessibilityIdentifier("playerPlayPause")
        }
    }

    private func controls(_ track: Track) -> some View {
        GlassGroup(spacing: 24) {
            VStack(spacing: page == .artwork ? 22 : 14) {
                titleRow(track)
                if case .failed(let message) = app.playback.state {
                    Label(message, systemImage: "exclamationmark.triangle.fill")
                        .font(AppFont.caption).foregroundStyle(Theme.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityIdentifier("playerError")
                }
                PlayerScrubber()
                transport
                bottomBar
            }
        }
    }

    private func titleRow(_ track: Track) -> some View {
        HStack(spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: 3) {
                Text(track.title).font(.system(page == .artwork ? .title2 : .headline, weight: .bold)).foregroundStyle(Theme.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: 6) {
                    Text(track.artistName).font(.system(page == .artwork ? .title3 : .subheadline)).foregroundStyle(Theme.textSecondary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            let liked = app.library.isLiked(track)
            Button { app.toggleLike(track) } label: {
                Image(systemName: liked ? "heart.fill" : "heart").font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(liked ? Color.accentColor : Theme.textPrimary)
                    .symbolEffect(.bounce, value: liked)
                    .frame(width: 40, height: 40).background(.white.opacity(0.12), in: Circle())
            }
            .accessibilityLabel(liked ? "Unlike" : "Like")
            Menu { TrackActions(track: track) } label: {
                Image(systemName: "ellipsis").font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.textPrimary)
                    .frame(width: 40, height: 40).background(.white.opacity(0.12), in: Circle())
            }
            .accessibilityLabel("More options")
        }
    }

    private var transport: some View {
        let pb = app.playback
        let big: CGFloat = page == .artwork ? 78 : 64
        let failed = { if case .failed = pb.state { return true }; return false }()
        return HStack(spacing: 40) {
            Button { Haptics.tap(); pb.previous() } label: {
                Image(systemName: "backward.fill").font(.system(size: 28)).foregroundStyle(Theme.textPrimary).frame(width: 60, height: 60)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle(scale: 0.88))
            .accessibilityLabel("Previous track")
            Button { Haptics.medium(); pb.togglePlayPause() } label: {
                ZStack {
                    if pb.state == .loading { ProgressView().controlSize(.large) }
                    else if failed { Image(systemName: "arrow.clockwise").font(.system(size: 28, weight: .semibold)) }
                    else { Image(systemName: pb.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 30)).contentTransition(.symbolEffect(.replace)) }
                }
                .foregroundStyle(Theme.textPrimary).frame(width: big, height: big)
                .glass(in: Circle(), tint: app.palette.primary, interactive: true)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(failed ? "Retry" : pb.isPlaying ? "Pause" : "Play")
            .accessibilityIdentifier("playerPlayPause")
            Button { Haptics.tap(); pb.next() } label: {
                Image(systemName: "forward.fill").font(.system(size: 28)).foregroundStyle(Theme.textPrimary).frame(width: 60, height: 60)
                    .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle(scale: 0.88))
            .accessibilityLabel("Next track")
        }
        .animation(.easeOut(duration: 0.2), value: big)
    }

    /// One glass capsule holding the secondary controls; volume sits above it on the artwork page only.
    private var bottomBar: some View {
        let pb = app.playback
        return VStack(spacing: Spacing.m) {
            if page == .artwork {
                HStack(spacing: Spacing.s) {
                    Image(systemName: "speaker.fill").font(.caption).foregroundStyle(Theme.textTertiary)
                    SystemVolumeSlider().frame(height: 24)
                    Image(systemName: "speaker.wave.3.fill").font(.caption).foregroundStyle(Theme.textTertiary)
                }
                .accessibilityElement(children: .contain).accessibilityLabel("Volume")
            }
            HStack(spacing: 0) {
                Button { Haptics.selection(); pb.toggleShuffle() } label: {
                    barIcon("shuffle", active: pb.isShuffled)
                }
                .accessibilityLabel("Shuffle").accessibilityValue(pb.isShuffled ? "On" : "Off")
                pageButton(.lyrics, "quote.bubble", selected: "quote.bubble.fill", "Lyrics")
                AirPlayButton().frame(width: 52, height: 44).accessibilityLabel("AirPlay")
                pageButton(.queue, "list.bullet", selected: "list.bullet", "Queue")   // has no .fill variant
                Button { Haptics.selection(); pb.cycleRepeat() } label: {
                    barIcon(pb.repeatMode == .one ? "repeat.1" : "repeat", active: pb.repeatMode != .off)
                }
                .accessibilityLabel("Repeat").accessibilityValue(pb.repeatMode == .off ? "Off" : pb.repeatMode == .all ? "All" : "One")
            }
            .padding(.horizontal, Spacing.s).padding(.vertical, 4)
            .glass(in: Capsule())
        }
    }

    private func barIcon(_ symbol: String, active: Bool) -> some View {
        Image(systemName: symbol).font(.system(size: 17, weight: .semibold))
            .foregroundStyle(active ? Color.accentColor : Theme.textPrimary)
            .frame(maxWidth: .infinity, minHeight: 44).contentShape(Rectangle())
    }

    private func pageButton(_ target: PlayerPage, _ symbol: String, selected: String, _ label: String) -> some View {
        Button {
            Haptics.selection()
            withAnimation(Motion.respecting(reduceMotion, Motion.spring)) { page = page == target ? .artwork : target }
        } label: {
            barIcon(page == target ? selected : symbol, active: page == target)
        }
        .accessibilityLabel(label).accessibilityAddTraits(page == target ? .isSelected : [])
    }
}

// MARK: Background

/// Static artwork-tinted gradient. Deliberately no blurred circles, no looping animation and no
/// offscreen rasterisation: the previous version re-rendered full-screen blurs every frame.
struct PlayerBackground: View {
    let palette: ArtworkPalette

    var body: some View {
        ZStack {
            Theme.background
            LinearGradient(colors: [palette.primary.opacity(0.9), palette.secondary.opacity(0.85), Theme.background],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [palette.primary.opacity(0.4), .clear], center: UnitPoint(x: 0.25, y: 0.12),
                           startRadius: 0, endRadius: 460)
            LinearGradient(colors: [.clear, .black.opacity(0.45)], startPoint: .center, endPoint: .bottom)
            Color.black.opacity(0.2)   // keeps white text above 4.5:1 on light artwork palettes
        }
        .animation(.easeInOut(duration: 0.6), value: palette)
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// A flat colour taken from the artwork. Brightness is held in a middle band so that both the white
/// (sung) and the black (upcoming) lyric lines stay readable on it.
struct LyricsBackground: View {
    let palette: ArtworkPalette

    var body: some View {
        color.ignoresSafeArea()
            .animation(.easeInOut(duration: 0.6), value: palette)
            .accessibilityHidden(true)
    }

    private var color: Color {
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        UIColor(palette.primary).getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha)
        // Grey artwork has no hue to borrow, so it gets the app's moonlight blue.
        if saturation < 0.12 { hue = 0.63; saturation = 0.45 }
        return Color(hue: hue, saturation: min(max(saturation, 0.45), 0.8), brightness: 0.6)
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
        .frame(height: 32)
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
