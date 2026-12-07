import MoonCore
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var app
    @State private var cacheBytes = CacheManager.diskUsageBytes
    @State private var confirmClearHistory = false

    var body: some View {
        @Bindable var settings = app.settings
        List {
            Section {
                NavigationLink {
                    AppearanceView().themedScreen()
                } label: {
                    HStack(spacing: Spacing.m) {
                        Circle().fill(settings.theme.glow)
                            .frame(width: 36, height: 36)
                            .overlay { Circle().fill(settings.accent.color).frame(width: 14, height: 14) }
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Appearance").foregroundStyle(Theme.textPrimary)
                            Text("\(settings.theme.name) theme, \(settings.accent.name) accent")
                                .font(AppFont.caption).foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
                .accessibilityIdentifier("appearanceLink")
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
