import SwiftUI

enum TrackSortOrder: String, CaseIterable, Identifiable {
    case title = "Title"
    case artist = "Artist"
    case dateAdded = "Recently Added"
    case recentlyPlayed = "Recently Played"
    case playCount = "Most Played"
    case year = "Year"
    case sampleRate = "Sample Rate"

    var id: String { rawValue }
}

enum AlbumSortOrder: String, CaseIterable, Identifiable {
    case title = "Title"
    case artist = "Artist"
    case dateAdded = "Recently Added"
    case year = "Release Year"

    var id: String { rawValue }
}

enum QualityFilterMode: String, CaseIterable, Identifiable {
    case all = "All Tracks"
    case losslessOnly = "Lossless Only"
    case hiResOnly = "Hi-Res Only"

    var id: String { rawValue }
}

struct LibraryView: View {
    @Bindable var appState: AppState

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        PlaylistsListView(appState: appState)
                    } label: {
                        categoryRow(title: "Playlists", icon: "music.note.list", count: appState.playlists.count)
                    }

                    NavigationLink {
                        ArtistsBrowserView(appState: appState)
                    } label: {
                        categoryRow(title: "Artists", icon: "music.mic", count: appState.artists.count)
                    }

                    NavigationLink {
                        AlbumsBrowserView(appState: appState)
                    } label: {
                        categoryRow(title: "Albums", icon: "square.stack", count: appState.albums.count)
                    }

                    NavigationLink {
                        SongsAZBrowserView(appState: appState)
                    } label: {
                        categoryRow(title: "Songs", icon: "music.note", count: appState.tracks.count)
                    }

                    NavigationLink {
                        FavoritesBrowserView(appState: appState)
                    } label: {
                        categoryRow(title: "Favorites", icon: "star.fill", count: appState.favoriteTracks.count)
                    }

                    NavigationLink {
                        RecentlyAddedBrowserView(appState: appState)
                    } label: {
                        categoryRow(title: "Recently Added", icon: "clock.badge.plus", count: appState.recentlyAddedTracks.count)
                    }

                    NavigationLink {
                        RecentlyPlayedBrowserView(appState: appState)
                    } label: {
                        categoryRow(title: "Recently Played", icon: "clock.arrow.circlepath", count: appState.recentlyPlayedTracks.count)
                    }

                    NavigationLink {
                        GenresBrowserView(appState: appState)
                    } label: {
                        categoryRow(title: "Genres", icon: "guitars", count: appState.genres.count)
                    }

                    NavigationLink {
                        FoldersBrowserView(appState: appState)
                    } label: {
                        categoryRow(title: "Folders", icon: "folder", count: appState.folders.count)
                    }

                    if !appState.duplicateTrackGroups.isEmpty {
                        NavigationLink {
                            DuplicateTracksBrowserView(appState: appState)
                        } label: {
                            categoryRow(title: "Duplicate Reviewer", icon: "doc.on.doc.fill", count: appState.duplicateTrackGroups.count)
                        }
                    }
                }

                if !appState.recentlyAddedAlbums.isEmpty {
                    Section("Recently Added Albums") {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 16)], spacing: 20) {
                            ForEach(appState.recentlyAddedAlbums.prefix(10)) { album in
                                NavigationLink {
                                    AlbumDetailView(album: album, appState: appState)
                                } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        ArtworkImageView(artworkKey: album.artworkKey, cornerRadius: 12)
                                            .aspectRatio(1, contentMode: .fit)

                                        Text(album.title)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)

                                        Text(album.albumArtist)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 8)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 84, trailing: 16))
                        .listRowSeparator(.hidden)
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle("Library")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        appState.rescanAllFolders()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(appState.scanProgress.isScanning)
                    .accessibilityLabel("Rescan Library")
                }
            }
        }
    }

    private func categoryRow(title: String, icon: String, count: Int) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(appState.accentColor.color)
                .frame(width: 28)

            Text(title)
                .font(.body.weight(.medium))

            Spacer()

            if count > 0 {
                Text("\(count)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 3)
    }
}

// MARK: - Recently Added Browser View (Albums & Tracks Strictly Ordered by dateAdded)

struct RecentlyAddedBrowserView: View {
    @Bindable var appState: AppState
    @State private var selectedSegment: Int = 0
    @State private var qualityFilter: QualityFilterMode = .all

