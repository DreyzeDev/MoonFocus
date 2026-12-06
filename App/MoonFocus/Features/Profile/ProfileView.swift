import MoonCore
import PhotosUI
import SwiftUI

struct ProfileView: View {
    @Environment(AppModel.self) private var app
    @State private var photo: PhotosPickerItem?
    @State private var showName = false
    @State private var name = ""

    var body: some View {
        let stats = ListeningStats.compute(from: app.library.history)
        let avatarURL = app.settings.avatarFilename.map { LocalFileLocator.url(forFilename: $0) }
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Spacing.xl) {
                VStack(spacing: Spacing.m) {
                    PhotosPicker(selection: $photo, matching: .images) {
                        ZStack(alignment: .bottomTrailing) {
                            ArtworkView(url: avatarURL, pixelSize: 200, isCircle: true)
                                .frame(width: 112, height: 112)
                            Image(systemName: "camera.fill").font(.caption).foregroundStyle(.black).padding(7).background(Circle().fill(Color.accentColor))
                        }
                    }.accessibilityLabel("Change profile picture")
                    Button { name = app.settings.username; showName = true } label: {
                        Text(app.settings.username).font(AppFont.largeTitle).foregroundStyle(Theme.textPrimary)
                    }.accessibilityHint("Double tap to change username")
                    Text("\(app.library.followedArtists.count) artists followed · \(app.library.playlists.count) playlists")
                        .font(AppFont.subhead).foregroundStyle(Theme.textSecondary)
                }
                .frame(maxWidth: .infinity)

                HStack(spacing: Spacing.m) {
                    statTile("\(stats.totalPlays)", "Plays")
                    statTile(Format.longDuration(stats.totalListeningSeconds), "Listened")
                    statTile("\(app.library.likedTracks.count)", "Liked")
                }.padding(.horizontal, Spacing.page)

                if !stats.topArtists.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.m) {
                        SectionHeader(title: "Top artists")
                        ForEach(Array(stats.topArtists.enumerated()), id: \.offset) { i, a in
                            HStack {
                                Text("\(i + 1)").font(AppFont.mono).foregroundStyle(Theme.textTertiary).frame(width: 24)
                                Text(a.name).foregroundStyle(Theme.textPrimary)
                                Spacer()
                                Text("\(a.plays) plays").font(AppFont.caption).foregroundStyle(Theme.textSecondary)
                            }.padding(.horizontal, Spacing.page).accessibilityElement(children: .combine)
                        }
                    }
                }

                if !app.library.followedArtists.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.m) {
                        SectionHeader(title: "Favorite artists")
                        HorizontalShelf {
                            ForEach(app.library.followedArtists) { a in
                                NavigationLink(value: Route.artist(a)) { MediaCard(title: a.name, artworkURL: a.imageURL, width: 96, isCircle: true) }.buttonStyle(PressableStyle(scale: 0.96))
                            }
                        }
                    }
                }

                if !app.library.playlists.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.m) {
                        SectionHeader(title: "Your playlists", subtitle: "Stored on this device. Sharing needs an online account service, which isn't connected.")
                        HorizontalShelf {
                            ForEach(app.library.playlists) { p in
                                NavigationLink(value: Route.userPlaylist(p.id)) {
                                    VStack(alignment: .leading, spacing: Spacing.s) {
                                        PlaylistCover(playlist: p).frame(width: 130, height: 130)
                                        Text(p.name).font(AppFont.subhead.weight(.semibold)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                                    }.frame(width: 130)
                                }.buttonStyle(PressableStyle(scale: 0.96))
                            }
                        }
                    }
                }

                let recents = app.library.recentTracks(limit: 8)
                if !recents.isEmpty {
                    VStack(alignment: .leading, spacing: Spacing.m) {
                        SectionHeader(title: "Recently played")
                        VStack(spacing: Spacing.s) { ForEach(recents) { TrackRow(track: $0, list: recents) } }.padding(.horizontal, Spacing.page)
                    }
                }

                NavigationLink(value: Route.settings) {
                    HStack {
                        Label("Settings", systemImage: "gearshape").foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(Theme.textTertiary)
                    }
                    .padding(Spacing.l)
                    .glass(in: RoundedRectangle(cornerRadius: Radius.l, style: .continuous), interactive: true)
                    .padding(.horizontal, Spacing.page)
                }.buttonStyle(.plain).accessibilityIdentifier("profileSettings")
            }
            .padding(.vertical, Spacing.l)
        }
        .scrollIndicators(.hidden)
        .navigationBarHidden(true)
        .alert("Username", isPresented: $showName) {
            TextField("Username", text: $name)
            Button("Save") { let t = name.trimmingCharacters(in: .whitespaces); if !t.isEmpty { app.settings.username = t } }
            Button("Cancel", role: .cancel) {}
        }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let file = app.saveImageData(data, name: "avatar") {
                    app.settings.avatarFilename = file
                } else { app.showToast("Couldn't use that image") }
                photo = nil
            }
        }
    }

    private func statTile(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(.title2, weight: .bold)).foregroundStyle(Theme.textPrimary).minimumScaleFactor(0.6).lineLimit(1)
            Text(label).font(AppFont.caption).foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity).padding(.vertical, Spacing.m)
        .glass(in: RoundedRectangle(cornerRadius: Radius.l, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
