import SwiftUI

enum TrackSortOrder: String, CaseIterable, Identifiable, Codable, Sendable {
    case title = "Title"
    case artist = "Artist"
    case album = "Album"
    case trackNumber = "Track Number"
    case dateAdded = "Recently Added"
    case recentlyPlayed = "Recently Played"
    case duration = "Duration"
    case playCount = "Most Played"
    case year = "Year"

    var id: String { rawValue }

    var defaultAscending: Bool {
        switch self {
        case .title, .artist, .album, .trackNumber:
            return true
        case .dateAdded, .recentlyPlayed, .duration, .playCount, .year:
            return false
        }
    }

    func directionLabel(ascending: Bool) -> String {
        switch self {
        case .title, .artist, .album:
            return ascending ? "A–Z" : "Z–A"
        case .trackNumber:
            return ascending ? "1–9" : "9–1"
        case .dateAdded:
            return ascending ? "Oldest First" : "Newest First"
        case .recentlyPlayed:
            return ascending ? "Oldest First" : "Most Recent"
        case .duration:
            return ascending ? "Shortest First" : "Longest First"
        case .playCount:
            return ascending ? "Least Played" : "Most Played"
        case .year:
            return ascending ? "Oldest First" : "Newest First"
        }
    }

    func sort(_ tracks: [EffectiveTrack], ascending: Bool) -> [EffectiveTrack] {
        tracks.sorted { a, b in
            switch self {
            case .title:
                let cmp = Formatters.canonicalSortName(a.title)
                    .localizedCaseInsensitiveCompare(Formatters.canonicalSortName(b.title))
                if cmp != .orderedSame {
                    return ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
                }
            case .artist:
                let cmp = Formatters.canonicalSortName(a.artist)
                    .localizedCaseInsensitiveCompare(Formatters.canonicalSortName(b.artist))
                if cmp != .orderedSame {
                    return ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
                }
            case .album:
                let cmp = Formatters.canonicalSortName(a.album)
                    .localizedCaseInsensitiveCompare(Formatters.canonicalSortName(b.album))
                if cmp != .orderedSame {
                    return ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
                }
                let discA = a.discNumber ?? 1
                let discB = b.discNumber ?? 1
                if discA != discB {
                    return ascending ? (discA < discB) : (discA > discB)
                }
                let trkA = a.trackNumber ?? Int.max
                let trkB = b.trackNumber ?? Int.max
                if trkA != trkB {
                    return ascending ? (trkA < trkB) : (trkA > trkB)
                }
            case .trackNumber:
                let discA = a.discNumber ?? 1
                let discB = b.discNumber ?? 1
                if discA != discB {
                    return ascending ? (discA < discB) : (discA > discB)
                }
                switch (a.trackNumber, b.trackNumber) {
                case let (tA?, tB?):
                    if tA != tB {
                        return ascending ? (tA < tB) : (tA > tB)
                    }
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                case (nil, nil):
                    break
                }
            case .dateAdded:
                if a.raw.dateAdded != b.raw.dateAdded {
                    return ascending ? (a.raw.dateAdded < b.raw.dateAdded) : (a.raw.dateAdded > b.raw.dateAdded)
                }
            case .recentlyPlayed:
                switch (a.raw.lastPlayedAt, b.raw.lastPlayedAt) {
                case let (dA?, dB?):
                    if dA != dB {
                        return ascending ? (dA < dB) : (dA > dB)
                    }
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                case (nil, nil):
                    break
                }
            case .duration:
                if a.duration != b.duration {
                    return ascending ? (a.duration < b.duration) : (a.duration > b.duration)
                }
            case .playCount:
                if a.raw.playCount != b.raw.playCount {
                    return ascending ? (a.raw.playCount < b.raw.playCount) : (a.raw.playCount > b.raw.playCount)
                }
            case .year:
                switch (a.year, b.year) {
                case let (yA?, yB?):
                    if yA != yB {
                        return ascending ? (yA < yB) : (yA > yB)
                    }
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                case (nil, nil):
                    break
                }
            }
            return Formatters.canonicalSortName(a.title)
                .localizedCaseInsensitiveCompare(Formatters.canonicalSortName(b.title)) == .orderedAscending
        }
    }
}

enum AlbumSortOrder: String, CaseIterable, Identifiable, Codable, Sendable {
    case title = "Album Name"
    case artist = "Artist"
    case year = "Year"
    case dateAdded = "Recently Added"

    var id: String { rawValue }

    var defaultAscending: Bool {
        switch self {
        case .title, .artist: return true
        case .year, .dateAdded: return false
        }
    }

    func directionLabel(ascending: Bool) -> String {
        switch self {
        case .title, .artist:
            return ascending ? "A–Z" : "Z–A"
        case .year, .dateAdded:
            return ascending ? "Oldest First" : "Newest First"
        }
    }

    func sort(_ albums: [AlbumRecord], ascending: Bool) -> [AlbumRecord] {
        albums.sorted { a, b in
            switch self {
            case .title:
                let cmp = a.sortTitle.localizedCaseInsensitiveCompare(b.sortTitle)
                if cmp != .orderedSame {
                    return ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
                }
            case .artist:
                let cmp = a.sortAlbumArtist.localizedCaseInsensitiveCompare(b.sortAlbumArtist)
                if cmp != .orderedSame {
                    return ascending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
                }
            case .year:
                switch (a.year, b.year) {
                case let (yA?, yB?):
                    if yA != yB {
                        return ascending ? (yA < yB) : (yA > yB)
                    }
                case (_?, nil):
                    return true
                case (nil, _?):
                    return false
                case (nil, nil):
                    break
                }
            case .dateAdded:
                if a.dateAdded != b.dateAdded {
                    return ascending ? (a.dateAdded < b.dateAdded) : (a.dateAdded > b.dateAdded)
                }
            }
            return a.sortTitle.localizedCaseInsensitiveCompare(b.sortTitle) == .orderedAscending
        }
    }
}

