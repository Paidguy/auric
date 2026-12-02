import SwiftUI

enum SearchScopeFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case songs = "Songs"
    case albums = "Albums"
    case artists = "Artists"
    case playlists = "Playlists"

    var id: String { rawValue }
}

private enum SearchQuickFilter: String, CaseIterable, Identifiable {
    case lossless = "Lossless"
    case hiRes = "Hi-Res"
    case favorites = "Favorites"
    case recentlyAdded = "Recently Added"
    case mostPlayed = "Most Played"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .lossless: return "waveform"
        case .hiRes: return "sparkles"
        case .favorites: return "star.fill"
        case .recentlyAdded: return "clock.fill"
        case .mostPlayed: return "chart.bar.fill"
        }
    }

    var tint: Color {
        switch self {
        case .lossless: return AuricTheme.bitPerfectGreen
        case .hiRes: return AuricTheme.hiResGold
        case .favorites: return AuricTheme.appleMusicRed
        case .recentlyAdded: return .blue
        case .mostPlayed: return .purple
        }
    }
}

struct SearchView: View {
    @Bindable var appState: AppState
    @State private var query: String = ""
    @State private var scope: SearchScopeFilter = .all
    @State private var ftsMatchedTrackIds: Set<Int64> = []

    private let categoryColumns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    private let categoryPalettes: [[Color]] = [
        [Color(red: 0.92, green: 0.20, blue: 0.32), Color(red: 0.56, green: 0.06, blue: 0.20)],
        [Color(red: 0.22, green: 0.42, blue: 0.88), Color(red: 0.10, green: 0.18, blue: 0.52)],
        [Color(red: 0.88, green: 0.42, blue: 0.14), Color(red: 0.50, green: 0.18, blue: 0.06)],
        [Color(red: 0.48, green: 0.24, blue: 0.84), Color(red: 0.20, green: 0.10, blue: 0.46)],
        [Color(red: 0.12, green: 0.62, blue: 0.52), Color(red: 0.06, green: 0.30, blue: 0.28)],
        [Color(red: 0.76, green: 0.20, blue: 0.56), Color(red: 0.36, green: 0.08, blue: 0.30)]
    ]

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var matchingTracks: [EffectiveTrack] {
        let q = trimmedQuery
        guard !q.isEmpty else { return [] }
        let lower = q.lowercased()
        return appState.tracks.filter { track in
            if ftsMatchedTrackIds.contains(track.id) { return true }
            if track.title.localizedCaseInsensitiveContains(q) { return true }
            if track.artist.localizedCaseInsensitiveContains(q) { return true }
            if track.album.localizedCaseInsensitiveContains(q) { return true }
            if let genre = track.genre, genre.localizedCaseInsensitiveContains(q) { return true }
            if track.codec.localizedCaseInsensitiveContains(q) { return true }
            if track.qualityBadge.localizedCaseInsensitiveContains(q) { return true }
            if (lower == "lossless" && track.isLossless) || ((lower == "hi-res" || lower == "hires") && track.isHiRes) {
                return true
            }
            return false
        }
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

    private func tracks(for filter: SearchQuickFilter) -> [EffectiveTrack] {
        switch filter {
        case .lossless:
            return appState.tracks.filter(\.isLossless)
        case .hiRes:
            return appState.tracks.filter(\.isHiRes)
        case .favorites:
            return appState.favoriteTracks
        case .recentlyAdded:
            return Array(appState.recentlyAddedTracks.prefix(50))
        case .mostPlayed:
            return Array(
                appState.tracks
                    .filter { $0.raw.playCount > 0 }
                    .sorted { $0.raw.playCount > $1.raw.playCount }
                    .prefix(50)
            )
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if trimmedQuery.isEmpty {
                    browseView
                } else {
                    resultsView
                }
            }
            .navigationTitle("Search")
            .searchable(text: $query, prompt: "Songs, Artists, Albums, Formats")
            .onSubmit(of: .search) {
                appState.recordRecentSearch(trimmedQuery)
            }
            .onChange(of: query) { _, newValue in
                let ftsResults = (try? AppDatabase.shared.searchTracksFTS(newValue)) ?? []
                ftsMatchedTrackIds = Set(ftsResults.map(\.id))
            }
            .onAppear {
                if let pendingQuery = appState.siriRequestedSearchQuery, !pendingQuery.isEmpty {
                    query = pendingQuery
                    appState.siriRequestedSearchQuery = nil
                }
            }
            .onChange(of: appState.siriRequestedSearchQuery) { _, pendingQuery in
                guard let pendingQuery, !pendingQuery.isEmpty else { return }
                query = pendingQuery
                appState.siriRequestedSearchQuery = nil
            }
        }
    }

