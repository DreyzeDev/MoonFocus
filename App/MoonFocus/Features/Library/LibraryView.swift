import MoonCore
import SwiftUI
import UniformTypeIdentifiers

enum LibrarySection: String, CaseIterable, Identifiable {
    case playlists = "Playlists", liked = "Liked", albums = "Albums", artists = "Artists", history = "History", files = "My Files"
    var id: String { rawValue }
}

struct LibraryView: View {
    @Environment(AppModel.self) private var app
    @State private var section: LibrarySection = .playlists
    @State private var sort: LibrarySort = .recentlyAdded
    @State private var filter = ""
    @State private var showNewPlaylist = false
    @State private var newName = ""
    @State private var showImporter = false

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: Spacing.l) {
                HStack {
                    Text("Library").font(AppFont.largeTitle).foregroundStyle(Theme.textPrimary).accessibilityAddTraits(.isHeader)
                    Spacer()
                    if section == .playlists {
                        GlassIconButton(systemName: "plus", label: "New playlist") { newName = ""; showNewPlaylist = true }
                    } else if section == .files {
                        GlassIconButton(systemName: "square.and.arrow.down", label: "Import audio files") { showImporter = true }
                    }
                }.padding(.horizontal, Spacing.page)

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Spacing.s) {
                        ForEach(LibrarySection.allCases) { s in GlassChip(title: s.rawValue, isSelected: section == s) { section = s } }
                    }.padding(.horizontal, Spacing.page)
                }

                if showsFilter { filterBar }
                content
            }
            .padding(.vertical, Spacing.l)
        }
        .scrollIndicators(.hidden)
        .navigationBarHidden(true)
        .alert("New Playlist", isPresented: $showNewPlaylist) {
            TextField("Name", text: $newName)
            Button("Create") { let p = app.library.createPlaylist(name: newName); app.showToast("Created “\(p.name)”") }
            Button("Cancel", role: .cancel) {}
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.audio], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): Task { await app.importFiles(urls) }
            case .failure(let e): app.showToast("Import failed: \(e.localizedDescription)")
            }
        }
    }

    private var showsFilter: Bool { [.liked, .files].contains(section) }

    private var filterBar: some View {
        HStack(spacing: Spacing.s) {
            HStack {
                Image(systemName: "line.3.horizontal.decrease").foregroundStyle(Theme.textSecondary)
                TextField("Filter", text: $filter).foregroundStyle(Theme.textPrimary).autocorrectionDisabled()
            }
            .padding(.horizontal, Spacing.m).frame(height: 40).background(Theme.surface, in: Capsule())
            Menu {
                Picker("Sort", selection: $sort) { ForEach(LibrarySort.allCases) { Text($0.label).tag($0) } }
            } label: {
                Image(systemName: "arrow.up.arrow.down").foregroundStyle(Theme.textPrimary).frame(width: 40, height: 40).background(Theme.surface, in: Circle())
            }.accessibilityLabel("Sort")
        }.padding(.horizontal, Spacing.page)
    }

    @ViewBuilder private var content: some View {
        switch section {
        case .playlists: playlists
        case .liked: trackList(LibraryStore.sorted(LibraryStore.filtered(app.library.likedTracks, matching: filter), by: sort),
                               empty: ("heart", "No liked songs yet", "Tap the heart in the player to save a track here."))
        case .albums: albums
        case .artists: artists
        case .history: history
        case .files: files
        }
    }

    private var playlists: some View {
        VStack(spacing: Spacing.m) {
            if app.library.playlists.isEmpty {
                EmptyStateView(symbol: "music.note.list", title: "No playlists", message: "Create a playlist, or save one from a catalogue page.")
            }
            ForEach(app.library.playlists) { p in
                NavigationLink(value: Route.userPlaylist(p.id)) {
                    HStack(spacing: Spacing.m) {
                        PlaylistCover(playlist: p).frame(width: 64, height: 64)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.name).font(AppFont.body.weight(.semibold)).foregroundStyle(Theme.textPrimary).lineLimit(1)
                            Text("\(p.tracks.count) tracks").font(AppFont.caption).foregroundStyle(Theme.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(Theme.textTertiary)
                    }
                    .padding(.horizontal, Spacing.page).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu { Button(role: .destructive) { app.library.deletePlaylist(p.id) } label: { Label("Delete Playlist", systemImage: "trash") } }
            }
        }
    }

    private var albums: some View {
        Group {
            if app.library.savedAlbums.isEmpty {
                EmptyStateView(symbol: "square.stack", title: "No saved albums", message: "Save an album from its page to keep it here.")
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: Spacing.m), GridItem(.flexible())], spacing: Spacing.l) {
                    ForEach(app.library.savedAlbums) { a in
                        NavigationLink(value: Route.album(a)) { MediaCard(title: a.title, subtitle: a.artistName, artworkURL: a.artworkURL, width: 160) }.buttonStyle(PressableStyle(scale: 0.97))
                    }
                }.padding(.horizontal, Spacing.page)
            }
        }
    }

    private var artists: some View {
        Group {
            if app.library.followedArtists.isEmpty {
                EmptyStateView(symbol: "person.2", title: "Not following anyone", message: "Follow artists to find them here.")
            } else {
                ForEach(app.library.followedArtists) { a in
                    NavigationLink(value: Route.artist(a)) {
                        HStack(spacing: Spacing.m) {
                            ArtworkView(url: a.imageURL, pixelSize: 64, isCircle: true).frame(width: 64, height: 64)
                            Text(a.name).font(AppFont.body.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                            Spacer()
                        }.padding(.horizontal, Spacing.page).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
            }
        }
    }

    private var history: some View {
        VStack(alignment: .leading, spacing: Spacing.m) {
            if app.library.history.isEmpty {
                EmptyStateView(symbol: "clock", title: "No listening history", message: app.settings.recordsHistory ? "Tracks you play will show up here." : "History recording is off in Settings → Privacy.")
            } else {
                HStack {
                    Text("\(app.library.history.count) plays").font(AppFont.subhead).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Button("Clear") { app.library.clearHistory() }.font(AppFont.subhead)
                }.padding(.horizontal, Spacing.page)
                let tracks = app.library.history.prefix(100).map(\.track)
                VStack(spacing: Spacing.s) {
                    ForEach(Array(app.library.history.prefix(100))) { e in
                        VStack(alignment: .leading, spacing: 2) {
                            TrackRow(track: e.track, list: tracks)
                            Text(e.playedAt.formatted(.relative(presentation: .named))).font(AppFont.caption2Medium).foregroundStyle(Theme.textTertiary)
                                .padding(.leading, 64)
                        }
                    }
                }.padding(.horizontal, Spacing.page)
            }
        }
    }

    private var files: some View {
        let tracks = LibraryStore.sorted(LibraryStore.filtered(app.localTracks, matching: filter), by: sort)
        return VStack(alignment: .leading, spacing: Spacing.m) {
            if tracks.isEmpty && filter.isEmpty {
                EmptyStateView(symbol: "folder", title: "Bring your own music",
                               message: "Import audio files you own. They play in full and work offline.")
                Button { showImporter = true } label: { Label("Import Files", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity) }
                    .buttonStyle(PrimaryButtonStyle()).padding(.horizontal, Spacing.page)
            } else {
                PlayShuffleButtons(tracks: tracks)
                VStack(spacing: Spacing.s) {
                    ForEach(tracks) { t in
                        TrackRow(track: t, list: tracks)
                            .contextMenu { Button(role: .destructive) { app.removeLocal(t) } label: { Label("Remove from App", systemImage: "trash") } }
                    }
                }.padding(.horizontal, Spacing.page)
            }
        }
    }

    @ViewBuilder
    private func trackList(_ tracks: [Track], empty: (String, String, String)) -> some View {
        if tracks.isEmpty {
            EmptyStateView(symbol: empty.0, title: empty.1, message: empty.2)
        } else {
            PlayShuffleButtons(tracks: tracks)
            VStack(spacing: Spacing.s) { ForEach(tracks) { TrackRow(track: $0, list: tracks) } }.padding(.horizontal, Spacing.page)
        }
    }
}

/// Custom artwork if set, otherwise a 2x2 mosaic of the first tracks' covers.
struct PlaylistCover: View {
    @Environment(AppModel.self) private var app
    let playlist: UserPlaylist

    var body: some View {
        if let url = app.artworkURL(for: playlist) {
            ArtworkView(url: url, cornerRadius: Radius.m, pixelSize: 300)
        } else {
            let covers = playlist.coverURLs
            if covers.count >= 4 {
                Grid(horizontalSpacing: 1, verticalSpacing: 1) {
                    GridRow { cell(covers[0]); cell(covers[1]) }
                    GridRow { cell(covers[2]); cell(covers[3]) }
                }
                .aspectRatio(1, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: Radius.m, style: .continuous))
            } else {
                ArtworkView(url: covers.first, cornerRadius: Radius.m, pixelSize: 300)
            }
        }
    }

    private func cell(_ url: URL) -> some View { ArtworkView(url: url, cornerRadius: 0, pixelSize: 150) }
}

struct AddToPlaylistSheet: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let track: Track
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        TextField("New playlist", text: $newName).submitLabel(.done)
                        Button("Create") {
                            let p = app.library.createPlaylist(name: newName, tracks: [track])
                            app.showToast("Added to “\(p.name)”"); dismiss()
                        }.disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                Section("Your playlists") {
                    if app.library.playlists.isEmpty { Text("No playlists yet.").foregroundStyle(Theme.textSecondary) }
                    ForEach(app.library.playlists) { p in
                        Button {
                            let added = app.library.add(track, to: p.id)
                            app.showToast(added ? "Added to “\(p.name)”" : "Already in “\(p.name)”")
                            Haptics.success(); dismiss()
                        } label: {
                            HStack {
                                PlaylistCover(playlist: p).frame(width: 44, height: 44)
                                VStack(alignment: .leading) { Text(p.name).foregroundStyle(Theme.textPrimary); Text("\(p.tracks.count) tracks").font(AppFont.caption).foregroundStyle(Theme.textSecondary) }
                                Spacer()
                                if p.tracks.contains(track) { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("Add to Playlist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(.ultraThinMaterial)
    }
}