struct AuricTrackSortMenuButton: View {
    @Binding var sortOrder: TrackSortOrder
    @Binding var ascending: Bool

    var body: some View {
        Menu {
            Section("Sort By") {
                ForEach(TrackSortOrder.allCases) { order in
                    Button {
                        Haptics.selection()
                        if sortOrder == order {
                            ascending.toggle()
                        } else {
                            sortOrder = order
                            ascending = order.defaultAscending
                        }
                    } label: {
                        HStack {
                            Text(order.rawValue)
                            if sortOrder == order {
                                Image(systemName: ascending ? "chevron.up" : "chevron.down")
                            }
                        }
                    }
                }
            }

            Section("Order") {
                Button {
                    Haptics.selection()
                    ascending = true
                } label: {
                    HStack {
                        Text(sortOrder.directionLabel(ascending: true))
                        if ascending {
                            Image(systemName: "checkmark")
                        }
                    }
                }

                Button {
                    Haptics.selection()
                    ascending = false
                } label: {
                    HStack {
                        Text(sortOrder.directionLabel(ascending: false))
                        if !ascending {
                            Image(systemName: "checkmark")
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 13, weight: .semibold))
                Text(sortOrder.rawValue)
                    .font(.subheadline.weight(.medium))
            }
            .foregroundStyle(AuricTheme.appleMusicRed)
        }
        .accessibilityLabel("Sort by \(sortOrder.rawValue), \(sortOrder.directionLabel(ascending: ascending))")
    }
}

struct LibraryView: View {
    @Bindable var appState: AppState
    @State private var showEditCategoriesSheet = false

    private var recentColumns: [GridItem] {
        let count = appState.albumGridColumns.rawValue
        let spacing: CGFloat = count == 3 ? 12 : 14
        return Array(repeating: GridItem(.flexible(), spacing: spacing), count: count)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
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
                    .padding(.top, 2)

                    if appState.showRecentlyAddedInLibrary && !appState.recentlyAddedAlbums.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            AuricSectionHeader("Recently Added") {
                                RecentlyAddedBrowserView(appState: appState)
                            }
                            .padding(.horizontal, 20)

                            LazyVGrid(columns: recentColumns, spacing: 18) {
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
            .padding(.leading, 62)
    }

    private func categoryLink<Destination: View>(
        title: String,
        icon: String,
        @ViewBuilder destination: @escaping () -> Destination
    ) -> some View {
        NavigationLink(destination: destination) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 21, weight: .regular))
                    .foregroundStyle(AuricTheme.appleMusicRed)
                    .frame(width: 28, alignment: .center)

