import MoonCore
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var playerNamespace
    @State private var visited: Set<AppTab> = [.home]
    /// Further than the bottom bars are tall, home indicator area included.
    private static let offscreen: CGFloat = 200

    var body: some View {
        @Bindable var app = app
        ZStack {
          ZStack {
            Theme.background.ignoresSafeArea()

            // Tabs stay alive once visited, so scroll position and navigation stacks survive tab switches.
            ForEach(AppTab.allCases) { tab in
                if visited.contains(tab) {
                    tabContent(tab)
                        .opacity(app.selectedTab == tab ? 1 : 0)
                        .allowsHitTesting(app.selectedTab == tab)
                        .accessibilityHidden(app.selectedTab != tab)
                }
            }
          }
          .safeAreaInset(edge: .bottom, spacing: 0) {
            GlassGroup(spacing: 4) {
                VStack(spacing: Spacing.s) {
                    if let toast = app.toast {
                        ToastView(text: toast).transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    if app.playback.current != nil && !app.isPlayerPresented {
                        MiniPlayer(namespace: playerNamespace) { present() }
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    FloatingTabBar(selection: $app.selectedTab)
                        // Pushed far enough to leave the screen, not just fade where it stands.
                        .offset(y: app.isTabBarHidden ? Self.offscreen : 0)
                        .opacity(app.isTabBarHidden ? 0 : 1)
                        .allowsHitTesting(!app.isTabBarHidden)
                        .accessibilityHidden(app.isTabBarHidden)
                }
                // Offset instead of removal: the safe area keeps its height, so scrolling content does not jump.
                // The mini player slides into the place the tab bar leaves.
                .offset(y: app.isChromeHidden ? Self.offscreen : app.isTabBarHidden ? FloatingTabBar.height + Spacing.s : 0)
                .opacity(app.isChromeHidden ? 0 : 1)
                .allowsHitTesting(!app.isChromeHidden)
                .accessibilityHidden(app.isChromeHidden)
            }
            .padding(.horizontal, Spacing.l)
            .padding(.bottom, Spacing.xs)
            .padding(.top, Spacing.m)
            // Scrim keeps text under the translucent floating bars legible.
            .background(alignment: .bottom) {
                LinearGradient(colors: [.clear, Theme.background.opacity(0.92)], startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea().allowsHitTesting(false)
                    .opacity(app.isChromeHidden || (app.isTabBarHidden && app.playback.current == nil) ? 0 : 1)
            }
          }
          .background {
              ScrollDirectionObserver { scrollingDown in
                  // VoiceOver users reach the tabs by swiping, so the bar never hides for them.
                  let hidden = scrollingDown && !UIAccessibility.isVoiceOverRunning
                  if !app.isPlayerPresented, app.isTabBarHidden != hidden { app.isTabBarHidden = hidden }
              }
          }
          // The floating bars stay put behind the keyboard instead of riding on top of it.
          .ignoresSafeArea(.keyboard, edges: .bottom)

          // Full-screen player lives outside the bottom inset so it spans the whole screen.
          if app.isPlayerPresented {
            PlayerView(namespace: playerNamespace) { dismiss() }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .zIndex(10)
          }

          if app.playback.current?.provider == .youtube {
              YouTubeDock().zIndex(11)
          }
        }
        .animation(Motion.respecting(reduceMotion, Motion.spring), value: app.toast)
        .animation(Motion.respecting(reduceMotion, Motion.expand), value: app.isPlayerPresented)
        .animation(Motion.respecting(reduceMotion, Motion.spring), value: app.playback.current?.id)
        .animation(Motion.respecting(reduceMotion, .easeInOut(duration: 0.28)), value: app.isTabBarHidden)
        .animation(Motion.respecting(reduceMotion, .easeInOut(duration: 0.28)), value: app.isChromeHidden)
        .onChange(of: app.selectedTab) { _, tab in
            visited.insert(tab)
            app.isTabBarHidden = false
        }
        .onChange(of: app.playback.current?.id) { _, _ in app.updatePalette() }
        .sheet(item: $app.trackToAdd) { track in AddToPlaylistSheet(track: track) }
    }

    private func present() { Haptics.tap(); app.isPlayerPresented = true }
    private func dismiss() { app.isPlayerPresented = false }

    @ViewBuilder
    private func tabContent(_ tab: AppTab) -> some View {
        switch tab {
        case .home: NavigationStack { HomeView().themedScreen().appDestinations() }
        case .explore: NavigationStack { ExploreView().themedScreen().appDestinations() }
        case .search: NavigationStack { SearchView().themedScreen().appDestinations() }
        case .library: NavigationStack { LibraryView().themedScreen().appDestinations() }
        case .profile: NavigationStack { ProfileView().themedScreen().appDestinations() }
        }
    }
}

struct FloatingTabBar: View {
    /// Button height plus the capsule's padding.
    static let height: CGFloat = 54

    @Environment(AppModel.self) private var app
    @Binding var selection: AppTab
    @Namespace private var indicator
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // `Color.accentColor` renders as system blue inside the floating bar, so the chosen accent is passed directly.
        let accent = app.settings.accent.color
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { tab in
                Button {
                    guard selection != tab else { return }
                    Haptics.selection()
                    withAnimation(Motion.respecting(reduceMotion, Motion.snappy)) { selection = tab }
                } label: {
                    VStack(spacing: 2) {
                        Image(systemName: selection == tab ? tab.selectedSymbol : tab.symbol)
                            .font(.system(size: 19, weight: .semibold))
                            .symbolRenderingMode(.hierarchical)
                        Text(tab.title).font(.system(size: 10, weight: .medium))
                    }
                    .foregroundStyle(selection == tab ? accent : Theme.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background {
                        if selection == tab {
                            Capsule().fill(accent.opacity(0.16))
                                .matchedGeometryEffect(id: "indicator", in: indicator)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selection == tab ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(4)
        .glassCapsule()
    }
}

struct MiniPlayer: View {
    /// UI tests read playback state through the accessibility value to explain failures; empty in normal use.
    private static let isUITesting = ProcessInfo.processInfo.arguments.contains("-UITesting")
    @Environment(AppModel.self) private var app
    let namespace: Namespace.ID
    let onTap: () -> Void

    var body: some View {
        let pb = app.playback
        if let track = pb.current {
            HStack(spacing: Spacing.m) {
                ArtworkView(url: track.artworkURL, cornerRadius: 22, pixelSize: 44, isCircle: true, placeholderSymbol: "music.note")
                    .frame(width: 44, height: 44)
                    .matchedGeometryEffect(id: "artwork", in: namespace)
                VStack(alignment: .leading, spacing: 1) {
                    Text(track.title).font(AppFont.subhead.weight(.semibold)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                    Text(subtitle(track, pb)).font(AppFont.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
                }
                Spacer(minLength: 0)
                let failed = { if case .failed = pb.state { return true }; return false }()
                Button { Haptics.tap(); pb.togglePlayPause() } label: {
                    Group {
                        if pb.state == .loading || (pb.isBuffering && pb.isPlaying) { ProgressView() }
                        else if failed { Image(systemName: "arrow.clockwise").font(.title3) }
                        else { Image(systemName: pb.isPlaying ? "pause.fill" : "play.fill").font(.title3) }
                    }
                    .foregroundStyle(Theme.textPrimary).frame(width: 40, height: 40).contentShape(Rectangle())
                }
                .accessibilityLabel(failed ? "Retry" : pb.isPlaying ? "Pause" : "Play")
                .accessibilityIdentifier("miniPlayPause")
                Button { Haptics.tap(); pb.next() } label: {
                    Image(systemName: "forward.fill").font(.body).foregroundStyle(Theme.textPrimary).frame(width: 36, height: 40)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("Next track")
            }
            .padding(.leading, 8).padding(.trailing, Spacing.m).padding(.vertical, 6)
            .background(alignment: .bottom) { MiniProgressBar() }
            // The grey placeholder palette would only muddy the glass in the light theme.
            .glass(in: Capsule(), tint: app.settings.theme.isLight && app.palette == .neutral ? nil : app.palette.primary)
            .contentShape(Capsule())
            .onTapGesture(perform: onTap)
            .gesture(DragGesture(minimumDistance: 20).onEnded { if $0.translation.height < -20 { onTap() } })
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Now playing: \(track.title) by \(track.artistName)")
            .accessibilityAction(named: "Open player", onTap)
            .accessibilityValue(Self.isUITesting ? "state=\(pb.state) buffering=\(pb.isBuffering) error=\(pb.lastError ?? "none") time=\(Int(pb.currentTime))/\(Int(pb.duration)); av=[\(app.audioDebug)]" : "")
            .accessibilityIdentifier("miniPlayer")
        }
    }

    /// Artist name normally; a short status when playback could not start.
    private func subtitle(_ track: Track, _ pb: PlaybackController) -> String {
        if case .failed = pb.state { return "Couldn't play · tap to retry" }
        return track.artistName
    }
}

/// Isolated so the 4 Hz playback-time updates only re-render this 2 pt bar, not the whole mini player.
private struct MiniProgressBar: View {
    @Environment(AppModel.self) private var app
    var body: some View {
        GeometryReader { geo in
            Capsule().fill(app.palette.primary.opacity(0.9))
                .frame(width: max(0, geo.size.width * app.playback.progress), height: 2)
                .frame(maxHeight: .infinity, alignment: .bottom).padding(.horizontal, 26).padding(.bottom, 3)
        }
        .accessibilityHidden(true)
    }
}