    private var filteredRecentTracks: [EffectiveTrack] {
        appState.recentlyAddedTracks.filter { track in
            switch qualityFilter {
            case .all: return true
            case .losslessOnly: return track.isLossless
            case .hiResOnly: return track.isHiRes
            }
        }
    }

    var body: some View {
        List {
            Section {
                Picker("View", selection: $selectedSegment) {
                    Text("Songs (\(filteredRecentTracks.count))").tag(0)
                    Text("Albums (\(appState.recentlyAddedAlbums.count))").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.vertical, 4)
                .listRowSeparator(.hidden)
            }

            if selectedSegment == 0 {
                if filteredRecentTracks.isEmpty {
                    ContentUnavailableView(
                        "No Recently Added Songs",
                        systemImage: "clock.badge.plus",
                        description: Text("Add audio files to On My iPhone › Auric or link a folder from Files.")
                    )
                } else {
                    Section {
                        HStack(spacing: 12) {
                            Button {
                                if let first = filteredRecentTracks.first(where: { $0.isSupported }) {
                                    appState.audioEngine.play(track: first, inQueue: filteredRecentTracks)
                                }
                            } label: {
                                Label("Play All", systemImage: "play.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(Capsule().fill(appState.accentColor.color))
                            }
                            .buttonStyle(.plain)

                            Button {
                                appState.audioEngine.playShuffled(tracks: filteredRecentTracks)
                            } label: {
                                Label("Shuffle", systemImage: "shuffle")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(appState.accentColor.color)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(Capsule().fill(appState.accentColor.color.opacity(0.15)))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 4)
                    }

                    ForEach(filteredRecentTracks) { track in
                        TrackRowView(track: track, appState: appState, queueContext: filteredRecentTracks)
                    }
                }
            } else {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 16)], spacing: 20) {
                    ForEach(appState.recentlyAddedAlbums) { album in
                        NavigationLink {
                            AlbumDetailView(album: album, appState: appState)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                ArtworkImageView(artworkKey: album.artworkKey, cornerRadius: 12)
                                    .aspectRatio(1, contentMode: .fit)
                                Text(album.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text(album.albumArtist)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 8)
                .listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain)
        .navigationTitle("Recently Added")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Filter Quality", selection: $qualityFilter) {
                        ForEach(QualityFilterMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                } label: {
                    Label("Filter", systemImage: "line.3.horizontal.decrease.circle")
                }
            }
        }
    }
}

// MARK: - Recently Played Browser View (Tracks Strictly Ordered by lastPlayedAt)

struct RecentlyPlayedBrowserView: View {
    @Bindable var appState: AppState