                Text(title)
                    .font(.system(size: 20, weight: .regular))
                    .foregroundStyle(.primary)

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 12.5)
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
            VStack(alignment: .leading, spacing: 5) {
                ArtworkImageView(artworkKey: album.artworkKey, cornerRadius: 10)
                    .frame(maxWidth: .infinity)
                    .aspectRatio(1, contentMode: .fit)

                VStack(alignment: .leading, spacing: 1.5) {
                    Text(album.title)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Text(album.albumArtist)
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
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

    private var columns: [GridItem] {
        let count = appState.albumGridColumns.rawValue
        let spacing: CGFloat = count == 3 ? 12 : 16
        return Array(repeating: GridItem(.flexible(), spacing: spacing), count: count)
    }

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
    @State private var filterText: String = ""

    private let alphabet = ["A","B","C","D","E","F","G","H","I","J","K","L","M","N","O","P","Q","R","S","T","U","V","W","X","Y","Z","#"]

    private var sortOrder: TrackSortOrder {
        appState.defaultTrackSortOrder
    }

    private var sortAscending: Bool {
        appState.defaultTrackSortAscending
    }

    private var usesAlphabeticalSections: Bool {
        sortOrder == .title || sortOrder == .artist || sortOrder == .album
    }

    private var orderedAlphabet: [String] {
        sortAscending ? alphabet : alphabet.reversed()
    }

    private var filteredTracks: [EffectiveTrack] {
        let trimmed = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = appState.tracks.filter { track in
            guard !trimmed.isEmpty else { return true }
            return track.title.localizedCaseInsensitiveContains(trimmed) ||
                track.artist.localizedCaseInsensitiveContains(trimmed) ||
                track.album.localizedCaseInsensitiveContains(trimmed)
        }
        return sortOrder.sort(base, ascending: sortAscending)
    }

    private func buildGroupedByLetter(from tracks: [EffectiveTrack]) -> [(letter: String, tracks: [EffectiveTrack])] {
        var map: [String: [EffectiveTrack]] = [:]
        for track in tracks {
            let keySource: String
            switch sortOrder {
            case .artist:
                keySource = Formatters.canonicalSortName(track.artist)
            case .album:
                keySource = Formatters.canonicalSortName(track.album)
            default:
                keySource = Formatters.canonicalSortName(track.title)
            }
            let letter = Formatters.indexLetter(for: keySource)
            map[letter, default: []].append(track)
        }
        return orderedAlphabet.compactMap { letter in
            guard let items = map[letter], !items.isEmpty else { return nil }
            return (letter: letter, tracks: items)
        }
    }

    var body: some View {
        let tracks = filteredTracks
        let groups = usesAlphabeticalSections ? buildGroupedByLetter(from: tracks) : []

        ScrollViewReader { proxy in
            ZStack(alignment: .trailing) {
                List {
                    if tracks.isEmpty {
                        ContentUnavailableView(
                            filterText.isEmpty ? "No Songs in Library" : "No Matching Songs",
                            systemImage: "music.note",
                            description: Text(filterText.isEmpty ? "Add a music folder or import audio files to get started." : "Try a different search term.")
                        )
                    } else {
                        Section {
                            VStack(spacing: 10) {
                                AuricPlayShuffleBar(
                                    onPlay: {
                                        if let first = tracks.first(where: { $0.isSupported }) {
                                            appState.audioEngine.play(track: first, inQueue: tracks)
                                        }
                                    },
                                    onShuffle: {
                                        appState.audioEngine.playShuffled(tracks: tracks)
                                    }
                                )

                                HStack {
                                    Text("\(tracks.count) \(tracks.count == 1 ? "Song" : "Songs")")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    Text("\(sortOrder.rawValue) · \(sortOrder.directionLabel(ascending: sortAscending))")
                                        .font(.caption.weight(.medium))
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 4)
                            .listRowSeparator(.hidden)
                        }

                        if usesAlphabeticalSections {
                            ForEach(groups, id: \.letter) { group in
                                Section(group.letter) {
                                    ForEach(group.tracks) { track in
                                        TrackRowView(track: track, appState: appState, queueContext: tracks)
                                            .padding(.trailing, 14)
                                    }
                                }
                                .id(group.letter)
                            }
                        } else {
                            ForEach(tracks) { track in
                                TrackRowView(track: track, appState: appState, queueContext: tracks)
                            }
                        }
                    }
                }
                .listStyle(.plain)

                if usesAlphabeticalSections && groups.count > 2 {
                    VStack(spacing: 2) {
                        ForEach(orderedAlphabet, id: \.self) { letter in
                            Button {
                                Haptics.selection()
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
                AuricTrackSortMenuButton(
                    sortOrder: $appState.defaultTrackSortOrder,
                    ascending: $appState.defaultTrackSortAscending
                )
            }
        }
    }
}

// MARK: - Albums, Artists, Genres, Folders, Favorites Browsers

struct AlbumsBrowserView: View {
    @Bindable var appState: AppState
    @State private var filterText: String = ""

    private var columns: [GridItem] {
        let count = appState.albumGridColumns.rawValue
        let spacing: CGFloat = count == 3 ? 12 : 16
        return Array(repeating: GridItem(.flexible(), spacing: spacing), count: count)
    }

    private var sortOrder: AlbumSortOrder {
        appState.defaultAlbumSortOrder
    }

    private var sortAscending: Bool {
        appState.defaultAlbumSortAscending
    }

    private var displayedAlbums: [AlbumRecord] {
        let trimmed = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = appState.albums.filter { album in
            guard !trimmed.isEmpty else { return true }
            return album.title.localizedCaseInsensitiveContains(trimmed) ||
                album.albumArtist.localizedCaseInsensitiveContains(trimmed)
        }
        return sortOrder.sort(base, ascending: sortAscending)
    }

    var body: some View {
        ScrollView {
            if displayedAlbums.isEmpty {
                ContentUnavailableView(
                    filterText.isEmpty ? "No Albums in Library" : "No Matching Albums",
                    systemImage: "square.stack",
                    description: Text(filterText.isEmpty ? "Add a music folder or import audio files to populate your albums." : "Try a different search term.")
                )
                .padding(.top, 56)
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("\(displayedAlbums.count) \(displayedAlbums.count == 1 ? "Album" : "Albums")")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(sortOrder.rawValue) · \(sortOrder.directionLabel(ascending: sortAscending))")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 6)

                    LazyVGrid(columns: columns, spacing: 22) {
                        ForEach(displayedAlbums) { album in
                            AlbumGridCardView(album: album, appState: appState)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
                .auricTabBottomClearance()
            }
        }
        .navigationTitle("Albums")
        .searchable(text: $filterText, prompt: "Find in Albums")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Section("Sort By") {
                        ForEach(AlbumSortOrder.allCases) { order in
                            Button {
                                Haptics.selection()
                                if appState.defaultAlbumSortOrder == order {
                                    appState.defaultAlbumSortAscending.toggle()
                                } else {
                                    appState.defaultAlbumSortOrder = order
                                    appState.defaultAlbumSortAscending = order.defaultAscending
                                }
                            } label: {
                                HStack {
                                    Text(order.rawValue)
                                    if appState.defaultAlbumSortOrder == order {
                                        Image(systemName: appState.defaultAlbumSortAscending ? "chevron.up" : "chevron.down")
                                    }
                                }
                            }
                        }
                    }

                    Section("Order") {
                        Button {
                            Haptics.selection()
                            appState.defaultAlbumSortAscending = true
                        } label: {
                            HStack {
                                Text(sortOrder.directionLabel(ascending: true))
                                if sortAscending {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }

                        Button {
                            Haptics.selection()
                            appState.defaultAlbumSortAscending = false
                        } label: {
                            HStack {
                                Text(sortOrder.directionLabel(ascending: false))
                                if !sortAscending {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }

                    Section("Grid Layout") {
                        ForEach(AlbumGridColumnCount.allCases) { colOpt in
                            Button {
                                Haptics.selection()
                                withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                                    appState.albumGridColumns = colOpt
                                }
                            } label: {
                                HStack {
                                    Label(colOpt.displayName, systemImage: colOpt.systemImage)
                                    if appState.albumGridColumns == colOpt {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.system(size: 13, weight: .semibold))
                        Text(sortOrder.rawValue)
                            .font(.subheadline.weight(.medium))
                    }
                    .foregroundStyle(AuricTheme.appleMusicRed)
                }
                .accessibilityLabel("Sort albums by \(sortOrder.rawValue)")
            }
        }
    }
}

struct ArtistsBrowserView: View {
    @Bindable var appState: AppState
    @State private var filterText: String = ""

    private let alphabet = ["A","B","C","D","E","F","G","H","I","J","K","L","M","N","O","P","Q","R","S","T","U","V","W","X","Y","Z","#"]

    private var sortOrder: ArtistSortOrder {
        appState.defaultArtistSortOrder
    }

    private var sortAscending: Bool {
        appState.defaultArtistSortAscending
    }

    private var latestDateAddedByArtist: [String: Date] {
        var result: [String: Date] = [:]
        for album in appState.albums {
            if let existing = result[album.albumArtist] {
                if album.dateAdded > existing {
                    result[album.albumArtist] = album.dateAdded
                }
            } else {
                result[album.albumArtist] = album.dateAdded
            }
        }
        return result
    }

    private var displayedArtists: [ArtistRecord] {
        let trimmed = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = appState.artists.filter { artist in
            guard !trimmed.isEmpty else { return true }
            return artist.name.localizedCaseInsensitiveContains(trimmed)
        }
        let dateMap = latestDateAddedByArtist
        return base.sorted { a, b in
            switch sortOrder {
            case .name:
                let cmp = a.sortName.localizedCaseInsensitiveCompare(b.sortName)
                if cmp != .orderedSame {
                    return sortAscending ? (cmp == .orderedAscending) : (cmp == .orderedDescending)
                }
            case .trackCount:
                if a.trackCount != b.trackCount {
                    return sortAscending ? (a.trackCount < b.trackCount) : (a.trackCount > b.trackCount)
                }
            case .dateAdded:
                let dA = dateMap[a.name] ?? .distantPast
                let dB = dateMap[b.name] ?? .distantPast
                if dA != dB {
                    return sortAscending ? (dA < dB) : (dA > dB)
                }
            }
            return a.sortName.localizedCaseInsensitiveCompare(b.sortName) == .orderedAscending
        }
    }

    private var orderedAlphabet: [String] {
        sortAscending ? alphabet : alphabet.reversed()
    }

    private var groupedByLetter: [(letter: String, artists: [ArtistRecord])] {
        var map: [String: [ArtistRecord]] = [:]
        for artist in displayedArtists {
            let letter = Formatters.indexLetter(for: artist.sortName)
            map[letter, default: []].append(artist)
        }
        return orderedAlphabet.compactMap { letter in
            guard let items = map[letter], !items.isEmpty else { return nil }
            return (letter: letter, artists: items)
        }
    }

    var body: some View {
        ScrollViewReader { proxy in
            ZStack(alignment: .trailing) {
                List {
                    if displayedArtists.isEmpty {
                        ContentUnavailableView(
                            filterText.isEmpty ? "No Artists in Library" : "No Matching Artists",
                            systemImage: "music.mic",
                            description: Text(filterText.isEmpty ? "Add a music folder or import audio files to browse artists." : "Try a different search term.")
                        )
                    } else {
                        Section {
                            HStack {
                                Text("\(displayedArtists.count) \(displayedArtists.count == 1 ? "Artist" : "Artists")")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("\(sortOrder.rawValue) · \(sortOrder.directionLabel(ascending: sortAscending))")
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)
                            }
                            .listRowSeparator(.hidden)
                        }

                        if sortOrder == .name {
                            ForEach(groupedByLetter, id: \.letter) { group in
                                Section(group.letter) {
                                    ForEach(group.artists) { artist in
                                        artistRow(artist)
                                            .padding(.trailing, 14)
                                    }
                                }
                                .id(group.letter)
                            }
                        } else {
                            ForEach(displayedArtists) { artist in
                                artistRow(artist)
                            }
                        }
                    }
                }
                .listStyle(.plain)

                if sortOrder == .name && groupedByLetter.count > 2 {
                    VStack(spacing: 2) {
                        ForEach(orderedAlphabet, id: \.self) { letter in
                            Button {
                                Haptics.selection()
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
        .navigationTitle("Artists")
        .searchable(text: $filterText, prompt: "Find in Artists")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Section("Sort By") {
                        ForEach(ArtistSortOrder.allCases) { order in
                            Button {
                                Haptics.selection()
                                if appState.defaultArtistSortOrder == order {
                                    appState.defaultArtistSortAscending.toggle()
                                } else {
                                    appState.defaultArtistSortOrder = order
                                    appState.defaultArtistSortAscending = order.defaultAscending
                                }
                            } label: {
                                HStack {
                                    Text(order.rawValue)
                                    if appState.defaultArtistSortOrder == order {
                                        Image(systemName: appState.defaultArtistSortAscending ? "chevron.up" : "chevron.down")
                                    }
                                }
                            }
                        }
                    }

                    Section("Order") {
                        Button {
                            Haptics.selection()
                            appState.defaultArtistSortAscending = true
                        } label: {
                            HStack {
                                Text(sortOrder.directionLabel(ascending: true))
                                if sortAscending {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }

                        Button {
                            Haptics.selection()
                            appState.defaultArtistSortAscending = false
                        } label: {
                            HStack {
                                Text(sortOrder.directionLabel(ascending: false))
                                if !sortAscending {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.system(size: 13, weight: .semibold))
                        Text(sortOrder.rawValue)
                            .font(.subheadline.weight(.medium))
                    }
                    .foregroundStyle(AuricTheme.appleMusicRed)
                }
                .accessibilityLabel("Sort artists by \(sortOrder.rawValue)")
            }
        }
        .task {
            if appState.onlineArtistInfoEnabled {
                appState.resolveMissingArtistProfilesInBackground()
            }
        }
    }

    private func artistRow(_ artist: ArtistRecord) -> some View {
        let profile = appState.artistProfile(for: artist.name)
        let artworkKey = profile?.portraitArtworkKey ?? artist.representativeArtworkKey

        return NavigationLink {
            ArtistDetailView(artist: artist, appState: appState)
        } label: {
            HStack(spacing: 14) {
                ArtworkImageView(artworkKey: artworkKey, cornerRadius: 24)
                    .frame(width: 48, height: 48)
                VStack(alignment: .leading, spacing: 2) {
                    Text(artist.name)
                        .font(.body.weight(.medium))
                    Text("\(artist.albumCount) \(artist.albumCount == 1 ? "album" : "albums") · \(artist.trackCount) \(artist.trackCount == 1 ? "song" : "songs")")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 2)
        }
        .contextMenu {
            let artistTracks = appState.tracks.filter { $0.artist == artist.name || $0.albumArtist == artist.name }
            if let first = artistTracks.first(where: { $0.isSupported }) {
                Button {
                    Haptics.mediumImpact()
                    appState.audioEngine.play(track: first, inQueue: artistTracks)
                } label: {
                    Label("Play", systemImage: "play.fill")
                }

                Button {
                    Haptics.mediumImpact()
                    appState.audioEngine.playShuffled(tracks: artistTracks)
                } label: {
                    Label("Shuffle", systemImage: "shuffle")
                }
            }
        }
    }
}

enum GenreSortOrder: String, CaseIterable, Identifiable {
    case name = "Genre Name"
    case trackCount = "Number of Songs"
    case albumCount = "Number of Albums"

    var id: String { rawValue }

    var defaultAscending: Bool {
        switch self {
        case .name: return true
        case .trackCount, .albumCount: return false
        }
    }

    func directionLabel(ascending: Bool) -> String {
        switch self {
        case .name:
            return ascending ? "A to Z" : "Z to A"
        case .trackCount:
            return ascending ? "Fewest First" : "Most Songs First"
        case .albumCount:
            return ascending ? "Fewest First" : "Most Albums First"
        }
    }
}

struct GenresBrowserView: View {
    @Bindable var appState: AppState
    @State private var filterText: String = ""
    @State private var sortOrder: GenreSortOrder = .name
    @State private var sortAscending: Bool = true

    private var displayedGenres: [GenreSummary] {
        let trimmed = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = trimmed.isEmpty
            ? appState.genres
            : appState.genres.filter { $0.name.localizedCaseInsensitiveContains(trimmed) }

        return base.sorted { lhs, rhs in
            let asc: Bool
            switch sortOrder {
            case .name:
                asc = lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            case .trackCount:
                if lhs.trackCount == rhs.trackCount {
                    asc = lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
                } else {
                    asc = lhs.trackCount < rhs.trackCount
                }
            case .albumCount:
                if lhs.albumCount == rhs.albumCount {
                    asc = lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
                } else {
                    asc = lhs.albumCount < rhs.albumCount
                }
            }
            return sortAscending ? asc : !asc
        }
    }

    var body: some View {
        List {
            if displayedGenres.isEmpty {
                ContentUnavailableView(
                    filterText.isEmpty ? "No Genres Found" : "No Matching Genres",
                    systemImage: "guitars",
                    description: Text(filterText.isEmpty ? "Genres extracted from your local audio tags will appear here." : "Try a different search term.")
                )
            } else {
                Section {
                    HStack {
                        Text("\(displayedGenres.count) \(displayedGenres.count == 1 ? "Genre" : "Genres")")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("\(sortOrder.rawValue) · \(sortOrder.directionLabel(ascending: sortAscending))")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                    .listRowSeparator(.hidden)
                }

                ForEach(displayedGenres) { genre in
                    NavigationLink {
                        GenreDetailView(genre: genre, appState: appState)
                    } label: {
                        HStack(spacing: 14) {
                            ArtworkImageView(artworkKey: genre.representativeArtworkKey, cornerRadius: 8)
                                .frame(width: 46, height: 46)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(genre.name)
                                    .font(.body.weight(.medium))
                                Text("\(genre.albumCount) \(genre.albumCount == 1 ? "album" : "albums") · \(genre.trackCount) \(genre.trackCount == 1 ? "song" : "songs")")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle("Genres")
        .searchable(text: $filterText, prompt: "Find in Genres")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Section("Sort By") {
                        ForEach(GenreSortOrder.allCases) { order in
                            Button {
                                Haptics.selection()
                                if sortOrder == order {
                                    sortAscending.toggle()
                                } else {
                                    sortOrder = order
                                    sortAscending = order.defaultAscending
                                }
                            } label: {
                                HStack {
                                    Text(order.rawValue)
                                    if sortOrder == order {
                                        Image(systemName: sortAscending ? "chevron.up" : "chevron.down")
                                    }
                                }
                            }
                        }
                    }

                    Section("Order") {
                        Button {
                            Haptics.selection()
                            sortAscending = true
                        } label: {
                            HStack {
                                Text(sortOrder.directionLabel(ascending: true))
                                if sortAscending {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }

                        Button {
                            Haptics.selection()
                            sortAscending = false
                        } label: {
                            HStack {
                                Text(sortOrder.directionLabel(ascending: false))
                                if !sortAscending {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.system(size: 13, weight: .semibold))
                        Text(sortOrder.rawValue)
                            .font(.subheadline.weight(.medium))
                    }
                    .foregroundStyle(AuricTheme.appleMusicRed)
                }
            }
        }
    }
}

struct GenreDetailView: View {
    let genre: GenreSummary
    @Bindable var appState: AppState
    @State private var sortOrder: TrackSortOrder = .title
    @State private var sortAscending: Bool = true
    @State private var filterText: String = ""

    private var genreTracks: [EffectiveTrack] {
        let base = appState.tracks.filter {
            let g = ($0.genre ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let label = g.isEmpty ? "Unspecified Genre" : g
            return label == genre.name
        }
        let trimmed = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        let searched = trimmed.isEmpty ? base : base.filter {
            $0.title.localizedCaseInsensitiveContains(trimmed) ||
            $0.artist.localizedCaseInsensitiveContains(trimmed) ||
            $0.album.localizedCaseInsensitiveContains(trimmed)
        }
        return sortOrder.sort(searched, ascending: sortAscending)
    }

    var body: some View {
        let tracks = genreTracks
        List {
            if !tracks.isEmpty {
                Section {
                    AuricPlayShuffleBar(
                        onPlay: {
                            if let first = tracks.first(where: { $0.isSupported }) {
                                appState.audioEngine.play(track: first, inQueue: tracks)
                            }
                        },
                        onShuffle: {
                            appState.audioEngine.playShuffled(tracks: tracks)
                        }
                    )
                    .padding(.vertical, 4)
                    .listRowSeparator(.hidden)
                }
            }

            ForEach(tracks) { track in
                TrackRowView(track: track, appState: appState, queueContext: tracks)
            }
        }
        .listStyle(.plain)
        .navigationTitle(genre.name)
        .searchable(text: $filterText, prompt: "Find in \(genre.name)")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                AuricTrackSortMenuButton(sortOrder: $sortOrder, ascending: $sortAscending)
            }
        }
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
                        FolderDetailView(folder: folder, appState: appState)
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

struct FolderDetailView: View {
    let folder: LibraryFolderRecord
    @Bindable var appState: AppState
    @State private var sortOrder: TrackSortOrder = .title
    @State private var sortAscending: Bool = true
    @State private var filterText: String = ""

    private var folderTracks: [EffectiveTrack] {
        let base = appState.tracks.filter { $0.raw.folderId == folder.id }
        let trimmed = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        let searched = trimmed.isEmpty ? base : base.filter {
            $0.title.localizedCaseInsensitiveContains(trimmed) ||
            $0.artist.localizedCaseInsensitiveContains(trimmed) ||
            $0.album.localizedCaseInsensitiveContains(trimmed)
        }
        return sortOrder.sort(searched, ascending: sortAscending)
    }

    var body: some View {
        List {
            if folderTracks.isEmpty {
                ContentUnavailableView(
                    filterText.isEmpty ? "No Songs in Folder" : "No Matching Songs",
                    systemImage: "folder",
                    description: Text(filterText.isEmpty ? "Add audio files to this folder and rescan your library." : "Try a different search term.")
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
        .searchable(text: $filterText, prompt: "Find in \(folder.displayName)")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                AuricTrackSortMenuButton(sortOrder: $sortOrder, ascending: $sortAscending)
            }
        }
    }
}

struct FavoritesBrowserView: View {
    @Bindable var appState: AppState
    @State private var filterText: String = ""

    private var sortedFavorites: [EffectiveTrack] {
        let trimmed = filterText.trimmingCharacters(in: .whitespacesAndNewlines)
        let base = appState.favoriteTracks.filter { track in
            guard !trimmed.isEmpty else { return true }
            return track.title.localizedCaseInsensitiveContains(trimmed) ||
                track.artist.localizedCaseInsensitiveContains(trimmed) ||
                track.album.localizedCaseInsensitiveContains(trimmed)
        }
        return appState.favoriteTrackSortOrder.sort(base, ascending: appState.favoriteTrackSortAscending)
    }

    var body: some View {
        List {
            if sortedFavorites.isEmpty {
                ContentUnavailableView(
                    filterText.isEmpty ? "No Favorites Yet" : "No Matching Favorites",
                    systemImage: "star",
                    description: Text(filterText.isEmpty ? "Favorite a song in Now Playing or from any song's menu." : "Try a different search term.")
                )
            } else {
                Section {
                    VStack(spacing: 10) {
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

                        HStack {
                            Text("\(sortedFavorites.count) \(sortedFavorites.count == 1 ? "Song" : "Songs")")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(appState.favoriteTrackSortOrder.rawValue) · \(appState.favoriteTrackSortOrder.directionLabel(ascending: appState.favoriteTrackSortAscending))")
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.secondary)
                        }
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
        .searchable(text: $filterText, prompt: "Find in Favorites")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                AuricTrackSortMenuButton(
                    sortOrder: $appState.favoriteTrackSortOrder,
                    ascending: $appState.favoriteTrackSortAscending
                )
            }
        }
    }
}

// MARK: - Album Detail View (Apple Music Editorial Layout + Full-Bleed Ambient Glow)

struct AlbumDetailView: View {
    let album: AlbumRecord
    @Bindable var appState: AppState
    @State private var fallbackAlbumTracks: [EffectiveTrack] = []
    @State private var palette: ArtworkPalette = .defaultAuric
    @State private var sortOrder: TrackSortOrder = .trackNumber
    @State private var sortAscending: Bool = true

    private var albumTracks: [EffectiveTrack] {
        let liveMatches = appState.tracks.filter { track in
            if let albumId = album.id, track.raw.albumId == albumId {
                return true
            }
            return track.album == album.title && track.albumArtist == album.albumArtist
        }
        let base = liveMatches.isEmpty ? fallbackAlbumTracks : liveMatches
        return sortOrder.sort(base, ascending: sortAscending)
    }

    var body: some View {
        let tracks = albumTracks
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 16) {
                    MotionArtworkView(
                        artworkKey: album.artworkKey,
                        audioFileURL: tracks.first.flatMap { appState.bookmarkManager.resolveTrackURL(for: $0.raw) },
                        albumTitle: album.title,
                        albumFolderPath: album.folderPath,
                        artistName: album.albumArtist,
                        trackTitle: tracks.first?.title,
                        cornerRadius: 12,
                        showShadow: true,
                        isPlaying: true,
                        scalesWhenPaused: false
                    )
                    .frame(width: 248, height: 248)
                    .padding(.top, 8)

                    VStack(spacing: 4) {
                        Text(album.title)
                            .font(.system(size: 22, weight: .bold))
                            .tracking(-0.3)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 24)

                        if let matchedArtist = appState.artists.first(where: { $0.name == album.albumArtist }) {
                            NavigationLink {
                                ArtistDetailView(artist: matchedArtist, appState: appState)
                            } label: {
                                Text(album.albumArtist)
                                    .font(.system(size: 19, weight: .regular))
                                    .foregroundStyle(AuricTheme.appleMusicRed)
                            }
                            .buttonStyle(.plain)
                        } else {
                            Text(album.albumArtist)
                                .font(.system(size: 19, weight: .regular))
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
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                            }
                        }
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
                    }

                    AuricAppleMusicActionCluster(
                        onPlay: {
                            if let first = tracks.first(where: { $0.isSupported }) {
                                appState.audioEngine.play(track: first, inQueue: tracks)
                            }
                        },
                        onShuffle: {
                            appState.audioEngine.playShuffled(tracks: tracks)
                        },
                        isOnDarkTintedSurface: false
                    )
                    .padding(.top, 2)
                }

                Divider()
                    .padding(.horizontal, 20)

                VStack(spacing: 0) {
                    ForEach(Array(tracks.enumerated()), id: \.element.id) { idx, track in
                        TrackRowView(
                            track: track,
                            appState: appState,
                            queueContext: tracks,
                            albumTrackNumber: track.trackNumber ?? (idx + 1)
                        )
                        .padding(.horizontal, 20)

                        if idx + 1 < tracks.count {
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
                    Text("\(tracks.count) \(tracks.count == 1 ? "song" : "songs"), \(Formatters.formatDuration(album.totalDuration))")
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
                    ArtworkImageView(
                        artworkKey: key,
                        cornerRadius: 0,
                        showPlaceholderIcon: false,
                        showBorder: false
                    )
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
            ToolbarItemGroup(placement: .topBarTrailing) {
                AuricTrackSortMenuButton(sortOrder: $sortOrder, ascending: $sortAscending)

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

                        Button {
                            for track in albumTracks where track.isSupported {
                                appState.audioEngine.addToQueue(track)
                            }
                        } label: {
                            Label("Add to Queue", systemImage: "text.line.last.and.arrowtriangle.forward")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .fontWeight(.semibold)
                }
            }
        }
        .onAppear {
            appState.activeContextualAlbum = album
        }
        .onDisappear {
            if appState.activeContextualAlbum?.id == album.id {
                appState.activeContextualAlbum = nil
            }
        }
        .userActivity(AuricUserActivityType.viewingAlbum) { activity in
            activity.title = "\(album.title) — \(album.albumArtist)"
            activity.isEligibleForSearch = true
            activity.isEligibleForPrediction = true
            activity.userInfo = [
                "albumId": album.id ?? 0,
                "albumTitle": album.title,
                "albumArtist": album.albumArtist
            ]
        }
        .task {
            if let albumId = album.id {
                fallbackAlbumTracks = (try? AppDatabase.shared.fetchTracks(forAlbumId: albumId)) ?? []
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
    var onDarkTintedSurface: Bool = false
    var showLeadingFavoriteStar: Bool = false
    var onRemoveFromPlaylist: (() -> Void)? = nil

    @Environment(\.editMode) private var editMode
    @State private var showInfoSheet = false
    @State private var showAddToPlaylistSheet = false
    @State private var showDeleteConfirmation = false
    @State private var showRelinkFileImporter = false
    @State private var navigateToAlbum: AlbumRecord?
    @State private var navigateToArtist: ArtistRecord?

    private var isEditingList: Bool {
        editMode?.wrappedValue.isEditing == true
    }

    private var isCurrentTrack: Bool {
        appState.audioEngine.currentTrack?.id == track.id
    }

    private var isStoredInAppDocuments: Bool {
        appState.isTrackStoredInAppDocuments(track)
    }

    private var titleForeground: Color {
        if isCurrentTrack {
            return onDarkTintedSurface ? .white : AuricTheme.appleMusicRed
        }
        if track.isSupported && track.isAvailable {
            return onDarkTintedSurface ? .white : .primary
        }
        return onDarkTintedSurface ? .white.opacity(0.45) : .secondary
    }

    private var subtitleForeground: Color {
        onDarkTintedSurface ? .white.opacity(0.65) : .secondary
    }

    var body: some View {
        HStack(spacing: 8) {
            Button {
                guard !isEditingList else { return }
                if !track.isAvailable {
                    Haptics.selection()
                    showRelinkFileImporter = true
                    return
                }
                Haptics.lightImpact()
                appState.audioEngine.play(track: track, inQueue: queueContext)
            } label: {
                HStack(spacing: 11) {
                    if showLeadingFavoriteStar {
                        Image(systemName: "star.fill")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(onDarkTintedSurface ? Color.white.opacity(0.90) : AuricTheme.appleMusicRed)
                            .opacity(track.isFavorite ? 1.0 : 0.0)
                            .frame(width: 10, alignment: .center)
                    }

                    if let trackNum = albumTrackNumber {
                        if isCurrentTrack {
                            AnimatedEqualizerBars(
                                isPlaying: appState.audioEngine.isPlaying,
                                color: onDarkTintedSurface ? .white : AuricTheme.appleMusicRed,
                                barWidth: 2.5,
                                maxHeight: 13
                            )
                            .frame(width: 24, alignment: .center)
                        } else {
                            Text("\(trackNum)")
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(subtitleForeground)
                                .frame(width: 24, alignment: .center)
                        }
                    } else {
                        ZStack {
                            ArtworkImageView(artworkKey: track.artworkKey, cornerRadius: 7)
                                .frame(width: 48, height: 48)
                                .opacity((track.isSupported && track.isAvailable) ? 1.0 : 0.45)

                            if !track.isAvailable {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color.black.opacity(0.45))
                                    .frame(width: 48, height: 48)
                                Image(systemName: "exclamationmark.arrow.triangle.2.circlepath")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white.opacity(0.9))
                            } else if isCurrentTrack {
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
                                .font(.system(size: 16, weight: isCurrentTrack ? .semibold : .medium))
                                .foregroundStyle(titleForeground)
                                .lineLimit(1)

                            if !showLeadingFavoriteStar && track.isFavorite {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 9.5))
                                    .foregroundStyle(onDarkTintedSurface ? Color.white.opacity(0.88) : AuricTheme.appleMusicRed)
                            }
                        }

                        if !track.isAvailable {
                            Text("File Moved · Reimport or Tap to Locate")
                                .font(.caption)
                                .foregroundStyle(.orange)
                                .lineLimit(1)
                        } else if albumTrackNumber == nil {
                            HStack(spacing: 5) {
                                Text(track.artist)
                                    .font(.system(size: 14, weight: .regular))
                                    .foregroundStyle(subtitleForeground)
                                    .lineLimit(1)

                                if appState.showTrackQualityInLists && (track.isHiRes || track.isLossless) {
                                    Text(track.isHiRes ? "Hi-Res" : "Lossless")
                                        .font(.system(size: 9, weight: .semibold))
                                        .foregroundStyle(track.isHiRes ? AuricTheme.hiResGold : subtitleForeground)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1.5)
                                        .background(
                                            (onDarkTintedSurface ? Color.white.opacity(0.14) : Color.secondary.opacity(0.14)),
                                            in: RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        )
                                }
                            }
                        }
                    }

                    Spacer(minLength: 4)
                }
                .padding(.vertical, albumTrackNumber != nil ? 11 : 5)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!track.isSupported || isEditingList)

            if !isEditingList {
                Menu {
                    trackMenuActions
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(onDarkTintedSurface ? Color.white.opacity(0.75) : Color.secondary)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("More options for \(track.title)")
            }
        }
        .contextMenu {
            trackMenuActions
        }
        .swipeActions(edge: .leading, allowsFullSwipe: true) {
            if track.isSupported && track.isAvailable {
                Button {
                    Haptics.selection()
                    appState.audioEngine.playNext(track)
                } label: {
                    Label("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward")
                }
                .tint(AuricTheme.appleMusicRed)

                Button {
                    Haptics.selection()
                    appState.audioEngine.addToQueue(track)
                } label: {
                    Label("Add to Queue", systemImage: "text.line.last.and.arrowtriangle.forward")
                }
                .tint(.indigo)
            }
        }
        .fileImporter(
            isPresented: $showRelinkFileImporter,
            allowedContentTypes: [.audio],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            appState.relinkMissingTrack(track, toFileURL: url)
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
        if !track.isAvailable {
            Button {
                showRelinkFileImporter = true
            } label: {
                Label("Locate Audio File...", systemImage: "link.badge.plus")
            }
            Divider()
        }

        if track.isSupported && track.isAvailable {
            Button {
                appState.audioEngine.playNext(track)
            } label: {
                Label("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward")
            }

            Button {
                appState.audioEngine.addToQueue(track)
            } label: {
                Label("Add to Queue", systemImage: "text.line.last.and.arrowtriangle.forward")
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
