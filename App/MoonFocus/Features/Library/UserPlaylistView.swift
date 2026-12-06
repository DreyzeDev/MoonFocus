import MoonCore
import PhotosUI
import SwiftUI

struct UserPlaylistView: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss
    let playlistID: UUID
    @State private var editMode: EditMode = .inactive
    @State private var showRename = false
    @State private var name = ""
    @State private var showDescription = false
    @State private var descriptionText = ""
    @State private var photo: PhotosPickerItem?
    @State private var confirmDelete = false

    var body: some View {
        if let playlist = app.library.playlist(playlistID) {
            List {
                Section {
                    VStack(spacing: Spacing.m) {
                        PlaylistCover(playlist: playlist).frame(width: 220, height: 220)
                            .shadow(color: .black.opacity(0.4), radius: 20, y: 10)
                        Text(playlist.name).font(AppFont.largeTitle).foregroundStyle(Theme.textPrimary).multilineTextAlignment(.center)
                        if !playlist.details.isEmpty { Text(playlist.details).font(AppFont.subhead).foregroundStyle(Theme.textSecondary).multilineTextAlignment(.center) }
                        Text("\(playlist.tracks.count) tracks · \(Format.longDuration(playlist.totalDuration))").font(AppFont.caption).foregroundStyle(Theme.textTertiary)
                        PlayShuffleButtons(tracks: playlist.tracks).padding(.horizontal, -Spacing.page + Spacing.s)
                    }
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear).listRowSeparator(.hidden)
                }
                Section {
                    if playlist.tracks.isEmpty {
                        EmptyStateView(symbol: "music.note", title: "Empty playlist", message: "Use “Add to Playlist” on any track.")
                            .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    }
                    ForEach(playlist.tracks) { t in
                        TrackRow(track: t, list: playlist.tracks)
                            .listRowBackground(Color.clear).listRowSeparator(.hidden)
                    }
                    .onDelete { offsets in app.library.removeTracks(at: Array(offsets), from: playlistID) }
                    .onMove { from, to in
                        guard let f = from.first else { return }
                        // SwiftUI's `to` is an insertion index; convert to the item's final index.
                        app.library.moveTrack(in: playlistID, from: f, to: to > f ? to - 1 : to)
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .environment(\.editMode, $editMode)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { EditButton() }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button { name = playlist.name; showRename = true } label: { Label("Rename", systemImage: "pencil") }
                        Button { descriptionText = playlist.details; showDescription = true } label: { Label("Edit Description", systemImage: "text.alignleft") }
                        if playlist.customArtworkFilename != nil {
                            Button { app.library.setArtwork(playlistID, filename: nil) } label: { Label("Remove Custom Cover", systemImage: "photo.badge.minus") }
                        }
                        Button(role: .destructive) { confirmDelete = true } label: { Label("Delete Playlist", systemImage: "trash") }
                    } label: { Image(systemName: "ellipsis.circle") }
                }
                ToolbarItem(placement: .topBarLeading) {
                    PhotosPicker(selection: $photo, matching: .images) { Image(systemName: "photo") }.accessibilityLabel("Choose cover image")
                }
            }
            .alert("Rename Playlist", isPresented: $showRename) {
                TextField("Name", text: $name)
                Button("Save") { app.library.renamePlaylist(playlistID, to: name) }
                Button("Cancel", role: .cancel) {}
            }
            .alert("Description", isPresented: $showDescription) {
                TextField("Description", text: $descriptionText)
                Button("Save") { app.library.setDescription(playlistID, descriptionText) }
                Button("Cancel", role: .cancel) {}
            }
            .confirmationDialog("Delete “\(playlist.name)”?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete Playlist", role: .destructive) { app.library.deletePlaylist(playlistID); dismiss() }
            }
            .onChange(of: photo) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let file = app.saveImageData(data, name: "playlist") {
                        app.library.setArtwork(playlistID, filename: file)
                    } else { app.showToast("Couldn't use that image") }
                    photo = nil
                }
            }
        } else {
            EmptyStateView(symbol: "questionmark.folder", title: "Playlist not found", message: "It may have been deleted.")
        }
    }
}