    var body: some View {
        List {
            if appState.recentlyPlayedTracks.isEmpty {
                ContentUnavailableView(
                    "No Playback History Yet",
                    systemImage: "clock.arrow.circlepath",
                    description: Text("Songs you listen to will automatically appear here in chronological order.")
                )
            } else {
                Section {
                    HStack(spacing: 12) {
                        Button {
                            if let first = appState.recentlyPlayedTracks.first(where: { $0.isSupported }) {
                                appState.audioEngine.play(track: first, inQueue: appState.recentlyPlayedTracks)
                            }
                        } label: {
                            Label("Play Recent", systemImage: "play.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(Capsule().fill(appState.accentColor.color))
                        }
                        .buttonStyle(.plain)

                        Button {
                            appState.audioEngine.playShuffled(tracks: appState.recentlyPlayedTracks)
                        } label: {
                            Label("Shuffle", systemImage: "shuffle")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(appState.accentColor.color)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(Capsule().fill(appState.accentColor.color.opacity(0.15)))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 4)
                }

                ForEach(appState.recentlyPlayedTracks) { track in
                    TrackRowView(track: track, appState: appState, queueContext: appState.recentlyPlayedTracks)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Recently Played")
    }
}

// MARK: - Songs Browser with A-Z Index Scrubber, Sort & Filter

struct SongsAZBrowserView: View {
    @Bindable var appState: AppState
    @State private var sortOrder: TrackSortOrder = .title
    @State private var qualityFilter: QualityFilterMode = .all
    @State private var filterText: String = ""

    private let alphabet = ["A","B","C","D","E","F","G","H","I","J","K","L","M","N","O","P","Q","R","S","T","U","V","W","X","Y","Z","#"]

    private var filteredTracks: [EffectiveTrack] {
        let trimmed = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = appState.tracks.filter { track in
            let matchesQuality: Bool
            switch qualityFilter {
            case .all: matchesQuality = true
            case .losslessOnly: matchesQuality = track.isLossless
            case .hiResOnly: matchesQuality = track.isHiRes
            }
            guard matchesQuality else { return false }
            guard !trimmed.isEmpty else { return true }
            return track.title.localizedCaseInsensitiveContains(trimmed) ||
                track.artist.localizedCaseInsensitiveContains(trimmed) ||
                track.album.localizedCaseInsensitiveContains(trimmed)
        }
        switch sortOrder {
        case .title:
            return base.sorted {
                Formatters.canonicalSortName($0.title).localizedCaseInsensitiveCompare(Formatters.canonicalSortName($1.title)) == .orderedAscending
            }
        case .artist:
            return base.sorted {
                Formatters.canonicalSortName($0.artist).localizedCaseInsensitiveCompare(Formatters.canonicalSortName($1.artist)) == .orderedAscending
            }
        case .dateAdded:
            return base.sorted { $0.raw.dateAdded > $1.raw.dateAdded }
        case .recentlyPlayed:
            return base.sorted { ($0.raw.lastPlayedAt ?? .distantPast) > ($1.raw.lastPlayedAt ?? .distantPast) }
        case .playCount:
            return base.sorted { $0.raw.playCount > $1.raw.playCount }
        case .year:
            return base.sorted { ($0.year ?? 0) > ($1.year ?? 0) }
        case .sampleRate:
            return base.sorted { $0.sampleRate > $1.sampleRate }
        }
    }

    private var groupedByLetter: [(letter: String, tracks: [EffectiveTrack])] {
        var map: [String: [EffectiveTrack]] = [:]
        for track in filteredTracks {
            let keySource = sortOrder == .artist
                ? Formatters.canonicalSortName(track.artist)
                : Formatters.canonicalSortName(track.title)
            let letter = Formatters.indexLetter(for: keySource)
            map[letter, default: []].append(track)
        }
        return alphabet.compactMap { letter in
            guard let items = map[letter], !items.isEmpty else { return nil }
            return (letter: letter, tracks: items)
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .trailing) {
                List {
                    Section {
                        HStack(spacing: 12) {
                            Button {
                                if let first = filteredTracks.first(where: { $0.isSupported }) {
                                    appState.audioEngine.play(track: first, inQueue: filteredTracks)
                                }
                            } label: {
                                Label("Play", systemImage: "play.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(Capsule().fill(appState.accentColor.color))
                            }
                            .buttonStyle(.plain)

                            Button {
                                appState.audioEngine.playShuffled(tracks: filteredTracks)
                            } label: {
                                Label("Shuffle", systemImage: "shuffle")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(appState.accentColor.color)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 10)
                                    .background(Capsule().fill(appState.accentColor.color.opacity(0.15)))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.vertical, 4)
                    }

                    if sortOrder == .title || sortOrder == .artist {
                        ForEach(groupedByLetter, id: \.letter) { group in
                            Section(group.letter) {
                                ForEach(group.tracks) { track in
                                    TrackRowView(track: track, appState: appState, queueContext: filteredTracks)
                                        .padding(.trailing, 16)
                                }
                            }
                            .id(group.letter)
                        }
                    } else {
                        ForEach(filteredTracks) { track in
                            TrackRowView(track: track, appState: appState, queueContext: filteredTracks)
                        }
                    }
                }
                .listStyle(.plain)

                if (sortOrder == .title || sortOrder == .artist) && groupedByLetter.count > 2 {
                    VStack(spacing: 2) {
                        ForEach(alphabet, id: \.self) { letter in
                            Button {
                                withAnimation(.snappy(duration: 0.2)) {
                                    proxy.scrollTo(letter, anchor: .top)
                                }
                            } label: {
                                Text(letter)
                                    .font(.system(size: 10, weight: .bold, design: .rounded))
                                    .foregroundStyle(appState.accentColor.color)
                                    .frame(width: 18, height: 13)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill(.ultraThinMaterial)
                    )
                    .padding(.trailing, 4)
                }
            }
        }
        .navigationTitle("Songs")
        .searchable(text: $filterText, prompt: "Filter songs, artists, albums")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Sort By", selection: $sortOrder) {
                        ForEach(TrackSortOrder.allCases) { order in
                            Text(order.rawValue).tag(order)
                        }
                    }
                    Divider()
                    Picker("Filter Quality", selection: $qualityFilter) {
                        ForEach(QualityFilterMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                } label: {
                    Label("Sort & Filter", systemImage: "line.3.horizontal.decrease.circle")
                }
            }
        }
    }
}

// MARK: - Albums, Artists, Genres, Folders, Favorites Browsers

struct AlbumsBrowserView: View {
    @Bindable var appState: AppState
    @State private var hiResOnly = false
    @State private var sortOrder: AlbumSortOrder = .title
    @State private var filterText: String = ""

    private var displayedAlbums: [AlbumRecord] {
        let trimmed = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = appState.albums.filter { album in
            if hiResOnly && !album.isHiRes { return false }
            guard !trimmed.isEmpty else { return true }
            return album.title.localizedCaseInsensitiveContains(trimmed) ||
                album.albumArtist.localizedCaseInsensitiveContains(trimmed)
        }
        switch sortOrder {
        case .title:
            return base.sorted { $0.sortTitle.localizedCaseInsensitiveCompare($1.sortTitle) == .orderedAscending }
        case .artist:
            return base.sorted { $0.sortAlbumArtist.localizedCaseInsensitiveCompare($1.sortAlbumArtist) == .orderedAscending }
        case .dateAdded:
            return base.sorted { $0.dateAdded > $1.dateAdded }
        case .year:
            return base.sorted { ($0.year ?? 0) > ($1.year ?? 0) }
        }
    }

    private var gridColumns: [GridItem] {
        let count = appState.albumGridColumns.rawValue
        return Array(repeating: GridItem(.flexible(), spacing: count == 3 ? 12 : 18), count: count)
    }

    var body: some View {
        ScrollView {
            LazyVGrid(columns: gridColumns, spacing: appState.albumGridColumns == .three ? 16 : 22) {
                ForEach(displayedAlbums) { album in
                    NavigationLink {
                        AlbumDetailView(album: album, appState: appState)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            ArtworkImageView(artworkKey: album.artworkKey, cornerRadius: 12)
                                .aspectRatio(1, contentMode: .fit)

                            HStack(spacing: 4) {
                                Text(album.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                if album.isHiRes {
                                    Image(systemName: "waveform")
                                        .font(.caption2)
                                        .foregroundStyle(AuricTheme.hiResGold)
                                }
                            }

                            Text(album.albumArtist)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(20)
            .padding(.bottom, 84)
        }
        .navigationTitle("Albums")
        .searchable(text: $filterText, prompt: "Filter albums or artists")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Sort Albums", selection: $sortOrder) {
                        ForEach(AlbumSortOrder.allCases) { order in
                            Text(order.rawValue).tag(order)
                        }
                    }
                    Divider()
                    Toggle("Hi-Res Lossless Only", isOn: $hiResOnly)
                } label: {
                    Label("Sort & Filter", systemImage: "line.3.horizontal.decrease.circle")
                }
            }
        }
    }
}

struct ArtistsBrowserView: View {
    @Bindable var appState: AppState
    @State private var filterText: String = ""

    private var displayedArtists: [ArtistRecord] {
        let trimmed = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return appState.artists }
        return appState.artists.filter { $0.name.localizedCaseInsensitiveContains(trimmed) }
    }

    var body: some View {
        List(displayedArtists) { artist in
            NavigationLink {
                ArtistDetailView(artist: artist, appState: appState)
            } label: {
                HStack(spacing: 14) {
                    ArtworkImageView(artworkKey: artist.representativeArtworkKey, cornerRadius: 24)
                        .frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(artist.name)
                            .font(.body.weight(.semibold))
                        Text("\(artist.albumCount) albums • \(artist.trackCount) songs")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Artists")
        .searchable(text: $filterText, prompt: "Filter artists")
    }
}

struct GenresBrowserView: View {
    @Bindable var appState: AppState

    var body: some View {
        List(appState.genres) { genre in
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
                HStack(spacing: 14) {
                    ArtworkImageView(artworkKey: genre.representativeArtworkKey, cornerRadius: 10)
                        .frame(width: 48, height: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(genre.name)
                            .font(.headline)
                        Text("\(genre.albumCount) albums • \(genre.trackCount) songs")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Genres")
    }
}

struct FoldersBrowserView: View {
    @Bindable var appState: AppState
    @State private var showPicker = false

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Image(systemName: "folder.badge.gearshape")
                            .font(.headline)
                            .foregroundStyle(appState.accentColor.color)
                        Text("Apple Files App Folder")
                            .font(.headline)
                    }
                    Text("Access on this iPhone: Files app → On My iPhone → Auric.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("Ready subfolders: Music, Hi-Res, Albums, Playlists, Lyrics.")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
            }

            Section("Monitored Folders") {
                ForEach(appState.folders) { folder in
                    NavigationLink {
                        let folderTracks = appState.tracks.filter { $0.raw.folderId == folder.id }
                        List(folderTracks) { track in
                            TrackRowView(track: track, appState: appState, queueContext: folderTracks)
                        }
                        .listStyle(.plain)
                        .navigationTitle(folder.displayName)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: folder.isBuiltInDocuments ? "iphone" : (folder.isAvailable ? "folder.fill" : "externaldrive.badge.exclamationmark"))
                                .font(.title3)
                                .foregroundStyle(folder.isAvailable ? appState.accentColor.color : .orange)
                                .frame(width: 30)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(folder.displayName)
                                    .font(.headline)
                                Text(folder.isBuiltInDocuments ? "Files app → On My iPhone → Auric" : (folder.isAvailable ? folder.relativePathHint : "Disconnected external drive"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Folders")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showPicker = true
                } label: {
                    Label("Add Folder", systemImage: "folder.badge.plus")
                }
            }
        }
        .sheet(isPresented: $showPicker) {
            FolderDocumentPicker { url in
                appState.addExternalFolderAndScan(url: url)
            }
        }
    }
}

struct FavoritesBrowserView: View {
    @Bindable var appState: AppState
    @State private var sortOrder: TrackSortOrder = .title

    private var sortedFavorites: [EffectiveTrack] {
        let base = appState.favoriteTracks
        switch sortOrder {
        case .title:
            return base.sorted {
                Formatters.canonicalSortName($0.title).localizedCaseInsensitiveCompare(Formatters.canonicalSortName($1.title)) == .orderedAscending
            }
        case .artist:
            return base.sorted {
                Formatters.canonicalSortName($0.artist).localizedCaseInsensitiveCompare(Formatters.canonicalSortName($1.artist)) == .orderedAscending
            }
        case .dateAdded:
            return base.sorted { $0.raw.dateAdded > $1.raw.dateAdded }
        case .recentlyPlayed:
            return base.sorted { ($0.raw.lastPlayedAt ?? .distantPast) > ($1.raw.lastPlayedAt ?? .distantPast) }
        case .playCount:
            return base.sorted { $0.raw.playCount > $1.raw.playCount }
        case .year:
            return base.sorted { ($0.year ?? 0) > ($1.year ?? 0) }
        case .sampleRate:
            return base.sorted { $0.sampleRate > $1.sampleRate }
        }
    }

    var body: some View {
        List {
            if sortedFavorites.isEmpty {
                ContentUnavailableView(
                    "No Favorites Yet",
                    systemImage: "star",
                    description: Text("Tap the star on Now Playing or long-press any song to favorite it.")
                )
            } else {
                Section {
                    HStack(spacing: 12) {
                        Button {
                            if let first = sortedFavorites.first(where: { $0.isSupported }) {
                                appState.audioEngine.play(track: first, inQueue: sortedFavorites)
                            }
                        } label: {
                            Label("Play", systemImage: "play.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(Capsule().fill(appState.accentColor.color))
                        }
                        .buttonStyle(.plain)

                        Button {
                            appState.audioEngine.playShuffled(tracks: sortedFavorites)
                        } label: {
                            Label("Shuffle", systemImage: "shuffle")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(appState.accentColor.color)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 10)
                                .background(Capsule().fill(appState.accentColor.color.opacity(0.15)))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.vertical, 4)
                }

                ForEach(sortedFavorites) { track in
                    TrackRowView(track: track, appState: appState, queueContext: sortedFavorites)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Favorites")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Sort By", selection: $sortOrder) {
                        ForEach(TrackSortOrder.allCases) { order in
                            Text(order.rawValue).tag(order)
                        }
                    }
                } label: {
                    Label("Sort", systemImage: "arrow.up.arrow.down.circle")
                }
            }
        }
    }
}

// MARK: - Album Detail View

struct AlbumDetailView: View {
    let album: AlbumRecord
    @Bindable var appState: AppState
    @State private var albumTracks: [EffectiveTrack] = []

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                MotionArtworkView(
                    artworkKey: album.artworkKey,
                    audioFileURL: albumTracks.first.flatMap { appState.bookmarkManager.resolveTrackURL(for: $0.raw) },
                    albumTitle: album.title,
                    albumFolderPath: album.folderPath,
                    cornerRadius: 16,
                    showShadow: true,
                    allowAnimation: appState.animatedArtworkEnabled
                )
                .frame(width: 240, height: 240)
                .padding(.top, 12)

                VStack(spacing: 4) {
                    Text(album.title)
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)

                    if let matchedArtist = appState.artists.first(where: { $0.name == album.albumArtist }) {
                        NavigationLink {
                            ArtistDetailView(artist: matchedArtist, appState: appState)
                        } label: {
                            Text(album.albumArtist)
                                .font(.headline)
                                .foregroundStyle(appState.accentColor.color)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text(album.albumArtist)
                            .font(.headline)
                            .foregroundStyle(appState.accentColor.color)
                    }

                    HStack(spacing: 6) {
                        if let year = album.year {
                            Text(String(year))
                        }
                        if let genre = album.genre {
                            Text("• \(genre)")
                        }
                        if album.isHiRes {
                            Text("• Hi-Res Lossless")
                                .foregroundStyle(AuricTheme.hiResGold)
                        } else if album.isLossless {
                            Text("• Lossless")
                        }
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                }

                HStack(spacing: 14) {
                    Button {
                        if let first = albumTracks.first(where: { $0.isSupported }) {
                            appState.audioEngine.play(track: first, inQueue: albumTracks)
                        }
                    } label: {
                        Label("Play", systemImage: "play.fill")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: 160)
                            .padding(.vertical, 12)
                            .background(Capsule().fill(appState.accentColor.color))
                    }
                    .buttonStyle(.plain)

                    Button {
                        appState.audioEngine.playShuffled(tracks: albumTracks)
                    } label: {
                        Label("Shuffle", systemImage: "shuffle")
                            .font(.headline)
                            .foregroundStyle(appState.accentColor.color)
                            .frame(maxWidth: 160)
                            .padding(.vertical, 12)
                            .background(Capsule().fill(appState.accentColor.color.opacity(0.15)))
                    }
                    .buttonStyle(.plain)
                }

                Divider()
                    .padding(.horizontal, 20)

                VStack(spacing: 4) {
                    ForEach(albumTracks) { track in
                        TrackRowView(track: track, appState: appState, queueContext: albumTracks)
                            .padding(.horizontal, 20)
                    }
                }

                Text("\(albumTracks.count) songs, \(Formatters.formatDuration(album.totalDuration))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 100)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .task {
            if let albumId = album.id {
                albumTracks = (try? AppDatabase.shared.fetchTracks(forAlbumId: albumId)) ?? []
            }
        }
    }
}

// MARK: - Track Row View with Context Menu, Add to Playlist & Track Info Sheet

struct TrackRowView: View {
    let track: EffectiveTrack
    @Bindable var appState: AppState
    let queueContext: [EffectiveTrack]

    @State private var showInfoSheet = false
    @State private var showAddToPlaylistSheet = false
    @State private var navigateToAlbum: AlbumRecord?
    @State private var navigateToArtist: ArtistRecord?

    var body: some View {
        Button {
            appState.audioEngine.play(track: track, inQueue: queueContext)
        } label: {
            HStack(spacing: 12) {
                if appState.showTrackNumbersInLists, let tNum = track.trackNumber {
                    Text(String(format: "%02d", tNum))
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, alignment: .trailing)
                }

                ArtworkImageView(artworkKey: track.artworkKey, cornerRadius: 8)
                    .frame(width: appState.libraryDensity.artworkSize, height: appState.libraryDensity.artworkSize)
                    .opacity(track.isSupported ? 1.0 : 0.45)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 5) {
                        Text(track.title)
                            .font(.body.weight(.medium))
                            .foregroundStyle(
                                appState.audioEngine.currentTrack?.id == track.id
                                    ? appState.accentColor.color
                                    : (track.isSupported ? .primary : .secondary)
                            )
                            .lineLimit(1)

                        if track.isFavorite {
                            Image(systemName: "star.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(appState.accentColor.color)
                        }
                    }

                    Text("\(track.artist) · \(track.album)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    if appState.showQualityBadgesInLists {
                        Text(track.qualityBadge)
                            .font(.system(size: 10, weight: .semibold, design: .rounded))
                            .foregroundStyle(track.isSupported ? (track.isHiRes ? AuricTheme.hiResGold : .secondary) : .red)
                    }
                }

                Spacer()

                if track.isSupported {
                    Text(Formatters.formatDuration(track.duration))
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, appState.libraryDensity.rowVerticalPadding)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!track.isSupported)
        .contextMenu {
            if track.isSupported {
                Button {
                    appState.audioEngine.playNext(track)
                } label: {
                    Label("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward")
                }

                Button {
                    appState.audioEngine.addToQueue(track)
                } label: {
                    Label("Add to Queue", systemImage: "text.badge.plus")
                }

                Button {
                    showAddToPlaylistSheet = true
                } label: {
                    Label("Add to Playlist...", systemImage: "music.note.list")
                }

                Button {
                    appState.toggleFavorite(for: track)
                } label: {
                    Label(
                        track.isFavorite ? "Remove from Favorites" : "Favorite",
                        systemImage: track.isFavorite ? "star.slash" : "star"
                    )
                }

                Divider()
            }

            if let matchedAlbum = appState.albums.first(where: { $0.id == track.raw.albumId || $0.title == track.album }) {
                Button {
                    navigateToAlbum = matchedAlbum
                } label: {
                    Label("Go to Album", systemImage: "square.stack")
                }
            }

            if let matchedArtist = appState.artists.first(where: { $0.name == track.artist || $0.id == track.raw.artistId }) {
                Button {
                    navigateToArtist = matchedArtist
                } label: {
                    Label("Go to Artist", systemImage: "music.mic")
                }
            }

            Button {
                showInfoSheet = true
            } label: {
                Label("Track Info & Edit Tags", systemImage: "info.circle")
            }

            if let fileURL = appState.bookmarkManager.resolveTrackURL(for: track.raw) {
                ShareLink(item: fileURL) {
                    Label("Share Audio File", systemImage: "square.and.arrow.up")
                }
            }
        }
        .sheet(isPresented: $showInfoSheet) {
            TrackInfoSheetView(track: track, appState: appState)
        }
        .sheet(isPresented: $showAddToPlaylistSheet) {
            AddToPlaylistSheetView(track: track, appState: appState)
        }
        .navigationDestination(item: $navigateToAlbum) { album in
            AlbumDetailView(album: album, appState: appState)
        }
        .navigationDestination(item: $navigateToArtist) { artist in
            ArtistDetailView(artist: artist, appState: appState)
        }
    }
}

// MARK: - Mornye-Style Duplicate Track Reviewer

struct DuplicateTracksBrowserView: View {
    @Bindable var appState: AppState

    var body: some View {
        List {
            if appState.duplicateTrackGroups.isEmpty {
                ContentUnavailableView(
                    "No Duplicate Tracks Found",
                    systemImage: "checkmark.seal",
                    description: Text("Your library has no duplicate recordings sharing the same normalized title and artist.")
                )
            } else {
                ForEach(appState.duplicateTrackGroups) { group in
                    Section("\(group.title) — \(group.artist)") {
                        ForEach(Array(group.tracks.enumerated()), id: \.element.id) { index, track in
                            HStack(spacing: 12) {
                                ArtworkImageView(artworkKey: track.artworkKey, cornerRadius: 8)
                                    .frame(width: 44, height: 44)

                                VStack(alignment: .leading, spacing: 3) {
                                    HStack(spacing: 6) {
                                        Text(track.raw.fileName)
                                            .font(.subheadline.weight(.medium))
                                            .lineLimit(1)
                                        if index == 0 {
                                            Text("BEST QUALITY")
                                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                                .foregroundStyle(AuricTheme.bitPerfectGreen)
                                        }
                                    }

                                    Text("\(track.qualityBadge) · \(Formatters.formatFileSize(track.raw.fileSize))")
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(track.isHiRes ? AuricTheme.hiResGold : .secondary)

                                    Text(track.raw.relativePath)
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary.opacity(0.75))
                                        .lineLimit(1)
                                }

                                Spacer()

                                Button(role: .destructive) {
                                    Haptics.lightImpact()
                                    appState.removeTrackFromCatalog(trackId: track.id)
                                } label: {
                                    Image(systemName: "minus.circle.fill")
                                        .foregroundStyle(.red)
                                        .font(.title3)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Hide duplicate from catalog")
                            }
                            .padding(.vertical, 3)
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Duplicate Reviewer")
    }
}
