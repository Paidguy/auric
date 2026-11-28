import SwiftUI

enum TrackSortOrder: String, CaseIterable, Identifiable {
    case title = "Title"
    case artist = "Artist"
    case dateAdded = "Recently Added"
    case recentlyPlayed = "Recently Played"
    case playCount = "Most Played"
    case year = "Year"

    var id: String { rawValue }
}

enum AlbumSortOrder: String, CaseIterable, Identifiable {
    case title = "Title"
    case artist = "Artist"
    case dateAdded = "Recently Added"
    case year = "Release Year"

    var id: String { rawValue }
}

struct LibraryView: View {
    @Bindable var appState: AppState

    private let recentColumns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    NavigationLink {
                        PlaylistsListView(appState: appState)
                    } label: {
                        categoryRow(title: "Playlists", icon: "music.note.list")
                    }

                    NavigationLink {
                        ArtistsBrowserView(appState: appState)
                    } label: {
                        categoryRow(title: "Artists", icon: "music.mic")
                    }

                    NavigationLink {
                        AlbumsBrowserView(appState: appState)
                    } label: {
                        categoryRow(title: "Albums", icon: "square.stack")
                    }

                    NavigationLink {
                        SongsAZBrowserView(appState: appState)
                    } label: {
                        categoryRow(title: "Songs", icon: "music.note")
                    }

                    NavigationLink {
                        FavoritesBrowserView(appState: appState)
                    } label: {
                        categoryRow(title: "Favorites", icon: "star")
                    }

                    NavigationLink {
                        GenresBrowserView(appState: appState)
                    } label: {
                        categoryRow(title: "Genres", icon: "guitars")
                    }

