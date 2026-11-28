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
            return Array(played.prefix(10))
        }
        return Array(appState.recentlyAddedTracks.filter { $0.isSupported }.prefix(10))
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
                VStack(alignment: .leading, spacing: 30) {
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
                .padding(.top, 8)
                .padding(.bottom, 110)
            }
            .navigationTitle("Home")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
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
        .auricGlassCard(cornerRadius: 14)
    }

    private var emptyLibraryCallout: some View {
        VStack(spacing: 18) {
            Image(systemName: "music.note.house.fill")
                .font(.system(size: 52, weight: .regular))
                .foregroundStyle(AuricTheme.appleMusicRed)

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
                Text("Add Music Folder")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 28)
                    .padding(.vertical, 13)
                    .background(Capsule().fill(AuricTheme.appleMusicRed))
            }
            .buttonStyle(ScaleTouchButtonStyle())
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
        .padding(.horizontal, 20)
    }

    // MARK: - Top Picks (Large Editorial Artwork Showcase)

    private var topPicksSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Top Picks for You")
                    .font(.title2.bold())
                Spacer()
                NavigationLink {
                    RecentlyAddedBrowserView(appState: appState)
                } label: {
                    Text("See All")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AuricTheme.appleMusicRed)
                }
            }
            .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(appState.recentlyAddedAlbums.prefix(10)) { album in
                        NavigationLink {
                            AlbumDetailView(album: album, appState: appState)
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(album.genre?.uppercased() ?? "ALBUM")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)

                                ArtworkImageView(
                                    artworkKey: album.artworkKey,
                                    cornerRadius: 12,
                                    fullResolution: false
                                )
                                .frame(width: 224, height: 224)

                                VStack(alignment: .leading, spacing: 2) {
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
                            .frame(width: 224, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    // MARK: - Recently Played (Square Artwork Carousel)

    private var recentlyPlayedSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(appState.recentlyPlayedTracks.isEmpty ? "Jump Back In" : "Recently Played")
                    .font(.title2.bold())
                Spacer()
                if !appState.recentlyPlayedTracks.isEmpty {
                    NavigationLink {
                        RecentlyPlayedBrowserView(appState: appState)
                    } label: {
                        Text("See All")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(AuricTheme.appleMusicRed)
                    }
                }
            }
            .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(recentlyPlayedItems) { track in
                        Button {
                            Haptics.lightImpact()
                            appState.audioEngine.play(track: track, inQueue: recentlyPlayedItems)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                ArtworkImageView(artworkKey: track.artworkKey, cornerRadius: 10)
                                    .frame(width: 152, height: 152)

                                Text(track.title)
                                    .font(.subheadline.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                Text(track.artist)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(width: 152, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    // MARK: - Made For You

    private var madeForYouSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Made for You")
                .font(.title2.bold())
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
                                PlaylistMosaicCoverView(artworkKeys: mix.artworkKeys, cornerRadius: 12)
                                    .frame(width: 164, height: 164)

                                Text(mix.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                Text(mix.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(width: 164, alignment: .leading)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    // MARK: - Favorites

    private var favoritesSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Favorites")
                    .font(.title2.bold())
                Spacer()
                NavigationLink {
                    FavoritesBrowserView(appState: appState)
                } label: {
                    Text("See All")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AuricTheme.appleMusicRed)
                }
            }
            .padding(.horizontal, 20)

            VStack(spacing: 0) {
                ForEach(appState.favoriteTracks.prefix(5)) { track in
                    TrackRowView(track: track, appState: appState, queueContext: appState.favoriteTracks)
                        .padding(.horizontal, 20)
                    Divider()
                        .padding(.leading, 80)
                }
            }
        }
    }

    // MARK: - Artists

    private var artistsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Artists")
                    .font(.title2.bold())
                Spacer()
                NavigationLink {
                    ArtistsBrowserView(appState: appState)
                } label: {
                    Text("See All")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AuricTheme.appleMusicRed)
                }
            }
            .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 18) {
                    ForEach(appState.artists.prefix(12)) { artist in
                        NavigationLink {
                            ArtistDetailView(artist: artist, appState: appState)
                        } label: {
                            VStack(spacing: 8) {
                                ArtworkImageView(artworkKey: artist.representativeArtworkKey, cornerRadius: 52)
                                    .frame(width: 104, height: 104)

                                Text(artist.name)
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                    .frame(width: 104)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }
}
