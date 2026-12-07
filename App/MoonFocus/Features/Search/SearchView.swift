import MoonCore
import SwiftUI

struct SearchView: View {
    @Environment(AppModel.self) private var app
    @FocusState private var focused: Bool
    @State private var text = ""
    @State private var submitted = 0
    @State private var trending: [Artist] = []
    @State private var genres: [Genre] = []

    var body: some View {
        let search = app.search
        VStack(spacing: 0) {
            searchField
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Spacing.xl) {
                    if text.trimmingCharacters(in: .whitespaces).isEmpty { idleContent } else { resultsContent }
                }
                .padding(.vertical, Spacing.l)
            }
            .scrollDismissesKeyboard(.immediately)
            .scrollIndicators(.hidden)
        }
        .navigationBarHidden(true)
        .task { await loadBrowse() }
        .onChange(of: text) { _, new in search.updateQuery(new) }
    }

    private var searchField: some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: "magnifyingglass").foregroundStyle(Theme.textSecondary)
            TextField("Songs, artists, albums, playlists", text: $text)
                .focused($focused)
                .submitLabel(.search)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
                .onSubmit { app.search.commit(text); submitted += 1 }
                .foregroundStyle(Theme.textPrimary)
            if !text.isEmpty {
                Button { text = ""; focused = true } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.textSecondary) }
                    .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, Spacing.l).frame(height: 48)
        .glassCapsule(interactive: true)
        .padding(.horizontal, Spacing.page).padding(.top, Spacing.s)
    }

    // MARK: Idle

    @ViewBuilder private var idleContent: some View {
        let search = app.search
        if !search.recents.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.s) {
                HStack {
                    SectionHeader(title: "Recent searches")
                    Button("Clear") { search.clearRecents() }.font(AppFont.subhead).padding(.trailing, Spacing.page)
                }
                ForEach(search.recents, id: \.self) { q in
                    HStack {
                        Button { text = q; search.commit(q) } label: {
                            Label(q, systemImage: "clock.arrow.circlepath").foregroundStyle(Theme.textPrimary).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        Button { search.removeRecent(q) } label: { Image(systemName: "xmark").foregroundStyle(Theme.textTertiary).frame(width: 36, height: 36) }
                            .accessibilityLabel("Remove \(q)")
                    }
                    .padding(.horizontal, Spacing.page)
                }
            }
        }
        if !trending.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.m) {
                SectionHeader(title: "Trending artists")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Spacing.s) {
                        ForEach(trending.prefix(12)) { a in GlassChip(title: a.name) { text = a.name; app.search.commit(a.name) } }
                    }.padding(.horizontal, Spacing.page)
                }
            }
        }
        if !genres.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.m) {
                SectionHeader(title: "Browse genres")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: Spacing.m), GridItem(.flexible())], spacing: Spacing.m) {
                    ForEach(genres) { g in
                        NavigationLink(value: Route.genre(g)) {
                            Text(g.name).font(AppFont.headline).foregroundStyle(Theme.textPrimary)
                                .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading).padding(.horizontal, Spacing.l)
                                .cardSurface()
                        }.buttonStyle(.plain)
                    }
                }.padding(.horizontal, Spacing.page)
            }
        }
    }

    // MARK: Results

    @ViewBuilder private var resultsContent: some View {
        let search = app.search
        let suggestions = search.suggestions(for: text)
        if !suggestions.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(suggestions.prefix(4), id: \.self) { s in
                    Button { text = s; search.commit(s) } label: {
                        Label(s, systemImage: "clock").foregroundStyle(Theme.textSecondary).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }.padding(.horizontal, Spacing.page)
        }
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Spacing.s) {
                GlassChip(title: "All", isSelected: search.scope == nil) { search.scope = nil }
                ForEach(SearchScope.allCases) { s in GlassChip(title: s == .tracks ? "Songs" : s.title, isSelected: search.scope == s) { search.scope = s } }
            }.padding(.horizontal, Spacing.page)
        }
        if search.scope == nil || search.scope == .tracks {
            YouTubeSection(query: text.trimmingCharacters(in: .whitespaces), submitted: submitted)
        }
        switch search.state {
        case .idle: EmptyView()
        case .loading: ProgressView().frame(maxWidth: .infinity, minHeight: 120)
        case .failed(let m): ErrorStateView(message: m) { search.retry() }
        case .loaded(let r):
            if r.isEmpty { EmptyStateView(symbol: "magnifyingglass", title: "No results", message: "Nothing matched “\(text)”. Try a different spelling.") }
            else { resultSections(r, scope: search.scope) }
        }
    }

    @ViewBuilder private func resultSections(_ r: SearchResults, scope: SearchScope?) -> some View {
        if scope == nil || scope == .tracks {
            songSection("Songs", r.tracks, limit: scope == nil ? 4 : 50)
        }
        if (scope == nil || scope == .artists) && !r.artists.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.m) {
                SectionHeader(title: "Artists")
                if scope == nil {
                    HorizontalShelf {
                        ForEach(r.artists) { a in
                            NavigationLink(value: Route.artist(a)) { MediaCard(title: a.name, artworkURL: a.imageURL, width: 104, isCircle: true) }.buttonStyle(PressableStyle(scale: 0.96))
                        }
                    }
                } else {
                    ForEach(r.artists) { a in
                        NavigationLink(value: Route.artist(a)) {
                            HStack(spacing: Spacing.m) {
                                ArtworkView(url: a.imageURL, pixelSize: 56, isCircle: true).frame(width: 56, height: 56)
                                Text(a.name).foregroundStyle(Theme.textPrimary)
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(Theme.textTertiary)
                            }
                            .padding(.horizontal, Spacing.page)
                            .contentShape(Rectangle()) // the empty middle of the row must open the artist too
                        }.buttonStyle(.plain).accessibilityIdentifier("artistRow")
                    }
                }
            }
        }
        if (scope == nil || scope == .albums) && !r.albums.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.m) {
                SectionHeader(title: "Albums")
                HorizontalShelf {
                    ForEach(r.albums) { a in
                        NavigationLink(value: Route.album(a)) { MediaCard(title: a.title, subtitle: a.artistName, artworkURL: a.artworkURL, width: 132) }.buttonStyle(PressableStyle(scale: 0.96))
                    }
                }
            }
        }
        if (scope == nil || scope == .playlists) && !r.playlists.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.m) {
                SectionHeader(title: "Playlists")
                HorizontalShelf {
                    ForEach(r.playlists) { p in
                        NavigationLink(value: Route.playlist(p)) { MediaCard(title: p.title, subtitle: p.creatorName, artworkURL: p.artworkURL, width: 132) }.buttonStyle(PressableStyle(scale: 0.96))
                    }
                }
            }
        }
        Text("Podcasts aren't available from the connected music sources.").font(AppFont.caption).foregroundStyle(Theme.textTertiary).padding(.horizontal, Spacing.page)
    }

    @ViewBuilder private func songSection(_ title: String, _ tracks: [Track], limit: Int) -> some View {
        if !tracks.isEmpty {
            VStack(alignment: .leading, spacing: Spacing.m) {
                SectionHeader(title: title)
                VStack(spacing: Spacing.s) {
                    ForEach(tracks.prefix(limit)) { t in TrackRow(track: t, list: tracks) }
                }.padding(.horizontal, Spacing.page)
            }
        }
    }

    private func loadBrowse() async {
        guard trending.isEmpty, let p = app.provider(with: .charts) else { return }
        if let c = try? await p.charts(genreID: nil) { trending = c.artists }
        if let g = try? await p.genres() { genres = g }
    }
}