    private var browseView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 26) {
                // Quick Library Filters Strip
                if !appState.tracks.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(SearchQuickFilter.allCases) { filter in
                                let filteredTracks = tracks(for: filter)
                                if !filteredTracks.isEmpty {
                                    NavigationLink {
                                        List {
                                            Section {
                                                AuricPlayShuffleBar(
                                                    onPlay: {
                                                        if let first = filteredTracks.first {
                                                            appState.audioEngine.play(track: first, inQueue: filteredTracks)
                                                        }
                                                    },
                                                    onShuffle: {
                                                        appState.audioEngine.playShuffled(tracks: filteredTracks)
                                                    }
                                                )
                                                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                                                .listRowSeparator(.hidden)
                                            }

                                            Section {
                                                ForEach(filteredTracks) { track in
                                                    TrackRowView(track: track, appState: appState, queueContext: filteredTracks)
                                                }
                                            }
                                        }
                                        .listStyle(.plain)
                                        .navigationTitle(filter.rawValue)
                                    } label: {
                                        HStack(spacing: 7) {
                                            Image(systemName: filter.systemImage)
                                                .font(.system(size: 13, weight: .semibold))
                                                .foregroundStyle(filter.tint)
                                            Text(filter.rawValue)
                                                .font(.subheadline.weight(.semibold))
                                                .foregroundStyle(.primary)
                                            Text("\(filteredTracks.count)")
                                                .font(.caption.weight(.semibold).monospacedDigit())
                                                .foregroundStyle(.secondary)
                                        }
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 9)
                                        .background(
                                            Capsule()
                                                .fill(Color(uiColor: .secondarySystemFill))
                                        )
                                    }
                                    .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.95))
                                }
                            }
                        }
                    }
                }

                if !appState.recentSearches.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Recent Searches")
                                .font(.title3.bold())
                            Spacer()
                            Button("Clear") {
                                Haptics.selection()
                                appState.clearRecentSearches()
                            }
                            .font(.subheadline)
                            .foregroundStyle(AuricTheme.appleMusicRed)
                        }

                        VStack(spacing: 0) {
                            ForEach(Array(appState.recentSearches.enumerated()), id: \.element) { idx, recent in
                                Button {
                                    Haptics.selection()
                                    query = recent
                                } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: "magnifyingglass")
                                            .font(.subheadline)
                                            .foregroundStyle(.secondary)
                                        Text(recent)
                                            .font(.body)
                                            .foregroundStyle(.primary)
                                        Spacer()
                                        Image(systemName: "arrow.up.left")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(.tertiary)
                                    }
                                    .padding(.vertical, 11)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)

                                if idx + 1 < appState.recentSearches.count {
                                    Divider()
                                }
                            }
                        }
                    }
                }

                if !appState.genres.isEmpty {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Browse Categories")
                            .font(.title3.bold())

                        LazyVGrid(columns: categoryColumns, spacing: 14) {
                            ForEach(Array(appState.genres.prefix(12).enumerated()), id: \.element.id) { index, genre in
                                let colors = categoryPalettes[index % categoryPalettes.count]
                                NavigationLink {
                                    let genreTracks = appState.tracks.filter {
                                        let g = ($0.genre ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                                        return (g.isEmpty ? "Other" : g) == genre.name
                                    }
                                    List {
                                        if !genreTracks.isEmpty {
                                            Section {
                                                AuricPlayShuffleBar(
                                                    onPlay: {
                                                        if let first = genreTracks.first {
                                                            appState.audioEngine.play(track: first, inQueue: genreTracks)
                                                        }
                                                    },
                                                    onShuffle: {
                                                        appState.audioEngine.playShuffled(tracks: genreTracks)
                                                    }
                                                )
                                                .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                                                .listRowSeparator(.hidden)
                                            }
                                        }

                                        Section {
                                            ForEach(genreTracks) { track in
                                                TrackRowView(track: track, appState: appState, queueContext: genreTracks)
                                            }
                                        }
                                    }
                                    .listStyle(.plain)
                                    .navigationTitle(genre.name)
                                } label: {
                                    ZStack(alignment: .bottomLeading) {
                                        LinearGradient(
                                            colors: colors,
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )

                                        GeometryReader { geo in
                                            RoundedRectangle(cornerRadius: 20, style: .continuous)
                                                .fill(
                                                    LinearGradient(
                                                        colors: [Color.white.opacity(0.24), Color.clear],
                                                        startPoint: .topLeading,
                                                        endPoint: .bottomTrailing
                                                    )
                                                )
                                                .frame(width: geo.size.width * 0.78, height: geo.size.height * 1.1)
                                                .rotationEffect(.degrees(28))
                                                .offset(x: geo.size.width * 0.36, y: -12)
                                        }

                                        if let key = genre.representativeArtworkKey, !key.isEmpty {
                                            ArtworkImageView(
                                                artworkKey: key,
                                                cornerRadius: 0,
                                                showPlaceholderIcon: false,
                                                showBorder: false
                                            )
                                            .opacity(0.28)
                                            .blendMode(.overlay)
                                        }

                                        LinearGradient(
                                            colors: [Color.clear, Color.black.opacity(0.46)],
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )

                                        VStack(alignment: .leading, spacing: 2) {
                                            Spacer()
                                            Text(genre.name)
                                                .font(.headline.bold())
                                                .foregroundStyle(.white)
                                                .lineLimit(2)
                                            Text("\(genre.trackCount) \(genre.trackCount == 1 ? "song" : "songs")")
                                                .font(.caption2.weight(.medium))
                                                .foregroundStyle(.white.opacity(0.76))
                                        }
                                        .padding(14)
                                    }
                                    .frame(height: 116)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                                            .strokeBorder(
                                                LinearGradient(
                                                    colors: [Color.white.opacity(0.32), Color.white.opacity(0.06)],
                                                    startPoint: .topLeading,
                                                    endPoint: .bottomTrailing
                                                ),
                                                lineWidth: 0.6
                                            )
                                    )
                                    .shadow(color: colors[0].opacity(0.22), radius: 10, x: 0, y: 5)
                                }
                                .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.96))
                            }
                        }
                    }
                } else {
                    ContentUnavailableView(
                        "Search Your Library",
                        systemImage: "magnifyingglass",
                        description: Text("Find songs, albums, artists, formats, and playlists in your library.")
                    )
                    .padding(.top, 40)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .auricTabBottomClearance()
        }
    }

    private var resultsView: some View {
        VStack(spacing: 0) {
            Picker("Scope", selection: $scope) {
                ForEach(SearchScopeFilter.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 20)
            .padding(.vertical, 8)

            List {
                if (scope == .all || scope == .artists) && !matchingArtists.isEmpty {
                    Section("Artists") {
                        ForEach(matchingArtists.prefix(scope == .all ? 4 : 50)) { artist in
                            NavigationLink {
                                ArtistDetailView(artist: artist, appState: appState)
                            } label: {
                                HStack(spacing: 12) {
                                    let artistArtKey = appState.artistProfile(for: artist.name)?.portraitArtworkKey ?? artist.representativeArtworkKey
                                    ArtworkImageView(artworkKey: artistArtKey, cornerRadius: 22)
                                        .frame(width: 44, height: 44)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(artist.name)
                                            .font(.body.weight(.medium))
                                        Text("\(artist.albumCount) albums · \(artist.trackCount) songs")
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
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(album.title)
                                            .font(.body.weight(.medium))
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
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(pl.playlist.name)
                                            .font(.body.weight(.medium))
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
                    Section("Songs (\(matchingTracks.count))") {
                        ForEach(matchingTracks) { track in
                            TrackRowView(track: track, appState: appState, queueContext: matchingTracks)
                        }
                    }
                }

                if matchingTracks.isEmpty && matchingAlbums.isEmpty && matchingArtists.isEmpty && matchingPlaylists.isEmpty {
                    ContentUnavailableView.search(text: trimmedQuery)
                }
            }
            .listStyle(.plain)
        }
    }
}

