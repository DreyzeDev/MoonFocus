import MoonCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @State private var cacheBytes = CacheManager.diskUsageBytes
    @State private var confirmClearHistory = false

    var body: some View {
        @Bindable var settings = app.settings
        List {
            Section("Theme") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.m), count: 3), spacing: Spacing.m) {
                    ForEach(AppTheme.allCases) { theme in
                        ThemeSwatch(theme: theme, isSelected: settings.theme == theme) { settings.theme = theme; Haptics.selection() }
                    }
                }.padding(.vertical, 6)
            }
            .listRowBackground(Theme.surface)

            Section("Accent colour") {
                HStack(spacing: Spacing.l) {
                    ForEach(AccentTheme.allCases) { t in
                        Button { settings.accent = t; Haptics.selection() } label: {
                            Circle().fill(t.color).frame(width: 36, height: 36)
                                .overlay { if settings.accent == t { Image(systemName: "checkmark").font(.caption.bold()).foregroundStyle(Theme.onAccent) } }
                        }
                        .buttonStyle(.plain).accessibilityLabel(t.name).accessibilityAddTraits(settings.accent == t ? .isSelected : [])
                    }
                }.padding(.vertical, 4)
                Text("Accent colour tints controls and highlights.").font(AppFont.caption).foregroundStyle(Theme.textSecondary)
            }
            .listRowBackground(Theme.surface)

            Section("Playback") {
                Toggle("Haptic feedback", isOn: $settings.hapticsEnabled)
                Text("Crossfade and equalizer aren't available yet: they need a different audio pipeline than the one used for streaming. Audio quality is set by each music source (previews are fixed-quality clips).")
                    .font(AppFont.caption).foregroundStyle(Theme.textSecondary)
            }
            .listRowBackground(Theme.surface)

            Section("Music sources") {
                ForEach(app.registry.all, id: \.id) { p in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(p.displayName).foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Text(p.capabilities.contains(.fullPlayback) ? "Full playback" : "Previews").font(AppFont.caption).foregroundStyle(Color.accentColor)
                        }
                        Text(p.limitationsSummary).font(AppFont.caption).foregroundStyle(Theme.textSecondary)
                    }.padding(.vertical, 2)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("Apple Music & SoundCloud").foregroundStyle(Theme.textPrimary)
                    Text("Not connected. Apple Music needs the MusicKit entitlement and its own playback path; SoundCloud needs an approved API application and sign-in. The provider layer is ready for both, but neither is claimed here.")
                        .font(AppFont.caption).foregroundStyle(Theme.textSecondary)
                }.padding(.vertical, 2)
            }
            .listRowBackground(Theme.surface)

            Section("Privacy") {
                Toggle("Save listening history", isOn: Binding(get: { app.settings.recordsHistory }, set: { app.setRecordsHistory($0) }))
                Button("Clear listening history", role: .destructive) { confirmClearHistory = true }
                Button("Clear search history", role: .destructive) { app.search.clearRecents() }
                Text("Everything is stored on this device only. No account is created and nothing is uploaded.").font(AppFont.caption).foregroundStyle(Theme.textSecondary)
            }
            .listRowBackground(Theme.surface)

            Section("Storage") {
                HStack { Text("Image cache"); Spacer(); Text(ByteCountFormatter.string(fromByteCount: Int64(cacheBytes), countStyle: .file)).foregroundStyle(Theme.textSecondary) }
                Button("Clear image cache") { Task { await CacheManager.clear(); cacheBytes = CacheManager.diskUsageBytes; app.showToast("Cache cleared") } }
                HStack { Text("Imported files"); Spacer(); Text("\(app.localTracks.count)").foregroundStyle(Theme.textSecondary) }
            }
            .listRowBackground(Theme.surface)

            Section("About") {
                HStack { Text("Version"); Spacer(); Text(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "–").foregroundStyle(Theme.textSecondary) }
                Text("Lyrics are provided by LRCLIB. Catalogue data and previews are provided by Deezer's public API, full-length songs by Audius.").font(AppFont.caption).foregroundStyle(Theme.textSecondary)
            }
            .listRowBackground(Theme.surface)
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Clear all listening history?", isPresented: $confirmClearHistory, titleVisibility: .visible) {
            Button("Clear History", role: .destructive) { app.library.clearHistory() }
        }
        .onAppear { cacheBytes = CacheManager.diskUsageBytes }
    }
}

/// A miniature of the theme: its background, glow and a card.
private struct ThemeSwatch: View {
    let theme: AppTheme
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 6) {
                ZStack(alignment: .bottom) {
                    Color(uiColor: UIColor(hex: theme.surfaces.background))
                    LinearGradient(colors: [theme.glow.opacity(0.7), .clear], startPoint: .top, endPoint: .bottom)
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(Color(uiColor: UIColor(hex: theme.surfaces.raised))).frame(height: 16).padding(8)
                }
                .frame(height: 64)
                .clipShape(RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.m, style: .continuous)
                        .strokeBorder(isSelected ? Color.accentColor : Theme.separator, lineWidth: isSelected ? 2.5 : 1)
                }
                Text(theme.name).font(AppFont.caption).foregroundStyle(isSelected ? Theme.textPrimary : Theme.textSecondary)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(theme.name) theme")
        .accessibilityIdentifier("theme-\(theme.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
