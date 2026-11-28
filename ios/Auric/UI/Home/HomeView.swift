import SwiftUI

struct DailyMixModel: Identifiable, Hashable {
    var id: String
    var title: String
    var subtitle: String
    var tracks: [EffectiveTrack]

    var artworkKeys: [String] {
        var seen = Set<String>()
        var result: [String] = []
        for t in tracks {
            if let k = t.artworkKey, !k.isEmpty, !seen.contains(k) {
                seen.insert(k)
                result.append(k)
                if result.count == 4 { break }
            }
        }
        return result
    }
}

struct HomeView: View {
    @Bindable var appState: AppState
    @State private var showFolderPicker = false

    private var recentlyPlayedItems: [EffectiveTrack] {
        let played = appState.recentlyPlayedTracks.filter { $0.isSupported }
        if !played.isEmpty {
            return Array(played.prefix(12))
        }
        return Array(appState.recentlyAddedTracks.filter { $0.isSupported }.prefix(12))
    }

    private var madeForYouMixes: [DailyMixModel] {
        var mixes: [DailyMixModel] = []
        let genreGroups = Dictionary(grouping: appState.tracks.filter { $0.isSupported }) { track -> String in
            let g = (track.genre ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return g.isEmpty ? "Mix" : g
        }
        let sortedGenres = genreGroups.sorted { $0.value.count > $1.value.count }
        for pair in sortedGenres.prefix(4) where pair.value.count >= 2 {
            let tracks = Array(pair.value.prefix(25))
            let artistsPreview = Array(Set(tracks.map { $0.artist })).prefix(3).joined(separator: ", ")
            mixes.append(DailyMixModel(
                id: "genre_\(pair.key)",
                title: "\(pair.key) Mix",
                subtitle: artistsPreview,
                tracks: tracks
            ))
        }

        let decadeGroups = Dictionary(grouping: appState.tracks.filter { $0.isSupported && ($0.year ?? 0) >= 1950 }) { track -> Int in
            ((track.year ?? 2000) / 10) * 10
        }
        for (decade, list) in decadeGroups.sorted(by: { $0.key > $1.key }).prefix(2) where list.count >= 2 {
            let artistsPreview = Array(Set(list.map { $0.artist })).prefix(3).joined(separator: ", ")
            mixes.append(DailyMixModel(
                id: "decade_\(decade)",
                title: "\(decade)s Replay",
                subtitle: artistsPreview,
                tracks: Array(list.prefix(25))
            ))
        }

        return mixes
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 32) {
                    if appState.scanProgress.isScanning {
                        scanBanner
                            .padding(.horizontal, 20)
                    }

                    if appState.tracks.isEmpty && !appState.scanProgress.isScanning {
                        emptyLibraryCallout
                            .padding(.horizontal, 20)
                            .padding(.top, 24)
                    } else {
                        if !appState.recentlyAddedAlbums.isEmpty {
                            topPicksSection
                        }

                        if !recentlyPlayedItems.isEmpty {
                            recentlyPlayedSection
                        }

                        if !madeForYouMixes.isEmpty {
                            madeForYouSection
                        }

                        if !appState.favoriteTracks.isEmpty {
                            favoritesSection
                        }

                        if !appState.artists.isEmpty {
                            artistsSection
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
                        showFolderPicker = true
                    } label: {
                        Image(systemName: "plus")
                            .fontWeight(.semibold)
                    }
                    .accessibilityLabel("Add Music Folder")
                }
            }
            .sheet(isPresented: $showFolderPicker) {
                FolderDocumentPicker { url in
                    appState.addExternalFolderAndScan(url: url)
                }
            }
        }
    }

    private var scanBanner: some View {
        HStack(spacing: 12) {
            ProgressView()
                .tint(AuricTheme.appleMusicRed)
            VStack(alignment: .leading, spacing: 2) {
                Text("Adding Music (\(appState.scanProgress.scannedFiles)/\(max(1, appState.scanProgress.totalDiscovered)))")
                    .font(.subheadline.weight(.semibold))
                if !appState.scanProgress.currentFileName.isEmpty {
                    Text(appState.scanProgress.currentFileName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer()
        }
        .padding(14)
        .auricGlassCard(cornerRadius: 18)
    }

    private var emptyLibraryCallout: some View {
        VStack(spacing: 18) {
            ZStack {
                Circle()
                    .fill(AuricTheme.appleMusicRed.opacity(0.14))
                    .frame(width: 96, height: 96)
                    .auricGlassCircle(clear: false, interactive: false)

                Image(systemName: "music.note.house.fill")
                    .font(.system(size: 40, weight: .semibold))
                    .foregroundStyle(AuricTheme.appleMusicRed)
            }
            .padding(.bottom, 4)

            Text("Your Music Library")
                .font(.title2.bold())

            Text("Add a music folder from the Files app or copy songs into On My iPhone › Auric to start listening.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 16)

            Button {
                Haptics.lightImpact()
                showFolderPicker = true
            } label: {
                Label("Add Music Folder", systemImage: "folder.badge.plus")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 6)
            }
            .auricPrimaryGlassButton()
            .padding(.top, 6)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 56)
        .padding(.horizontal, 20)
    }

    // MARK: - Top Picks for You (Apple Music Editorial Cards + Liquid Glass Play Orb)

    private var topPicksSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            AuricSectionHeader("Top Picks for You") {
                RecentlyAddedBrowserView(appState: appState)
            }
            .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(appState.recentlyAddedAlbums.prefix(10)) { album in
                        HomeTopPickCard(album: album, appState: appState)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 20)
            }
            .scrollTargetBehavior(.viewAligned)
        }
    }

    // MARK: - Recently Played

    private var recentlyPlayedSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            if !appState.recentlyPlayedTracks.isEmpty {
                AuricSectionHeader("Recently Played") {
                    RecentlyPlayedBrowserView(appState: appState)
                }
                .padding(.horizontal, 20)
            } else {
                AuricSectionHeader("Jump Back In")
                    .padding(.horizontal, 20)
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(recentlyPlayedItems) { track in
                        Button {
                            Haptics.lightImpact()
                            appState.audioEngine.play(track: track, inQueue: recentlyPlayedItems)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                ArtworkImageView(artworkKey: track.artworkKey, cornerRadius: 12)
                                    .frame(width: 156, height: 156)
                                    .shadow(color: Color.black.opacity(0.10), radius: 8, x: 0, y: 4)

                                Text(track.title)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                Text(track.artist)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(width: 156, alignment: .leading)
                        }
                        .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.97))
                        .contextMenu {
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
                                appState.toggleFavorite(for: track)
                            } label: {
                                Label(
                                    track.isFavorite ? "Undo Favorite" : "Favorite",
                                    systemImage: track.isFavorite ? "star.slash" : "star"
                                )
                            }
                        }
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, 20)
            }
            .scrollTargetBehavior(.viewAligned)
        }
    }

    // MARK: - Made For You

    private var madeForYouSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            AuricSectionHeader("Made for You")
                .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(madeForYouMixes) { mix in
                        Button {
                            if let first = mix.tracks.first {
                                Haptics.lightImpact()
                                appState.audioEngine.play(track: first, inQueue: mix.tracks)
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                ZStack(alignment: .bottomTrailing) {
                                    PlaylistMosaicCoverView(artworkKeys: mix.artworkKeys, cornerRadius: 14)
                                        .frame(width: 168, height: 168)
                                        .shadow(color: Color.black.opacity(0.12), radius: 10, x: 0, y: 5)

                                    Image(systemName: "play.fill")
                                        .font(.system(size: 12, weight: .bold))
                                        .foregroundStyle(.white)
                                        .frame(width: 32, height: 32)
                                        .auricGlassCircle(clear: true, interactive: false)
                                        .padding(10)
                                }

                                Text(mix.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                Text(mix.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(width: 168, alignment: .leading)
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

    // MARK: - Favorites

    private var favoritesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            AuricSectionHeader("Favorites") {
                FavoritesBrowserView(appState: appState)
            }
            .padding(.horizontal, 20)

            VStack(spacing: 0) {
                ForEach(Array(appState.favoriteTracks.prefix(5).enumerated()), id: \.element.id) { idx, track in
                    TrackRowView(track: track, appState: appState, queueContext: appState.favoriteTracks)
                        .padding(.horizontal, 20)
                    if idx + 1 < min(5, appState.favoriteTracks.count) {
                        Divider()
                            .padding(.leading, 80)
                    }
                }
            }
        }
    }

    // MARK: - Artists

    private var artistsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            AuricSectionHeader("Artists") {
                ArtistsBrowserView(appState: appState)
            }
            .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 18) {
                    ForEach(appState.artists.prefix(12)) { artist in
                        NavigationLink {
                            ArtistDetailView(artist: artist, appState: appState)
                        } label: {
                            VStack(spacing: 8) {
                                ArtworkImageView(artworkKey: artist.representativeArtworkKey, cornerRadius: 53)
                                    .frame(width: 106, height: 106)
                                    .shadow(color: Color.black.opacity(0.12), radius: 8, x: 0, y: 4)

                                Text(artist.name)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                    .frame(width: 106)
                            }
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
}

// MARK: - Editorial Apple Music Top Pick Card with Frosted Plate & Floating Liquid Glass Play Orb

struct HomeTopPickCard: View {
    let album: AlbumRecord
    @Bindable var appState: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(eyebrowLabel)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            ZStack(alignment: .bottomTrailing) {
                NavigationLink {
                    AlbumDetailView(album: album, appState: appState)
                } label: {
                    ZStack(alignment: .bottomLeading) {
                        ArtworkImageView(
                            artworkKey: album.artworkKey,
                            cornerRadius: 18,
                            fullResolution: false
                        )
                        .frame(width: 252, height: 318)

                        // Soft bottom legibility plate (translucent frosted fade, Apple Music style)
                        VStack(spacing: 0) {
                            Spacer()
                            LinearGradient(
                                colors: [
                                    Color.black.opacity(0.0),
                                    Color.black.opacity(0.32),
                                    Color.black.opacity(0.72)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .frame(height: 136)
                        }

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
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(.white.opacity(0.68))
                                    .padding(.top, 1)
                            }
                        }
                        .padding(.leading, 16)
                        .padding(.trailing, 62)
                        .padding(.bottom, 16)
                    }
                    .frame(width: 252, height: 318)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .strokeBorder(
                                LinearGradient(
                                    colors: [Color.white.opacity(0.24), Color.white.opacity(0.04)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 0.6
                            )
                    )
                    .shadow(color: Color.black.opacity(0.18), radius: 14, x: 0, y: 8)
                }
                .buttonStyle(.plain)

                Button {
                    playAlbum(shuffled: false)
                } label: {
                    Image(systemName: "play.fill")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 40, height: 40)
                        .auricGlassCircle(clear: true, interactive: true)
                }
                .buttonStyle(.plain)
                .padding(14)
                .accessibilityLabel("Play \(album.title)")
            }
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
        .frame(width: 252, alignment: .leading)
    }

    private var eyebrowLabel: String {
        if let genre = album.genre?.trimmingCharacters(in: .whitespacesAndNewlines), !genre.isEmpty {
            return genre.uppercased()
        }
        if album.isHiRes { return "HI-RES LOSSLESS" }
        if album.isLossless { return "LOSSLESS" }
        return "RECENTLY ADDED"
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
