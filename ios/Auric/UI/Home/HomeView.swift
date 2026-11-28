import SwiftUI
import UniformTypeIdentifiers

struct HomeView: View {
    @Bindable var appState: AppState
    @Binding var showSettings: Bool
    @State private var showFolderPicker = false
    @State private var showAudioFilePicker = false

    private struct PersonalStation: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let colors: [Color]
        let symbolName: String
        let tracks: [EffectiveTrack]
    }

    private struct MadeForYouMix: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let colors: [Color]
        let tracks: [EffectiveTrack]
        let playlistId: Int64?
    }

    private var topPickAlbums: [AlbumRecord] {
        var picks: [AlbumRecord] = []
        var seen = Set<Int64>()
        for track in appState.recentlyPlayedTracks {
            if let albumId = track.raw.albumId,
               !seen.contains(albumId),
               let album = appState.albums.first(where: { $0.id == albumId }) {
                seen.insert(albumId)
                picks.append(album)
            }
        }
        for album in appState.albums where picks.count < 10 {
            if let id = album.id, !seen.contains(id) {
                seen.insert(id)
                picks.append(album)
            }
        }
        return picks
    }

    private var recentlyAddedAlbums: [AlbumRecord] {
        Array(appState.albums.prefix(12))
    }

    private var madeForYouMixes: [MadeForYouMix] {
        var mixes: [MadeForYouMix] = []
        let supported = appState.tracks.filter { $0.isSupported }
        guard !supported.isEmpty else { return [] }

        // 1. Heavy Rotation (most played / recently played)
        let heavyTracks: [EffectiveTrack] = {
            let sorted = supported.sorted { $0.raw.playCount > $1.raw.playCount }
            return Array((appState.recentlyPlayedTracks.isEmpty ? sorted : appState.recentlyPlayedTracks + sorted).prefix(25))
        }()
        mixes.append(
            MadeForYouMix(
                id: "heavy_rotation",
                title: "Heavy\nRotation",
                subtitle: artistSummary(for: heavyTracks, fallback: "Your most played songs in one mix."),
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
            MadeForYouMix(
                id: "favorites_mix",
                title: "Favorites\nMix",
                subtitle: artistSummary(for: favTracks, fallback: "Songs you love, ready to play."),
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
                MadeForYouMix(
                    id: "playlist_\(pl.id)",
                    title: pl.playlist.name,
                    subtitle: artistSummary(for: pl.tracks, fallback: "\(pl.tracks.count) songs"),
                    colors: posterPalettes[idx % posterPalettes.count],
                    tracks: pl.tracks,
                    playlistId: pl.id
                )
            )
        }

        // 4. Lossless Master Mix (if library has lossless tracks)
        let losslessTracks = supported.filter { $0.isLossless }
        if !losslessTracks.isEmpty {
            mixes.append(
                MadeForYouMix(
                    id: "lossless_mix",
                    title: "Lossless\nEssentials",
                    subtitle: artistSummary(for: losslessTracks, fallback: "Bit-perfect lossless highlights from your library."),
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

    private var personalStations: [PersonalStation] {
        let supported = appState.tracks.filter { $0.isSupported }
        guard !supported.isEmpty else { return [] }

        var stations: [PersonalStation] = [
            PersonalStation(
                id: "my_station",
                title: "Your Station",
                subtitle: "Personal Mix",
                colors: [
                    Color(red: 0.98, green: 0.26, blue: 0.34),
                    Color(red: 0.92, green: 0.12, blue: 0.42),
                    Color(red: 0.56, green: 0.06, blue: 0.24)
                ],
                symbolName: "waveform",
                tracks: supported
            ),
            PersonalStation(
                id: "discovery_station",
                title: "Discovery Station",
                subtitle: "Deep Cuts & Gems",
                colors: [
                    Color(red: 0.24, green: 0.26, blue: 0.88),
                    Color(red: 0.12, green: 0.54, blue: 0.86),
                    Color(red: 0.10, green: 0.72, blue: 0.70)
                ],
                symbolName: "sparkles",
                tracks: supported.sorted { $0.raw.playCount < $1.raw.playCount }
            )
        ]

        if !appState.favoriteTracks.isEmpty {
            stations.append(
                PersonalStation(
                    id: "favorites_station",
                    title: "Favorites Radio",
                    subtitle: "Starred Songs",
                    colors: [
                        Color(red: 0.92, green: 0.48, blue: 0.16),
                        Color(red: 0.82, green: 0.22, blue: 0.28),
                        Color(red: 0.46, green: 0.10, blue: 0.20)
                    ],
                    symbolName: "star.fill",
                    tracks: appState.favoriteTracks
                )
            )
        }

        if let topGenre = appState.genres.first {
            let genreTracks = supported.filter {
                let g = ($0.genre ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                return (g.isEmpty ? "Other" : g) == topGenre.name
            }
            if !genreTracks.isEmpty {
                stations.append(
                    PersonalStation(
                        id: "genre_\(topGenre.id)",
                        title: "\(topGenre.name) Station",
                        subtitle: "Genre Radio",
                        colors: [
                            Color(red: 0.46, green: 0.20, blue: 0.82),
                            Color(red: 0.22, green: 0.14, blue: 0.58),
                            Color(red: 0.10, green: 0.08, blue: 0.30)
                        ],
                        symbolName: "dot.radiowaves.left.and.right",
                        tracks: genreTracks
                    )
                )
            }
        }

        return stations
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

    var body: some View {
        NavigationStack {
            ScrollView(.vertical, showsIndicators: false) {
                VStack(alignment: .leading, spacing: 30) {
                    if appState.tracks.isEmpty {
                        welcomeEmptyState
                    } else {
                        if !recentlyAddedAlbums.isEmpty {
                            recentlyAddedShelf
                        }

                        if !madeForYouMixes.isEmpty {
                            playlistsMadeForYouSection
                        }

                        if !personalStations.isEmpty {
                            stationsForYouSection
                        }

                        if !topPickAlbums.isEmpty {
                            topPicksSection
                        }

                        if !appState.artists.isEmpty {
                            artistsShelf
                        }

                        if !appState.favoriteTracks.isEmpty {
                            favoritesShelf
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
                    Button {
                        Haptics.lightImpact()
                        showSettings = true
                    } label: {
                        Image(systemName: "person.crop.circle")
                            .font(.system(size: 22, weight: .regular))
                            .foregroundStyle(AuricTheme.appleMusicRed)
                    }
                    .accessibilityLabel("Settings")
                }
            }
            .sheet(isPresented: $showFolderPicker) {
                FolderDocumentPicker { url in
                    appState.addExternalFolderAndScan(url: url)
                }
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

    // MARK: - Recently Played / Added Compact Top Row

    private var recentlyAddedShelf: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(appState.recentlyPlayedTracks.isEmpty ? "Recently Added" : "Recently Played")
                .font(.title3.bold())
                .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 14) {
                    ForEach(topPickAlbums.prefix(10)) { album in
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

    // MARK: - Playlists Made for You (Tall Editorial Poster Cards)

    private var playlistsMadeForYouSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Playlists Made for You")
                .font(.title3.bold())
                .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 16) {
                    ForEach(madeForYouMixes) { mix in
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

    // MARK: - Stations for You (Bold Geometric Prism Tiles)

    private var stationsForYouSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Stations for You")
                .font(.title3.bold())
                .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 14) {
                    ForEach(personalStations) { station in
                        Button {
                            Haptics.mediumImpact()
                            appState.audioEngine.playShuffled(tracks: station.tracks)
                            appState.showToast(
                                station.title,
                                systemImage: station.symbolName
                            )
                        } label: {
                            EditorialStationCard(
                                title: station.title,
                                subtitle: station.subtitle,
                                colors: station.colors,
                                symbolName: station.symbolName,
                                artworkKey: station.tracks.first?.artworkKey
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

    // MARK: - Top Picks Editorial Cards

    private var topPicksSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Top Picks for You")
                .font(.title3.bold())
                .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 16) {
                    ForEach(topPickAlbums.prefix(8)) { album in
                        NavigationLink {
                            AlbumDetailView(album: album, appState: appState)
                        } label: {
                            VStack(alignment: .leading, spacing: 7) {
                                Text(album.genre?.isEmpty == false ? album.genre! : "Featured Album")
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

    // MARK: - Artists Circular Portrait Shelf

    private var artistsShelf: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Artists")
                .font(.title3.bold())
                .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 16) {
                    ForEach(appState.artists.prefix(12)) { artist in
                        NavigationLink {
                            ArtistDetailView(artist: artist, appState: appState)
                        } label: {
                            VStack(spacing: 8) {
                                ArtworkImageView(artworkKey: artist.representativeArtworkKey, cornerRadius: 58)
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

    // MARK: - Favorites Quick Shelf

    private var favoritesShelf: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Favorites")
                .font(.title3.bold())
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

                Text("Add a music folder or import songs from Files to start listening to your collection.")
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
