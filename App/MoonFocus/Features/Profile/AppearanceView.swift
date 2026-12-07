import SwiftUI

/// Theme and accent in one place, with a miniature of the app that changes as the choices do.
struct AppearanceView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let columns = Array(repeating: GridItem(.flexible(), spacing: Spacing.m), count: 3)

    var body: some View {
        let settings = app.settings
        ScrollView {
            VStack(alignment: .leading, spacing: Spacing.l) {
                AppearancePreview(theme: settings.theme, accent: settings.accent.color)

                VStack(alignment: .leading, spacing: Spacing.m) {
                    Text("Theme").font(AppFont.headline).foregroundStyle(Theme.textPrimary)
                    LazyVGrid(columns: columns, spacing: Spacing.m) {
                        ForEach(AppTheme.allCases) { theme in
                            ThemeCard(theme: theme, accent: settings.accent.color, isSelected: settings.theme == theme) {
                                Haptics.selection()
                                settings.theme = theme
                            }
                        }
                    }
                }

                VStack(alignment: .leading, spacing: Spacing.m) {
                    Text("Accent colour").font(AppFont.headline).foregroundStyle(Theme.textPrimary)
                    HStack(spacing: 0) {
                        ForEach(AccentTheme.allCases) { accent in
                            AccentButton(accent: accent, isSelected: settings.accent == accent) {
                                Haptics.selection()
                                settings.accent = accent
                            }
                        }
                    }
                    .padding(.vertical, Spacing.l)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.l, style: .continuous))
                }
            }
            .padding(.horizontal, Spacing.page)
            .padding(.top, Spacing.m)
            .padding(.bottom, Spacing.xxl)
            .animation(Motion.respecting(reduceMotion, Motion.fade), value: settings.theme)
            .animation(Motion.respecting(reduceMotion, Motion.fade), value: settings.accent)
        }
        .navigationTitle("Appearance")
        .navigationBarTitleDisplayMode(.inline)
        // Choosing a look gets the whole screen: no tab bar, no mini player.
        .onAppear { app.isChromeHidden = true }
        .onDisappear { app.isChromeHidden = false }
    }
}

/// A small, non-interactive copy of the app's chrome painted with the chosen colours.
private struct AppearancePreview: View {
    let theme: AppTheme
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Now in \(theme.name)").font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.textPrimary)
                Text(theme.isLight ? "Light theme" : "Dark theme").font(AppFont.caption).foregroundStyle(Theme.textSecondary)
            }
            HStack(spacing: Spacing.m) {
                RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                    .fill(LinearGradient(colors: [theme.glow, Theme.surfaceRaised], startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 56, height: 56)
                    .overlay { Image(systemName: "moon.stars.fill").foregroundStyle(.white) }
                VStack(alignment: .leading, spacing: 8) {
                    Capsule().fill(accent).frame(width: 132, height: 8)
                    Capsule().fill(Theme.textTertiary).frame(width: 84, height: 6)
                    ZStack(alignment: .leading) {
                        Capsule().fill(Theme.separator)
                        Capsule().fill(accent).frame(width: 96)
                    }
                    .frame(height: 4)
                }
                Image(systemName: "pause.fill").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.onAccent)
                    .frame(width: 36, height: 36).background(accent, in: Circle())
            }
            .padding(Spacing.m)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Radius.l, style: .continuous))
            HStack(spacing: 0) {
                ForEach(AppTab.allCases) { tab in
                    Image(systemName: tab == .home ? tab.selectedSymbol : tab.symbol)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(tab == .home ? accent : Theme.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background { if tab == .home { Capsule().fill(accent.opacity(0.16)) } }
                }
            }
            .padding(4)
            .background(Theme.surfaceRaised, in: Capsule())
        }
        .padding(Spacing.l)
        .background {
            ZStack {
                Theme.background
                LinearGradient(colors: [theme.glow.opacity(theme.isLight ? 0.25 : 0.55), .clear], startPoint: .top, endPoint: .center)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: Radius.xl, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: Radius.xl, style: .continuous).strokeBorder(Theme.separator) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of the \(theme.name) theme")
    }
}

/// One theme drawn as a tiny screen: title, two covers and the mini player.
private struct ThemeCard: View {
    let theme: AppTheme
    let accent: Color
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        let ink: Color = theme.isLight ? .black : .white
        Button(action: action) {
            VStack(spacing: Spacing.s) {
                VStack(alignment: .leading, spacing: 6) {
                    Capsule().fill(ink.opacity(0.85)).frame(width: 40, height: 6)
                    HStack(spacing: 6) {
                        cover(theme.glow)
                        cover(color(theme.surfaces.raised))
                    }
                    Spacer(minLength: 0)
                    HStack(spacing: 4) {
                        Circle().fill(accent).frame(width: 10, height: 10)
                        Capsule().fill(ink.opacity(0.35)).frame(height: 4)
                    }
                    .padding(5)
                    .background(color(theme.surfaces.raised), in: Capsule())
                }
                .padding(10)
                .frame(height: 96)
                .background {
                    ZStack {
                        color(theme.surfaces.background)
                        LinearGradient(colors: [theme.glow.opacity(theme.isLight ? 0.25 : 0.45), .clear], startPoint: .top, endPoint: .center)
                    }
                }
                // Each card keeps its own light or dark look, whatever theme is active.
                .environment(\.colorScheme, theme.colorScheme)
                .clipShape(RoundedRectangle(cornerRadius: Radius.l, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.l, style: .continuous)
                        .strokeBorder(isSelected ? accent : Theme.separator, lineWidth: isSelected ? 3 : 1)
                }
                HStack(spacing: 4) {
                    if isSelected { Image(systemName: "checkmark.circle.fill").foregroundStyle(accent) }
                    Text(theme.name).foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
                }
                .font(AppFont.subhead.weight(isSelected ? .semibold : .regular))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("\(theme.name) theme")
        .accessibilityIdentifier("theme-\(theme.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func cover(_ fill: Color) -> some View {
        RoundedRectangle(cornerRadius: 6, style: .continuous).fill(fill).aspectRatio(1, contentMode: .fit)
    }

    private func color(_ hex: UInt32) -> Color { Color(uiColor: UIColor(hex: hex)) }
}

private struct AccentButton: View {
    let accent: AccentTheme
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: Spacing.s) {
                Circle().fill(accent.color)
                    .frame(width: 44, height: 44)
                    .overlay { if isSelected { Image(systemName: "checkmark").font(.system(size: 17, weight: .bold)).foregroundStyle(Theme.onAccent) } }
                    .padding(4)
                    .overlay { Circle().strokeBorder(isSelected ? accent.color : .clear, lineWidth: 2) }
                Text(accent.name).font(AppFont.caption).foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(accent.name)
        .accessibilityIdentifier("accent-\(accent.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
