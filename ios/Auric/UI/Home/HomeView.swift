import SwiftUI
import UniformTypeIdentifiers

struct HomeView: View {
    @Bindable var appState: AppState
    @Binding var showSettings: Bool
    @State private var showFolderPicker = false
    @State private var showAudioFilePicker = false
    @State private var showHomeCustomizationSheet = false

    init(appState: AppState, showSettings: Binding<Bool> = .constant(false)) {
        self.appState = appState
        self._showSettings = showSettings
    }

    private struct LibraryMix: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let colors: [Color]
        let tracks: [EffectiveTrack]
        let playlistId: Int64?
    }

    private struct OfflineQuickCollection: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let colors: [Color]
        let symbolName: String
        let tracks: [EffectiveTrack]
    }

    private var recentlyPlayedAlbums: [AlbumRecord] {
        var picks: [AlbumRecord] = []
        var seen = Set<Int64>()
        for track in appState.recentlyPlayedTracks {
            if let albumId = track.raw.albumId,
               !seen.contains(albumId),
               let album = appState.albums.first(where: { $0.id == albumId }) {
                seen.insert(albumId)
                picks.append(album)
            }
            if picks.count >= 12 { break }
        }
        return picks
    }

    private var libraryMixes: [LibraryMix] {
        var mixes: [LibraryMix] = []
        let supported = appState.tracks.filter { $0.isSupported }
        guard !supported.isEmpty else { return [] }

        // 1. Heavy Rotation (most played & recently played offline tracks)
        let heavyTracks: [EffectiveTrack] = {
            let sorted = supported.sorted { $0.raw.playCount > $1.raw.playCount }
            var combined: [EffectiveTrack] = []
            var seen = Set<Int64>()
            for t in (appState.recentlyPlayedTracks + sorted) where seen.insert(t.id).inserted {
                combined.append(t)
                if combined.count >= 25 { break }
            }
            return combined
        }()
        mixes.append(
            LibraryMix(
                id: "heavy_rotation",
                title: "Heavy\nRotation",
                subtitle: artistSummary(for: heavyTracks, fallback: "Your most played songs in one offline mix."),
                colors: [
                    Color(red: 0.96, green: 0.68, blue: 0.14),
                    Color(red: 0.88, green: 0.42, blue: 0.12),
                    Color(red: 0.64, green: 0.22, blue: 0.08)
                ],
                tracks: heavyTracks,
                playlistId: nil
            )
        )

        // 2. Favorites Mix
        let favTracks = appState.favoriteTracks.isEmpty ? Array(supported.prefix(25)) : appState.favoriteTracks
        mixes.append(
            LibraryMix(
                id: "favorites_mix",
                title: "Favorites\nMix",
                subtitle: artistSummary(for: favTracks, fallback: "Starred songs from your offline collection."),
                colors: [
                    Color(red: 0.14, green: 0.24, blue: 0.88),
                    Color(red: 0.22, green: 0.56, blue: 0.94),
                    Color(red: 0.34, green: 0.78, blue: 0.92)
                ],
                tracks: favTracks,
                playlistId: nil
            )
        )

        // 3. User Playlists styled as tall editorial posters
        let posterPalettes: [[Color]] = [
            [Color(red: 0.86, green: 0.14, blue: 0.42), Color(red: 0.56, green: 0.10, blue: 0.48), Color(red: 0.24, green: 0.08, blue: 0.36)],
            [Color(red: 0.08, green: 0.56, blue: 0.48), Color(red: 0.08, green: 0.36, blue: 0.44), Color(red: 0.06, green: 0.18, blue: 0.28)],
            [Color(red: 0.44, green: 0.22, blue: 0.86), Color(red: 0.24, green: 0.12, blue: 0.56), Color(red: 0.12, green: 0.08, blue: 0.30)]
        ]
        for (idx, pl) in appState.playlists.prefix(4).enumerated() where !pl.tracks.isEmpty {
            mixes.append(
                LibraryMix(
                    id: "playlist_\(pl.id)",
                    title: pl.playlist.name,
                    subtitle: artistSummary(for: pl.tracks, fallback: "\(pl.tracks.count) songs"),
                    colors: posterPalettes[idx % posterPalettes.count],
                    tracks: pl.tracks,
                    playlistId: pl.id
                )
            )
        }

        // 4. Lossless Collection (if library has lossless tracks)
        let losslessTracks = supported.filter { $0.isLossless }
        if !losslessTracks.isEmpty {
            mixes.append(
                LibraryMix(
                    id: "lossless_mix",
                    title: "Lossless\nCollection",
                    subtitle: artistSummary(for: losslessTracks, fallback: "Bit-perfect lossless tracks on your device."),
                    colors: [
                        Color(red: 0.12, green: 0.58, blue: 0.50),
                        Color(red: 0.08, green: 0.34, blue: 0.42),
                        Color(red: 0.06, green: 0.16, blue: 0.24)
                    ],
                    tracks: Array(losslessTracks.prefix(30)),
                    playlistId: nil
                )
            )
        }

        return mixes
    }

    private var offlineQuickCollections: [OfflineQuickCollection] {
        let supported = appState.tracks.filter { $0.isSupported }
        guard !supported.isEmpty else { return [] }

        var collections: [OfflineQuickCollection] = [
            OfflineQuickCollection(
                id: "library_shuffle",
                title: "Library Shuffle",
                subtitle: "\(supported.count) Songs",
                colors: [
                    Color(red: 0.98, green: 0.26, blue: 0.34),
                    Color(red: 0.92, green: 0.12, blue: 0.42),
                    Color(red: 0.56, green: 0.06, blue: 0.24)
                ],
                symbolName: "shuffle",
                tracks: supported
            ),
            OfflineQuickCollection(
                id: "recently_added_mix",
                title: "Recently Added",
                subtitle: "Latest Imports",
                colors: [
                    Color(red: 0.24, green: 0.26, blue: 0.88),
                    Color(red: 0.12, green: 0.54, blue: 0.86),
                    Color(red: 0.10, green: 0.72, blue: 0.70)
                ],
                symbolName: "clock.arrow.circlepath",
                tracks: Array(appState.recentlyAddedTracks.filter { $0.isSupported }.prefix(40))
            )
        ]

        let lossless = supported.filter { $0.isLossless }
        if !lossless.isEmpty {
            collections.append(
                OfflineQuickCollection(
                    id: "lossless_audio",
                    title: "Lossless Audio",
                    subtitle: "\(lossless.count) Tracks",
                    colors: [
                        Color(red: 0.92, green: 0.48, blue: 0.16),
                        Color(red: 0.82, green: 0.22, blue: 0.28),
                        Color(red: 0.46, green: 0.10, blue: 0.20)
                    ],
                    symbolName: "waveform",
                    tracks: lossless
                )
            )
        }

        let unplayed = supported.filter { $0.raw.playCount == 0 }
        if !unplayed.isEmpty {
            collections.append(
                OfflineQuickCollection(
                    id: "unplayed_gems",
                    title: "Unplayed Tracks",
                    subtitle: "\(unplayed.count) Songs",
                    colors: [
                        Color(red: 0.46, green: 0.20, blue: 0.82),
                        Color(red: 0.22, green: 0.14, blue: 0.58),
                        Color(red: 0.10, green: 0.08, blue: 0.30)
                    ],
                    symbolName: "sparkles",
                    tracks: unplayed
                )
            )
        }

        return collections
    }

    private func artistSummary(for tracks: [EffectiveTrack], fallback: String) -> String {
        var unique: [String] = []
        var seen = Set<String>()
        for track in tracks {
            let name = track.artist.trimmingCharacters(in: .whitespacesAndNewlines)
            if !name.isEmpty, !seen.contains(name) {
                seen.insert(name)
                unique.append(name)
            }
            if unique.count >= 6 { break }
        }
        guard !unique.isEmpty else { return fallback }
        if unique.count >= 5 {
            return unique.prefix(5).joined(separator: ", ") + ", and more"
        }
        return unique.joined(separator: ", ")
    }

    private func isSectionNonEmpty(_ section: HomeScreenSection) -> Bool {
        switch section {
        case .recentlyPlayed:
            return !recentlyPlayedAlbums.isEmpty
        case .recentlyAdded:
            return !appState.recentlyAddedAlbums.isEmpty
        case .fromYourLibrary:
            return !libraryMixes.isEmpty
        case .quickPlay:
            return !offlineQuickCollections.isEmpty
        case .playlists:
            return !appState.playlists.isEmpty
        case .albums:
            return !appState.albums.isEmpty
        case .artists:
            return !appState.artists.isEmpty
        case .favorites:
            return !appState.favoriteTracks.isEmpty
        }
    }

    private var activeRenderableSections: [HomeScreenSection] {
        appState.visibleHomeSections.filter { isSectionNonEmpty($0) }
    }

    var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 30) {
                    if appState.tracks.isEmpty {
                        welcomeEmptyState
                    } else if activeRenderableSections.isEmpty {
                        allSectionsHiddenState
                    } else {
                        ForEach(activeRenderableSections) { section in
                            sectionView(for: section)
                        }
                    }
                }
                .padding(.top, 6)
                .auricTabBottomClearance()
            }
            .refreshable {
                await appState.rescanAllFoldersAsync()
            }
            .navigationTitle("Home")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showHomeCustomizationSheet = true
                        } label: {
                            Label("Customize Home Screen...", systemImage: "slider.horizontal.3")
                        }

                        Divider()

                        Button {
                            showFolderPicker = true
                        } label: {
                            Label("Add Music Folder...", systemImage: "folder.badge.plus")
                        }

                        Button {
                            showAudioFilePicker = true
                        } label: {
                            Label("Import Audio Files...", systemImage: "square.and.arrow.down")
                        }

                        Button {
                            appState.rescanAllFolders()
                        } label: {
                            Label("Rescan Library", systemImage: "arrow.clockwise")
                        }

                        Divider()

                        Button {
                            showSettings = true
                        } label: {
                            Label("Settings", systemImage: "gearshape")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.system(size: 21, weight: .regular))
                            .foregroundStyle(AuricTheme.appleMusicRed)
                    }
                    .accessibilityLabel("Home Options and Settings")
                }
            }
            .sheet(isPresented: $showFolderPicker) {
                FolderDocumentPicker { url in
                    appState.addExternalFolderAndScan(url: url)
                }
            }
            .sheet(isPresented: $showHomeCustomizationSheet) {
                NavigationStack {
                    HomeCustomizationSettingsView(appState: appState)
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Done") { showHomeCustomizationSheet = false }
                                    .fontWeight(.semibold)
                            }
                        }
                }
                .auricSheetPresentation()
            }
            .fileImporter(
                isPresented: $showAudioFilePicker,
                allowedContentTypes: [.audio],
                allowsMultipleSelection: true
            ) { result in
                if case .success(let urls) = result {
                    appState.importAudioFiles(urls: urls)
                }
            }
        }
    }

    @ViewBuilder
    private func sectionView(for section: HomeScreenSection) -> some View {
        switch section {
        case .recentlyPlayed:
            recentlyPlayedShelf
        case .recentlyAdded:
            recentlyAddedShelf
        case .fromYourLibrary:
            libraryMixesSection
        case .quickPlay:
            quickPlayCollectionsSection
        case .playlists:
            playlistsShelf
        case .albums:
            featuredLibraryAlbumsSection
        case .artists:
            artistsShelf
        case .favorites:
            favoritesShelf
        }
    }

    // MARK: - 1. Recently Played Shelf

    private var recentlyPlayedShelf: some View {
        VStack(alignment: .leading, spacing: 12) {
            AuricSectionHeader("Recently Played") {
                RecentlyPlayedBrowserView(appState: appState)
            }
            .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 14) {
                    ForEach(recentlyPlayedAlbums) { album in
                        NavigationLink {
                            AlbumDetailView(album: album, appState: appState)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                ArtworkImageView(artworkKey: album.artworkKey, cornerRadius: 12)
                                    .frame(width: 156, height: 156)
                                    .shadow(color: .black.opacity(0.14), radius: 8, x: 0, y: 4)

                                Text(album.title)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                Text(album.albumArtist)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(width: 156, alignment: .leading)
                        }
                        .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.96))
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 20)
            }
            .scrollTargetBehavior(.viewAligned)
        }
    }

    // MARK: - 2. Recently Added Shelf

    private var recentlyAddedShelf: some View {
        VStack(alignment: .leading, spacing: 12) {
            AuricSectionHeader("Recently Added") {
                RecentlyAddedBrowserView(appState: appState)
            }
            .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 14) {
                    ForEach(appState.recentlyAddedAlbums.prefix(12)) { album in
                        NavigationLink {
                            AlbumDetailView(album: album, appState: appState)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                ArtworkImageView(artworkKey: album.artworkKey, cornerRadius: 12)
                                    .frame(width: 156, height: 156)
                                    .shadow(color: .black.opacity(0.14), radius: 8, x: 0, y: 4)

                                Text(album.title)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                Text(album.albumArtist)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(width: 156, alignment: .leading)
                        }
                        .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.96))
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 20)
            }
            .scrollTargetBehavior(.viewAligned)
        }
    }

    // MARK: - 3. From Your Library (Tall Editorial Poster Cards)

    private var libraryMixesSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("From Your Library")
                .font(.title3.bold())
                .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 16) {
                    ForEach(libraryMixes) { mix in
                        if let pid = mix.playlistId {
                            NavigationLink {
                                PlaylistDetailView(playlistId: pid, appState: appState)
                            } label: {
                                EditorialMixPosterCard(
                                    title: mix.title,
                                    subtitle: mix.subtitle,
                                    gradientColors: mix.colors,
                                    artworkKey: mix.tracks.first?.artworkKey
                                )
                            }
                            .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.96))
                        } else {
                            Button {
                                Haptics.mediumImpact()
                                appState.audioEngine.playShuffled(tracks: mix.tracks)
                                appState.showToast(
                                    "Playing \(mix.title.replacingOccurrences(of: "\n", with: " "))",
                                    systemImage: "play.fill"
                                )
                            } label: {
                                EditorialMixPosterCard(
                                    title: mix.title,
                                    subtitle: mix.subtitle,
                                    gradientColors: mix.colors,
                                    artworkKey: mix.tracks.first?.artworkKey
                                )
                            }
                            .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.96))
                        }
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 20)
            }
            .scrollTargetBehavior(.viewAligned)
        }
    }

    // MARK: - 4. Quick Play Collections (Offline Library Tiles)

    private var quickPlayCollectionsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Quick Play")
                .font(.title3.bold())
                .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 14) {
                    ForEach(offlineQuickCollections) { item in
                        Button {
                            Haptics.mediumImpact()
                            appState.audioEngine.playShuffled(tracks: item.tracks)
                            appState.showToast(
                                item.title,
                                systemImage: item.symbolName
                            )
                        } label: {
                            EditorialStationCard(
                                title: item.title,
                                subtitle: item.subtitle,
                                colors: item.colors,
                                symbolName: item.symbolName,
                                artworkKey: item.tracks.first?.artworkKey
                            )
                        }
                        .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.96))
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 20)
            }
            .scrollTargetBehavior(.viewAligned)
        }
    }

    // MARK: - 5. Playlists Shelf

    private var playlistsShelf: some View {
        VStack(alignment: .leading, spacing: 12) {
            AuricSectionHeader("Playlists") {
                PlaylistsListView(appState: appState)
            }
            .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 14) {
                    ForEach(appState.playlists.prefix(12)) { pl in
                        NavigationLink {
                            PlaylistDetailView(playlistId: pl.id, appState: appState)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                PlaylistMosaicCoverView(
                                    artworkKeys: pl.artworkKeys,
                                    cornerRadius: 12,
                                    isSmartPlaylist: pl.playlist.isSmart
                                )
                                .frame(width: 156, height: 156)
                                .shadow(color: .black.opacity(0.14), radius: 8, x: 0, y: 4)

                                Text(pl.playlist.name)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                Text("\(pl.tracks.count) \(pl.tracks.count == 1 ? "song" : "songs")")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(width: 156, alignment: .leading)
                        }
                        .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.96))
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 20)
            }
            .scrollTargetBehavior(.viewAligned)
        }
    }

    // MARK: - 6. Featured Albums in Your Library

    private var featuredLibraryAlbumsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            AuricSectionHeader("Albums") {
                AlbumsBrowserView(appState: appState)
            }
            .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 16) {
                    ForEach(appState.albums.prefix(10)) { album in
                        NavigationLink {
                            AlbumDetailView(album: album, appState: appState)
                        } label: {
                            VStack(alignment: .leading, spacing: 7) {
                                Text(album.genre?.isEmpty == false ? album.genre! : (album.isLossless ? "Lossless Album" : "Album"))
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)

                                ZStack(alignment: .bottomLeading) {
                                    ArtworkImageView(artworkKey: album.artworkKey, cornerRadius: 0)
                                        .frame(width: 244, height: 244)

                                    LinearGradient(
                                        colors: [Color.clear, Color.black.opacity(0.08), Color.black.opacity(0.80)],
                                        startPoint: .top,
                                        endPoint: .bottom
                                    )

                                    HStack(alignment: .bottom, spacing: 10) {
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(album.title)
                                                .font(.headline.bold())
                                                .foregroundStyle(.white)
                                                .lineLimit(1)

                                            Text(album.albumArtist)
                                                .font(.subheadline)
                                                .foregroundStyle(.white.opacity(0.84))
                                                .lineLimit(1)

                                            if let year = album.year {
                                                Text(String(year))
                                                    .font(.caption)
                                                    .foregroundStyle(.white.opacity(0.64))
                                            }
                                        }

                                        Spacer(minLength: 4)

                                        Image(systemName: "play.fill")
                                            .font(.system(size: 13, weight: .bold))
                                            .foregroundStyle(.white)
                                            .frame(width: 34, height: 34)
                                            .auricGlassCircle(clear: true, interactive: false)
                                    }
                                    .padding(14)
                                }
                                .frame(width: 244, height: 244)
                                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6)
                                )
                                .shadow(color: .black.opacity(0.20), radius: 14, x: 0, y: 8)
                            }
                            .frame(width: 244, alignment: .leading)
                        }
                        .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.97))
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 20)
            }
            .scrollTargetBehavior(.viewAligned)
        }
    }

    // MARK: - 7. Artists Circular Portrait Shelf

    private var artistsShelf: some View {
        VStack(alignment: .leading, spacing: 14) {
            AuricSectionHeader("Artists") {
                ArtistsBrowserView(appState: appState)
            }
            .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 16) {
                    ForEach(appState.artists.prefix(12)) { artist in
                        let artistArtKey = appState.artistProfile(for: artist.name)?.portraitArtworkKey ?? artist.representativeArtworkKey
                        NavigationLink {
                            ArtistDetailView(artist: artist, appState: appState)
                        } label: {
                            VStack(spacing: 8) {
                                ArtworkImageView(artworkKey: artistArtKey, cornerRadius: 58)
                                    .frame(width: 116, height: 116)
                                    .shadow(color: .black.opacity(0.16), radius: 10, x: 0, y: 5)

                                Text(artist.name)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                            }
                            .frame(width: 116)
                        }
                        .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.95))
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 20)
            }
            .scrollTargetBehavior(.viewAligned)
        }
    }

    // MARK: - 8. Favorites Quick Shelf

    private var favoritesShelf: some View {
        VStack(alignment: .leading, spacing: 12) {
            AuricSectionHeader("Favorite Songs") {
                FavoritesBrowserView(appState: appState)
            }
            .padding(.horizontal, 20)

            VStack(spacing: 0) {
                ForEach(Array(appState.favoriteTracks.prefix(5).enumerated()), id: \.element.id) { idx, track in
                    TrackRowView(
                        track: track,
                        appState: appState,
                        queueContext: appState.favoriteTracks
                    )
                    .padding(.horizontal, 20)

                    if idx + 1 < min(5, appState.favoriteTracks.count) {
                        Divider()
                            .padding(.leading, 80)
                            .padding(.trailing, 20)
                    }
                }
            }
        }
    }

    // MARK: - All Sections Hidden State

    private var allSectionsHiddenState: some View {
        VStack(spacing: 18) {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.secondary)
                .padding(.top, 60)

            Text("No Home Sections Enabled")
                .font(.title3.bold())

            Text("Choose which sections appear on your Home screen or restore the default layout.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)

            Button {
                Haptics.lightImpact()
                showHomeCustomizationSheet = true
            } label: {
                Text("Customize Home Screen")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 12)
                    .background(AuricTheme.appleMusicRed, in: Capsule())
            }
            .buttonStyle(ScaleTouchButtonStyle())
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: - Welcome Empty State

    private var welcomeEmptyState: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle()
                    .fill(AuricTheme.appleMusicRed.opacity(0.12))
                    .frame(width: 104, height: 104)
                Image(systemName: "music.note")
                    .font(.system(size: 46, weight: .semibold))
                    .foregroundStyle(AuricTheme.appleMusicRed)
            }
            .padding(.top, 52)

            VStack(spacing: 8) {
                Text("Welcome to Auric")
                    .font(.title.bold())

                Text("Add a music folder or import songs from Files to start listening to your offline music collection.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 36)
            }

            VStack(spacing: 12) {
                Button {
                    Haptics.lightImpact()
                    showFolderPicker = true
                } label: {
                    Label("Add Music Folder", systemImage: "folder.badge.plus")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(AuricTheme.appleMusicRed, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(ScaleTouchButtonStyle())

                Button {
                    Haptics.lightImpact()
                    showAudioFilePicker = true
                } label: {
                    Label("Import Audio Files", systemImage: "plus.circle")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(AuricTheme.appleMusicRed)
                        .frame(maxWidth: .infinity)
                        .frame(height: 50)
                        .background(Color(.secondarySystemFill), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(ScaleTouchButtonStyle())
            }
            .padding(.horizontal, 32)
            .padding(.top, 8)
        }
        .frame(maxWidth: .infinity)
    }
}
