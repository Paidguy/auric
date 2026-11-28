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
    @State private var showEditCategoriesSheet = false

    private let recentColumns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    // Apple Music Category Navigation List (User Customizable Order & Visibility)
                    VStack(spacing: 0) {
                        let visibleCategories = appState.visibleLibrarySections
                        ForEach(Array(visibleCategories.enumerated()), id: \.element.id) { idx, section in
                            libraryCategoryDestination(for: section)

                            if idx + 1 < visibleCategories.count {
                                categoryDivider
                            }
                        }
                    }
                    .padding(.top, 4)

                    if appState.showRecentlyAddedInLibrary && !appState.recentlyAddedAlbums.isEmpty {
                        VStack(alignment: .leading, spacing: 14) {
                            AuricSectionHeader("Recently Added") {
                                RecentlyAddedBrowserView(appState: appState)
                            }
                            .padding(.horizontal, 20)

                            LazyVGrid(columns: recentColumns, spacing: 20) {
                                ForEach(appState.recentlyAddedAlbums.prefix(16)) { album in
                                    AlbumGridCardView(album: album, appState: appState)
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                }
                .auricTabBottomClearance()
            }
            .refreshable {
                await appState.rescanAllFoldersAsync()
            }
            .navigationTitle("Library")
            .toolbar {
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Edit") {
                        Haptics.selection()
                        showEditCategoriesSheet = true
                    }
                    .foregroundStyle(AuricTheme.appleMusicRed)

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
            .sheet(isPresented: $showEditCategoriesSheet) {
                NavigationStack {
                    LibraryCategoriesCustomizationView(appState: appState)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { showEditCategoriesSheet = false }
                                    .fontWeight(.semibold)
                            }
                        }
                }
                .auricSheetPresentation()
            }
        }
    }

    @ViewBuilder
    private func libraryCategoryDestination(for section: LibrarySection) -> some View {
        switch section {
        case .playlists:
            categoryLink(title: section.title, icon: section.systemImage) {
                PlaylistsListView(appState: appState)
            }
        case .artists:
            categoryLink(title: section.title, icon: section.systemImage) {
                ArtistsBrowserView(appState: appState)
            }
        case .albums:
            categoryLink(title: section.title, icon: section.systemImage) {
                AlbumsBrowserView(appState: appState)
            }
        case .songs:
            categoryLink(title: section.title, icon: section.systemImage) {
                SongsAZBrowserView(appState: appState)
            }
        case .favorites:
            categoryLink(title: section.title, icon: section.systemImage) {
                FavoritesBrowserView(appState: appState)
            }
        case .genres:
            categoryLink(title: section.title, icon: section.systemImage) {
                GenresBrowserView(appState: appState)
            }
        case .folders:
            categoryLink(title: section.title, icon: section.systemImage) {
                FoldersBrowserView(appState: appState)
            }
        }
    }

    private var categoryDivider: some View {
        Divider()
            .padding(.leading, 58)
    }

    private func categoryLink<Destination: View>(
        title: String,
        icon: String,
        @ViewBuilder destination: @escaping () -> Destination
    ) -> some View {
        NavigationLink(destination: destination) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(AuricTheme.appleMusicRed)
                    .frame(width: 26, alignment: .center)

                Text(title)
                    .font(.title3.weight(.regular))
                    .foregroundStyle(.primary)

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Reusable Apple Music Album Grid Tile

struct AlbumGridCardView: View {
    let album: AlbumRecord
    @Bindable var appState: AppState

    var body: some View {
        NavigationLink {
            AlbumDetailView(album: album, appState: appState)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                ArtworkImageView(artworkKey: album.artworkKey, cornerRadius: 11)
                    .aspectRatio(1, contentMode: .fit)
                    .shadow(color: Color.black.opacity(0.10), radius: 8, x: 0, y: 4)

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
        .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.97))
        .contextMenu {
            Button {
                playAlbum(shuffled: false)
            } label: {
                Label("Play", systemImage: "play.fill")
            }

            Button {
                playAlbum(shuffled: true)
            } label: {
                Label("Shuffle", systemImage: "shuffle")
            }
        }
    }

    private func playAlbum(shuffled: Bool) {
        guard let albumId = album.id,
              let tracks = try? AppDatabase.shared.fetchTracks(forAlbumId: albumId) else { return }
        Haptics.mediumImpact()
        if shuffled {
            appState.audioEngine.playShuffled(tracks: tracks)
        } else if let first = tracks.first(where: { $0.isSupported }) {
            appState.audioEngine.play(track: first, inQueue: tracks)
        }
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
        Group {
            if selectedSegment == 0 {
                ScrollView {
                    VStack(spacing: 16) {
                        segmentPicker
                            .padding(.horizontal, 20)
                            .padding(.top, 8)

                        if appState.recentlyAddedAlbums.isEmpty {
                            ContentUnavailableView(
                                "No Albums Yet",
                                systemImage: "square.stack",
                                description: Text("Add a music folder from Files to populate your library.")
                            )
                            .padding(.top, 48)
                        } else {
                            LazyVGrid(columns: columns, spacing: 20) {
                                ForEach(appState.recentlyAddedAlbums) { album in
                                    AlbumGridCardView(album: album, appState: appState)
                                }
                            }
                            .padding(.horizontal, 20)
                        }
                    }
                    .auricTabBottomClearance()
                }
            } else {
                List {
                    Section {
                        segmentPicker
                            .listRowSeparator(.hidden)
                    }

                    if appState.recentlyAddedTracks.isEmpty {
                        ContentUnavailableView(
                            "No Songs Yet",
                            systemImage: "music.note",
                            description: Text("Add audio files to On My iPhone › Auric or link a folder from Files.")
                        )
                    } else {
                        Section {
                            AuricPlayShuffleBar(
                                onPlay: {
                                    if let first = appState.recentlyAddedTracks.first(where: { $0.isSupported }) {
                                        appState.audioEngine.play(track: first, inQueue: appState.recentlyAddedTracks)
                                    }
                                },
                                onShuffle: {
                                    appState.audioEngine.playShuffled(tracks: appState.recentlyAddedTracks)
                                }
                            )
                            .padding(.vertical, 4)
                            .listRowSeparator(.hidden)
                        }

                        ForEach(appState.recentlyAddedTracks) { track in
                            TrackRowView(track: track, appState: appState, queueContext: appState.recentlyAddedTracks)
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
        .navigationTitle("Recently Added")
    }

    private var segmentPicker: some View {
        Picker("View", selection: $selectedSegment) {
            Text("Albums").tag(0)
            Text("Songs").tag(1)
        }
        .pickerStyle(.segmented)
    }
}

// MARK: - Recently Played Browser View

struct RecentlyPlayedBrowserView: View {
    @Bindable var appState: AppState
    @State private var showClearHistoryConfirmation = false

    var body: some View {
        List {
            if appState.recentlyPlayedTracks.isEmpty {
                ContentUnavailableView(
                    "Nothing Played Recently",
                    systemImage: "clock",
                    description: Text("Songs you listen to will appear here.")
                )
            } else {
                Section {
                    AuricPlayShuffleBar(
                        onPlay: {
                            if let first = appState.recentlyPlayedTracks.first(where: { $0.isSupported }) {
                                appState.audioEngine.play(track: first, inQueue: appState.recentlyPlayedTracks)
                            }
                        },
                        onShuffle: {
                            appState.audioEngine.playShuffled(tracks: appState.recentlyPlayedTracks)
                        }
                    )
                    .padding(.vertical, 4)
                    .listRowSeparator(.hidden)
                }

                ForEach(appState.recentlyPlayedTracks) { track in
                    TrackRowView(track: track, appState: appState, queueContext: appState.recentlyPlayedTracks)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Recently Played")
        .toolbar {
            if !appState.recentlyPlayedTracks.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Clear") {
                        showClearHistoryConfirmation = true
                    }
                    .foregroundStyle(AuricTheme.appleMusicRed)
                }
            }
        }
        .confirmationDialog(
            "Clear Listening History?",
            isPresented: $showClearHistoryConfirmation,
            titleVisibility: .visible
        ) {
            Button("Clear History", role: .destructive) {
                appState.clearListeningHistory()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This clears your recently played list and resets local play counts.")
        }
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
                        AuricPlayShuffleBar(
                            onPlay: {
                                if let first = filteredTracks.first(where: { $0.isSupported }) {
                                    appState.audioEngine.play(track: first, inQueue: filteredTracks)
                                }
                            },
                            onShuffle: {
                                appState.audioEngine.playShuffled(tracks: filteredTracks)
                            }
                        )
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
        .onAppear {
            sortOrder = appState.defaultTrackSortOrder
        }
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
                    AlbumGridCardView(album: album, appState: appState)
                }
            }
            .padding(20)
            .auricTabBottomClearance()
        }
        .navigationTitle("Albums")
        .searchable(text: $filterText, prompt: "Find in Albums")
        .onAppear {
            sortOrder = appState.defaultAlbumSortOrder
        }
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
    @State private var folderPendingRemoval: LibraryFolderRecord?

    var body: some View {
        List {
            Section {
                ForEach(appState.folders) { folder in
                    let folderTracks = appState.tracks.filter { $0.raw.folderId == folder.id }
                    NavigationLink {
                        List {
                            if folderTracks.isEmpty {
                                ContentUnavailableView(
                                    "No Songs in Folder",
                                    systemImage: "folder",
                                    description: Text("Add audio files to this folder and rescan your library.")
                                )
                            } else {
                                Section {
                                    AuricPlayShuffleBar(
                                        onPlay: {
                                            if let first = folderTracks.first(where: { $0.isSupported }) {
                                                appState.audioEngine.play(track: first, inQueue: folderTracks)
                                            }
                                        },
                                        onShuffle: {
                                            appState.audioEngine.playShuffled(tracks: folderTracks)
                                        }
                                    )
                                    .padding(.vertical, 4)
                                    .listRowSeparator(.hidden)
                                }

                                ForEach(folderTracks) { track in
                                    TrackRowView(track: track, appState: appState, queueContext: folderTracks)
                                }
                            }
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
                                Text(folder.isBuiltInDocuments ? "On My iPhone › Auric · \(folderTracks.count) songs" : (folder.isAvailable ? "\(folderTracks.count) songs · \(folder.relativePathHint)" : "Disconnected folder"))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    .swipeActions(edge: .trailing) {
                        if !folder.isBuiltInDocuments {
                            Button(role: .destructive) {
                                folderPendingRemoval = folder
                            } label: {
                                Label("Unlink", systemImage: "trash")
                            }
                        }
                    }
                    .contextMenu {
                        if let first = folderTracks.first(where: { $0.isSupported }) {
                            Button {
                                appState.audioEngine.play(track: first, inQueue: folderTracks)
                            } label: {
                                Label("Play Folder", systemImage: "play.fill")
                            }
                            Button {
                                appState.audioEngine.playShuffled(tracks: folderTracks)
                            } label: {
                                Label("Shuffle Folder", systemImage: "shuffle")
                            }
                        }
                        if !folder.isBuiltInDocuments {
                            Divider()
                            Button(role: .destructive) {
                                folderPendingRemoval = folder
                            } label: {
                                Label("Remove Linked Folder...", systemImage: "trash")
                            }
                        }
                    }
                }
            } footer: {
                Text("Add folders from the Files app or copy music into On My iPhone › Auric.")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Folders")
        .confirmationDialog(
            "Remove \"\(folderPendingRemoval?.displayName ?? "Folder")\"?",
            isPresented: Binding(
                get: { folderPendingRemoval != nil },
                set: { if !$0 { folderPendingRemoval = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Remove Folder from Library", role: .destructive) {
                if let fid = folderPendingRemoval?.id {
                    appState.removeFolder(id: fid)
                }
                folderPendingRemoval = nil
            }
            Button("Cancel", role: .cancel) {
                folderPendingRemoval = nil
            }
        } message: {
            Text("Unlinking this folder removes its songs from your Auric library without deleting any files from your device.")
        }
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
                    AuricPlayShuffleBar(
                        onPlay: {
                            if let first = sortedFavorites.first(where: { $0.isSupported }) {
                                appState.audioEngine.play(track: first, inQueue: sortedFavorites)
                            }
                        },
                        onShuffle: {
                            appState.audioEngine.playShuffled(tracks: sortedFavorites)
                        }
                    )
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

// MARK: - Album Detail View (Apple Music Editorial Layout + Full-Bleed Ambient Glow)

struct AlbumDetailView: View {
    let album: AlbumRecord
    @Bindable var appState: AppState
    @State private var albumTracks: [EffectiveTrack] = []
    @State private var palette: ArtworkPalette = .defaultAuric

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 18) {
                    MotionArtworkView(
                        artworkKey: album.artworkKey,
                        audioFileURL: albumTracks.first.flatMap { appState.bookmarkManager.resolveTrackURL(for: $0.raw) },
                        albumTitle: album.title,
                        albumFolderPath: album.folderPath,
                        cornerRadius: 14,
                        showShadow: true,
                        isPlaying: true,
                        scalesWhenPaused: false
                    )
                    .frame(width: 268, height: 268)
                    .padding(.top, 10)

                    VStack(spacing: 5) {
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
                            if album.isHiRes || album.isLossless {
                                HStack(spacing: 3) {
                                    Image(systemName: "waveform")
                                        .font(.system(size: 9, weight: .bold))
                                    Text(album.isHiRes ? "Hi-Res Lossless" : "Lossless")
                                }
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2.5)
                                .background(Color.primary.opacity(0.08), in: Capsule())
                            }
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
                    }

                    AuricPlayShuffleBar(
                        onPlay: {
                            if let first = albumTracks.first(where: { $0.isSupported }) {
                                appState.audioEngine.play(track: first, inQueue: albumTracks)
                            }
                        },
                        onShuffle: {
                            appState.audioEngine.playShuffled(tracks: albumTracks)
                        }
                    )
                    .padding(.horizontal, 20)
                }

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
                                .padding(.trailing, 20)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    if let year = album.year {
                        Text(String(year))
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    Text("\(albumTracks.count) \(albumTracks.count == 1 ? "song" : "songs"), \(Formatters.formatDuration(album.totalDuration))")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 20)
                .padding(.top, 4)
                .auricTabBottomClearance()
            }
        }
        .background(alignment: .top) {
            ZStack {
                LinearGradient(
                    colors: [palette.primary.opacity(0.24), palette.secondary.opacity(0.10), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
                if let key = album.artworkKey, !key.isEmpty {
                    ArtworkImageView(artworkKey: key, cornerRadius: 0)
                        .blur(radius: 78)
                        .opacity(0.28)
                }
            }
            .frame(height: 440)
            .mask(
                LinearGradient(
                    colors: [.black, .black.opacity(0.55), .clear],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .ignoresSafeArea(edges: .top)
            .allowsHitTesting(false)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        if let first = albumTracks.first(where: { $0.isSupported }) {
                            appState.audioEngine.play(track: first, inQueue: albumTracks)
                        }
                    } label: {
                        Label("Play Album", systemImage: "play.fill")
                    }

                    Button {
                        appState.audioEngine.playShuffled(tracks: albumTracks)
                    } label: {
                        Label("Shuffle Album", systemImage: "shuffle")
                    }

                    if !albumTracks.isEmpty {
                        Divider()
                        Button {
                            for track in albumTracks.reversed() where track.isSupported {
                                appState.audioEngine.playNext(track)
                            }
                        } label: {
                            Label("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .fontWeight(.semibold)
                }
            }
        }
        .task {
            if let albumId = album.id {
                albumTracks = (try? AppDatabase.shared.fetchTracks(forAlbumId: albumId)) ?? []
            }
            palette = await ArtworkCache.shared.palette(forKey: album.artworkKey)
        }
    }
}

// MARK: - Clean Apple Music Song Row

struct TrackRowView: View {
    let track: EffectiveTrack
    @Bindable var appState: AppState
    let queueContext: [EffectiveTrack]
    var albumTrackNumber: Int? = nil
    var onRemoveFromPlaylist: (() -> Void)? = nil

    @State private var showInfoSheet = false
    @State private var showAddToPlaylistSheet = false
    @State private var showDeleteConfirmation = false
    @State private var navigateToAlbum: AlbumRecord?
    @State private var navigateToArtist: ArtistRecord?

    private var isCurrentTrack: Bool {
        appState.audioEngine.currentTrack?.id == track.id
    }

    private var isStoredInAppDocuments: Bool {
        appState.isTrackStoredInAppDocuments(track)
    }

    var body: some View {
        HStack(spacing: 10) {
            Button {
                Haptics.lightImpact()
                appState.audioEngine.play(track: track, inQueue: queueContext)
            } label: {
                HStack(spacing: 12) {
                    if let trackNum = albumTrackNumber {
                        if isCurrentTrack {
                            AnimatedEqualizerBars(
                                isPlaying: appState.audioEngine.isPlaying,
                                color: AuricTheme.appleMusicRed,
                                barWidth: 2.5,
                                maxHeight: 13
                            )
                            .frame(width: 24, alignment: .center)
                        } else {
                            Text("\(trackNum)")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 24, alignment: .center)
                        }
                    } else {
                        ZStack {
                            ArtworkImageView(artworkKey: track.artworkKey, cornerRadius: 7)
                                .frame(width: 48, height: 48)
                                .opacity(track.isSupported ? 1.0 : 0.45)

                            if isCurrentTrack {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color.black.opacity(0.45))
                                    .frame(width: 48, height: 48)
                                AnimatedEqualizerBars(
                                    isPlaying: appState.audioEngine.isPlaying,
                                    color: .white,
                                    barWidth: 2.6,
                                    maxHeight: 15
                                )
                            }
                        }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 5) {
                            Text(track.title)
                                .font(.body.weight(isCurrentTrack ? .semibold : .regular))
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

                    Spacer(minLength: 4)
                }
                .padding(.vertical, albumTrackNumber != nil ? 11 : 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!track.isSupported)

            Menu {
                trackMenuActions
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 30, height: 36)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("More options for \(track.title)")
        }
        .contextMenu {
            trackMenuActions
        }
        .confirmationDialog(
            "Remove \"\(track.title)\"?",
            isPresented: $showDeleteConfirmation,
            titleVisibility: .visible
        ) {
            if isStoredInAppDocuments {
                Button("Delete File & Remove from Library", role: .destructive) {
                    appState.removeTrackFromLibrary(track, deleteLocalFileIfInAppDocuments: true)
                }
            }
            Button("Remove from Library Index", role: .destructive) {
                appState.removeTrackFromLibrary(track, deleteLocalFileIfInAppDocuments: false)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if isStoredInAppDocuments {
                Text("This song is stored in On My iPhone › Auric. You can delete the local audio file or remove it from your library index.")
            } else {
                Text("This removes the song from your Auric library without deleting the file from its external folder.")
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

    @ViewBuilder
    private var trackMenuActions: some View {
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

        Divider()

        if let onRemoveFromPlaylist {
            Button(role: .destructive) {
                onRemoveFromPlaylist()
            } label: {
                Label("Remove from Playlist", systemImage: "minus.circle")
            }
        }

        Button(role: .destructive) {
            showDeleteConfirmation = true
        } label: {
            Label("Remove from Library...", systemImage: "trash")
        }
    }
}
