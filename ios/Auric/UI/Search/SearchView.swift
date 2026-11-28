import SwiftUI

enum SearchScopeFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case songs = "Songs"
    case albums = "Albums"
    case artists = "Artists"
    case playlists = "Playlists"

    var id: String { rawValue }
}

struct SearchView: View {
    @Bindable var appState: AppState
    @State private var query: String = ""
    @State private var scope: SearchScopeFilter = .all
    @State private var matchingTracks: [EffectiveTrack] = []

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var matchingArtists: [ArtistRecord] {
        guard !trimmedQuery.isEmpty else { return [] }
        return appState.artists.filter {
            $0.name.localizedCaseInsensitiveContains(trimmedQuery)
        }
    }

    private var matchingAlbums: [AlbumRecord] {
        guard !trimmedQuery.isEmpty else { return [] }
        return appState.albums.filter {
            $0.title.localizedCaseInsensitiveContains(trimmedQuery) ||
            $0.albumArtist.localizedCaseInsensitiveContains(trimmedQuery)
        }
    }

    private var matchingPlaylists: [PlaylistWithTracks] {
        guard !trimmedQuery.isEmpty else { return [] }
        return appState.playlists.filter {
            $0.playlist.name.localizedCaseInsensitiveContains(trimmedQuery)
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if !trimmedQuery.isEmpty {
                    Picker("Scope", selection: $scope) {
                        ForEach(SearchScopeFilter.allCases) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 8)
                }

                List {
                    if trimmedQuery.isEmpty {
                        if !appState.recentSearches.isEmpty {
                            Section {
                                ForEach(appState.recentSearches, id: \.self) { recent in
                                    Button {
                                        query = recent
                                    } label: {
                                        HStack {
                                            Image(systemName: "clock")
                                                .foregroundStyle(.secondary)
                                            Text(recent)
                                                .foregroundStyle(.primary)
                                            Spacer()
                                        }
                                    }
                                }
                            } header: {
                                HStack {
                                    Text("Recent Searches")
                                    Spacer()
                                    Button("Clear") {
                                        appState.clearRecentSearches()
                                    }
                                    .font(.caption)
                                }
                            }
                        }

                        if !appState.genres.isEmpty {
                            Section("Browse by Genre") {
                                ForEach(appState.genres.prefix(12)) { genre in
                                    NavigationLink {
                                        let genreTracks = appState.tracks.filter {
                                            let g = ($0.genre ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                                            return (g.isEmpty ? "Unspecified Genre" : g) == genre.name
                                        }
                                        List(genreTracks) { track in
                                            TrackRowView(track: track, appState: appState, queueContext: genreTracks)
                                        }
                                        .listStyle(.plain)
                                        .navigationTitle(genre.name)
                                    } label: {
                                        HStack {
                                            Image(systemName: "guitars")
                                                .foregroundStyle(AuricTheme.defaultPinkRed)
                                            Text(genre.name)
                                            Spacer()
                                            Text("\(genre.trackCount) songs")
                                                .font(.caption)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                }
                            }
                        } else {
                            ContentUnavailableView(
                                "Search Your Local Library",
                                systemImage: "magnifyingglass",
                                description: Text("Instant SQLite FTS5 full-text search across songs, albums, artists, composers, and playlists.")
                            )
                        }
                    } else {
                        if (scope == .all || scope == .artists) && !matchingArtists.isEmpty {
                            Section("Artists") {
                                ForEach(matchingArtists.prefix(scope == .all ? 4 : 50)) { artist in
                                    NavigationLink {
                                        ArtistDetailView(artist: artist, appState: appState)
                                    } label: {
                                        HStack(spacing: 12) {
                                            ArtworkImageView(artworkKey: artist.representativeArtworkKey, cornerRadius: 22)
                                                .frame(width: 44, height: 44)
                                            VStack(alignment: .leading) {
                                                Text(artist.name)
                                                    .font(.body.weight(.semibold))
                                                Text("\(artist.albumCount) albums • \(artist.trackCount) songs")
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        if (scope == .all || scope == .albums) && !matchingAlbums.isEmpty {
                            Section("Albums") {
                                ForEach(matchingAlbums.prefix(scope == .all ? 4 : 50)) { album in
                                    NavigationLink {
                                        AlbumDetailView(album: album, appState: appState)
                                    } label: {
                                        HStack(spacing: 12) {
                                            ArtworkImageView(artworkKey: album.artworkKey, cornerRadius: 8)
                                                .frame(width: 48, height: 48)
                                            VStack(alignment: .leading) {
                                                Text(album.title)
                                                    .font(.body.weight(.semibold))
                                                Text(album.albumArtist)
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        if (scope == .all || scope == .playlists) && !matchingPlaylists.isEmpty {
                            Section("Playlists") {
                                ForEach(matchingPlaylists) { pl in
                                    NavigationLink {
                                        PlaylistDetailView(playlistId: pl.id, appState: appState)
                                    } label: {
                                        HStack(spacing: 12) {
                                            PlaylistMosaicCoverView(artworkKeys: pl.artworkKeys, cornerRadius: 8)
                                                .frame(width: 46, height: 46)
                                            VStack(alignment: .leading) {
                                                Text(pl.playlist.name)
                                                    .font(.body.weight(.semibold))
                                                Text("\(pl.tracks.count) songs")
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                    }
                                }
                            }
                        }

                        if (scope == .all || scope == .songs) && !matchingTracks.isEmpty {
                            Section("Songs") {
                                ForEach(matchingTracks) { track in
                                    TrackRowView(track: track, appState: appState, queueContext: matchingTracks)
                                }
                            }
                        }

                        if matchingTracks.isEmpty && matchingAlbums.isEmpty && matchingArtists.isEmpty && matchingPlaylists.isEmpty {
                            ContentUnavailableView.search(text: trimmedQuery)
                        }
                    }
                }
                .listStyle(.plain)
            }
            .navigationTitle("Search")
            .searchable(text: $query, prompt: "Songs, Artists, Albums, Composers")
            .onSubmit(of: .search) {
                appState.recordRecentSearch(trimmedQuery)
            }
            .onChange(of: query) { _, newValue in
                matchingTracks = (try? AppDatabase.shared.searchTracksFTS(newValue)) ?? []
            }
        }
    }
}