                    NavigationLink {
                        FoldersBrowserView(appState: appState)
                    } label: {
                        categoryRow(title: "Folders", icon: "folder")
                    }
                }

                if !appState.recentlyAddedAlbums.isEmpty {
                    Section {
                        LazyVGrid(columns: recentColumns, spacing: 20) {
                            ForEach(appState.recentlyAddedAlbums.prefix(12)) { album in
                                NavigationLink {
                                    AlbumDetailView(album: album, appState: appState)
                                } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        ArtworkImageView(artworkKey: album.artworkKey, cornerRadius: 10)
                                            .aspectRatio(1, contentMode: .fit)

                                        Text(album.title)
                                            .font(.subheadline.weight(.medium))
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
                        .padding(.top, 6)
                        .listRowInsets(EdgeInsets(top: 4, leading: 20, bottom: 96, trailing: 20))
                        .listRowSeparator(.hidden)
                    } header: {
                        Text("Recently Added")
                            .font(.title3.bold())
                            .foregroundStyle(.primary)
                            .textCase(nil)
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle("Library")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Haptics.lightImpact()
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

    private func categoryRow(title: String, icon: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .regular))
                .foregroundStyle(AuricTheme.appleMusicRed)
                .frame(width: 26)

            Text(title)
                .font(.title3.weight(.regular))
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Recently Added Browser View

struct RecentlyAddedBrowserView: View {
    @Bindable var appState: AppState
    @State private var selectedSegment: Int = 0

    private let columns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    var body: some View {
        List {
            Section {
                Picker("View", selection: $selectedSegment) {
                    Text("Albums").tag(0)
                    Text("Songs").tag(1)
                }
                .pickerStyle(.segmented)
                .padding(.vertical, 4)
                .listRowSeparator(.hidden)
            }

            if selectedSegment == 0 {
                if appState.recentlyAddedAlbums.isEmpty {
                    ContentUnavailableView(
                        "No Albums Yet",
                        systemImage: "square.stack",
                        description: Text("Add a music folder from Files to populate your library.")
                    )
                } else {
                    LazyVGrid(columns: columns, spacing: 20) {
                        ForEach(appState.recentlyAddedAlbums) { album in
                            NavigationLink {
                                AlbumDetailView(album: album, appState: appState)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    ArtworkImageView(artworkKey: album.artworkKey, cornerRadius: 10)
                                        .aspectRatio(1, contentMode: .fit)
                                    Text(album.title)
                                        .font(.subheadline.weight(.medium))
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
            } else {
                if appState.recentlyAddedTracks.isEmpty {
                    ContentUnavailableView(
                        "No Songs Yet",
                        systemImage: "music.note",
                        description: Text("Add audio files to On My iPhone › Auric or link a folder from Files.")
                    )
                } else {
                    Section {
                        playShuffleHeader(tracks: appState.recentlyAddedTracks)
                            .listRowSeparator(.hidden)
                    }

                    ForEach(appState.recentlyAddedTracks) { track in
                        TrackRowView(track: track, appState: appState, queueContext: appState.recentlyAddedTracks)
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Recently Added")
    }

    private func playShuffleHeader(tracks: [EffectiveTrack]) -> some View {
        HStack(spacing: 12) {
            Button {
                if let first = tracks.first(where: { $0.isSupported }) {
                    Haptics.mediumImpact()
                    appState.audioEngine.play(track: first, inQueue: tracks)
                }
            } label: {
                Label("Play", systemImage: "play.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(AuricTheme.appleMusicRed))
            }
            .buttonStyle(ScaleTouchButtonStyle())

            Button {
                Haptics.mediumImpact()
                appState.audioEngine.playShuffled(tracks: tracks)
            } label: {
                Label("Shuffle", systemImage: "shuffle")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AuricTheme.appleMusicRed)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(AuricTheme.appleMusicRed.opacity(0.14)))
            }
            .buttonStyle(ScaleTouchButtonStyle())
        }
        .padding(.vertical, 4)
    }
}

// MARK: - Recently Played Browser View

struct RecentlyPlayedBrowserView: View {
    @Bindable var appState: AppState

    var body: some View {
        List {
            if appState.recentlyPlayedTracks.isEmpty {
                ContentUnavailableView(
                    "Nothing Played Recently",
                    systemImage: "clock",
                    description: Text("Songs you listen to will appear here.")
                )
            } else {
                ForEach(appState.recentlyPlayedTracks) { track in
                    TrackRowView(track: track, appState: appState, queueContext: appState.recentlyPlayedTracks)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Recently Played")
    }
}

// MARK: - Songs Browser with A–Z Index

struct SongsAZBrowserView: View {
    @Bindable var appState: AppState
    @State private var sortOrder: TrackSortOrder = .title
    @State private var filterText: String = ""

    private let alphabet = ["A","B","C","D","E","F","G","H","I","J","K","L","M","N","O","P","Q","R","S","T","U","V","W","X","Y","Z","#"]

    private var filteredTracks: [EffectiveTrack] {
        let trimmed = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = appState.tracks.filter { track in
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
                                    Haptics.mediumImpact()
                                    appState.audioEngine.play(track: first, inQueue: filteredTracks)
                                }
                            } label: {
                                Label("Play", systemImage: "play.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(AuricTheme.appleMusicRed))
                            }
                            .buttonStyle(ScaleTouchButtonStyle())

                            Button {
                                Haptics.mediumImpact()
                                appState.audioEngine.playShuffled(tracks: filteredTracks)
                            } label: {
                                Label("Shuffle", systemImage: "shuffle")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(AuricTheme.appleMusicRed)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(AuricTheme.appleMusicRed.opacity(0.14)))
                            }
                            .buttonStyle(ScaleTouchButtonStyle())
                        }
                        .padding(.vertical, 4)
                        .listRowSeparator(.hidden)
                    }

                    if sortOrder == .title || sortOrder == .artist {
                        ForEach(groupedByLetter, id: \.letter) { group in
                            Section(group.letter) {
                                ForEach(group.tracks) { track in
                                    TrackRowView(track: track, appState: appState, queueContext: filteredTracks)
                                        .padding(.trailing, 14)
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
                                    .font(.system(size: 10, weight: .bold))
                                    .foregroundStyle(AuricTheme.appleMusicRed)
                                    .frame(width: 18, height: 13)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 6)
                    .padding(.trailing, 3)
                }
            }
        }
        .navigationTitle("Songs")
        .searchable(text: $filterText, prompt: "Find in Songs")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Sort By", selection: $sortOrder) {
                        ForEach(TrackSortOrder.allCases) { order in
                            Text(order.rawValue).tag(order)
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
                }
            }
        }
    }
}

// MARK: - Albums, Artists, Genres, Folders, Favorites Browsers

struct AlbumsBrowserView: View {
    @Bindable var appState: AppState
    @State private var sortOrder: AlbumSortOrder = .title
    @State private var filterText: String = ""

    private let columns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    private var displayedAlbums: [AlbumRecord] {
        let trimmed = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = appState.albums.filter { album in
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

    var body: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 22) {
                ForEach(displayedAlbums) { album in
                    NavigationLink {
                        AlbumDetailView(album: album, appState: appState)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            ArtworkImageView(artworkKey: album.artworkKey, cornerRadius: 10)
                                .aspectRatio(1, contentMode: .fit)

                            Text(album.title)
                                .font(.subheadline.weight(.medium))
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
            .padding(20)
            .padding(.bottom, 96)
        }
        .navigationTitle("Albums")
        .searchable(text: $filterText, prompt: "Find in Albums")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Picker("Sort By", selection: $sortOrder) {
                        ForEach(AlbumSortOrder.allCases) { order in
                            Text(order.rawValue).tag(order)
                        }
                    }
                } label: {
                    Image(systemName: "arrow.up.arrow.down")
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
                            .font(.body.weight(.medium))
                        Text("\(artist.albumCount) albums · \(artist.trackCount) songs")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 2)
            }
        }
        .listStyle(.plain)
        .navigationTitle("Artists")
        .searchable(text: $filterText, prompt: "Find in Artists")
    }
}

struct GenresBrowserView: View {
    @Bindable var appState: AppState

    var body: some View {
        List(appState.genres) { genre in
            NavigationLink {
                let genreTracks = appState.tracks.filter {
                    let g = ($0.genre ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    return (g.isEmpty ? "Other" : g) == genre.name
                }
                List(genreTracks) { track in
                    TrackRowView(track: track, appState: appState, queueContext: genreTracks)
                }
                .listStyle(.plain)
                .navigationTitle(genre.name)
            } label: {
                HStack(spacing: 14) {
                    ArtworkImageView(artworkKey: genre.representativeArtworkKey, cornerRadius: 8)
                        .frame(width: 46, height: 46)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(genre.name)
                            .font(.body.weight(.medium))
                        Text("\(genre.trackCount) songs")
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
                                .foregroundStyle(folder.isAvailable ? AuricTheme.appleMusicRed : .orange)
                                .frame(width: 28)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(folder.displayName)
                                    .font(.body.weight(.medium))
                                Text(folder.isBuiltInDocuments ? "On My iPhone › Auric" : (folder.isAvailable ? folder.relativePathHint : "Disconnected folder"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                }
            } footer: {
                Text("Add folders from the Files app or copy music into On My iPhone › Auric.")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Folders")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showPicker = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Add Folder")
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
        }
    }

    var body: some View {
        List {
            if sortedFavorites.isEmpty {
                ContentUnavailableView(
                    "No Favorites Yet",
                    systemImage: "star",
                    description: Text("Favorite a song in Now Playing or from any song's menu.")
                )
            } else {
                Section {
                    HStack(spacing: 12) {
                        Button {
                            if let first = sortedFavorites.first(where: { $0.isSupported }) {
                                Haptics.mediumImpact()
                                appState.audioEngine.play(track: first, inQueue: sortedFavorites)
                            }
                        } label: {
                            Label("Play", systemImage: "play.fill")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(AuricTheme.appleMusicRed))
                        }
                        .buttonStyle(ScaleTouchButtonStyle())

                        Button {
                            Haptics.mediumImpact()
                            appState.audioEngine.playShuffled(tracks: sortedFavorites)
                        } label: {
                            Label("Shuffle", systemImage: "shuffle")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AuricTheme.appleMusicRed)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 11)
                                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(AuricTheme.appleMusicRed.opacity(0.14)))
                        }
                        .buttonStyle(ScaleTouchButtonStyle())
                    }
                    .padding(.vertical, 4)
                    .listRowSeparator(.hidden)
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
                    Image(systemName: "arrow.up.arrow.down")
                }
            }
        }
    }
}

// MARK: - Album Detail View (Apple Music Editorial Layout)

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
                    cornerRadius: 12,
                    showShadow: true,
                    isPlaying: true,
                    scalesWhenPaused: false
                )
                .frame(width: 256, height: 256)
                .padding(.top, 10)

                VStack(spacing: 4) {
                    Text(album.title)
                        .font(.title2.bold())
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)

                    if let matchedArtist = appState.artists.first(where: { $0.name == album.albumArtist }) {
                        NavigationLink {
                            ArtistDetailView(artist: matchedArtist, appState: appState)
                        } label: {
                            Text(album.albumArtist)
                                .font(.title3.weight(.regular))
                                .foregroundStyle(AuricTheme.appleMusicRed)
                        }
                        .buttonStyle(.plain)
                    } else {
                        Text(album.albumArtist)
                            .font(.title3.weight(.regular))
                            .foregroundStyle(AuricTheme.appleMusicRed)
                    }

                    HStack(spacing: 6) {
                        if let genre = album.genre, !genre.isEmpty {
                            Text(genre.uppercased())
                        }
                        if let year = album.year {
                            Text("· \(String(year))")
                        }
                        if album.isHiRes {
                            Text("· Hi-Res Lossless")
                        } else if album.isLossless {
                            Text("· Lossless")
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .padding(.top, 2)
                }

                HStack(spacing: 14) {
                    Button {
                        if let first = albumTracks.first(where: { $0.isSupported }) {
                            Haptics.mediumImpact()
                            appState.audioEngine.play(track: first, inQueue: albumTracks)
                        }
                    } label: {
                        Label("Play", systemImage: "play.fill")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(AuricTheme.appleMusicRed))
                    }
                    .buttonStyle(ScaleTouchButtonStyle())

                    Button {
                        Haptics.mediumImpact()
                        appState.audioEngine.playShuffled(tracks: albumTracks)
                    } label: {
                        Label("Shuffle", systemImage: "shuffle")
                            .font(.headline)
                            .foregroundStyle(AuricTheme.appleMusicRed)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(AuricTheme.appleMusicRed.opacity(0.14)))
                    }
                    .buttonStyle(ScaleTouchButtonStyle())
                }
                .padding(.horizontal, 20)

                Divider()
                    .padding(.horizontal, 20)

                VStack(spacing: 0) {
                    ForEach(Array(albumTracks.enumerated()), id: \.element.id) { idx, track in
                        TrackRowView(
                            track: track,
                            appState: appState,
                            queueContext: albumTracks,
                            albumTrackNumber: track.trackNumber ?? (idx + 1)
                        )
                        .padding(.horizontal, 20)

                        if idx + 1 < albumTracks.count {
                            Divider()
                                .padding(.leading, 52)
                        }
                    }
                }

                Text("\(albumTracks.count) songs, \(Formatters.formatDuration(album.totalDuration))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.top, 4)
                    .padding(.bottom, 110)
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

// MARK: - Clean Apple Music Song Row

struct TrackRowView: View {
    let track: EffectiveTrack
    @Bindable var appState: AppState
    let queueContext: [EffectiveTrack]
    var albumTrackNumber: Int? = nil

    @State private var showInfoSheet = false
    @State private var showAddToPlaylistSheet = false
    @State private var navigateToAlbum: AlbumRecord?
    @State private var navigateToArtist: ArtistRecord?

    private var isCurrentTrack: Bool {
        appState.audioEngine.currentTrack?.id == track.id
    }

    var body: some View {
        Button {
            Haptics.lightImpact()
            appState.audioEngine.play(track: track, inQueue: queueContext)
        } label: {
            HStack(spacing: 12) {
                if let trackNum = albumTrackNumber {
                    Text("\(trackNum)")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(isCurrentTrack ? AuricTheme.appleMusicRed : .secondary)
                        .frame(width: 24, alignment: .center)
                } else {
                    ArtworkImageView(artworkKey: track.artworkKey, cornerRadius: 7)
                        .frame(width: 48, height: 48)
                        .opacity(track.isSupported ? 1.0 : 0.45)
                }

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(track.title)
                            .font(.body)
                            .foregroundStyle(
                                isCurrentTrack
                                    ? AuricTheme.appleMusicRed
                                    : (track.isSupported ? .primary : .secondary)
                            )
                            .lineLimit(1)

                        if track.isFavorite {
                            Image(systemName: "star.fill")
                                .font(.system(size: 10))
                                .foregroundStyle(AuricTheme.appleMusicRed)
                        }
                    }

                    if albumTrackNumber == nil {
                        Text(track.artist)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Spacer()

                if isCurrentTrack && appState.audioEngine.isPlaying {
                    Image(systemName: "waveform")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AuricTheme.appleMusicRed)
                } else if track.isSupported {
                    Text(Formatters.formatDuration(track.duration))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, albumTrackNumber != nil ? 11 : 6)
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
                    Label("Play Last", systemImage: "text.line.last.and.arrowtriangle.forward")
                }

                Button {
                    showAddToPlaylistSheet = true
                } label: {
                    Label("Add to a Playlist...", systemImage: "text.badge.plus")
                }

                Button {
                    appState.toggleFavorite(for: track)
                } label: {
                    Label(
                        track.isFavorite ? "Undo Favorite" : "Favorite",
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
                Label("Song Info", systemImage: "info.circle")
            }

            if let fileURL = appState.bookmarkManager.resolveTrackURL(for: track.raw) {
                ShareLink(item: fileURL) {
                    Label("Share Song", systemImage: "square.and.arrow.up")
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
