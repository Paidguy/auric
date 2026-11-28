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
    @State private var showRecapSheet = false

    private var jumpBackInTracks: [EffectiveTrack] {
        let played = appState.recentlyPlayedTracks.filter { $0.isSupported }
        if !played.isEmpty {
            return Array(played.prefix(8))
        }
        return Array(appState.recentlyAddedTracks.filter { $0.isSupported }.prefix(6))
    }

    private var hiResTracks: [EffectiveTrack] {
        appState.tracks.filter { $0.isHiRes && $0.isSupported }
    }

    private var rediscoverTracks: [EffectiveTrack] {
        let unplayedOrOld = appState.tracks
            .filter { $0.isSupported }
            .sorted { ($0.raw.lastPlayedAt ?? .distantPast) < ($1.raw.lastPlayedAt ?? .distantPast) }
        return Array(unplayedOrOld.prefix(8))
    }

    private var dailyMixes: [DailyMixModel] {
        var mixes: [DailyMixModel] = []
        let genreGroups = Dictionary(grouping: appState.tracks.filter { $0.isSupported }) { track -> String in
            let g = (track.genre ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            return g.isEmpty ? "Eclectic" : g
        }
        let sortedGenres = genreGroups.sorted { $0.value.count > $1.value.count }
        for (idx, pair) in sortedGenres.prefix(3).enumerated() where pair.value.count >= 2 {
            let tracks = Array(pair.value.prefix(25))
            let artistsPreview = Array(Set(tracks.map { $0.artist })).prefix(3).joined(separator: ", ")
            mixes.append(DailyMixModel(
                id: "genre_\(pair.key)",
                title: "Daily Mix \(idx + 1): \(pair.key)",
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
                title: "\(decade)s Time Capsule",
                subtitle: artistsPreview,
                tracks: Array(list.prefix(25))
            ))
        }

        return mixes
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    if appState.scanProgress.isScanning {
                        scanBanner
                    }

                    if appState.tracks.isEmpty && !appState.scanProgress.isScanning {
                        emptyLibraryCallout
                    } else {
                        listeningRecapCard

                        if !jumpBackInTracks.isEmpty {
                            jumpBackInSection
                        }

                        if !appState.recentlyAddedAlbums.isEmpty {
                            recentlyAddedAlbumsSection
                        }

                        if !dailyMixes.isEmpty {
                            dailyMixesSection
                        }

                        if !appState.favoriteTracks.isEmpty {
                            favoritesShelfSection
                        }

                        if !hiResTracks.isEmpty {
                            hiResLosslessSection
                        }

                        if !rediscoverTracks.isEmpty {
                            rediscoverSection
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 105)
            }
            .navigationTitle("Listen Now")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showFolderPicker = true
                    } label: {
                        Label("Add Folder", systemImage: "folder.badge.plus")
                    }
                }
            }
            .sheet(isPresented: $showFolderPicker) {
                FolderDocumentPicker { url in
                    appState.addExternalFolderAndScan(url: url)
                }
            }
            .sheet(isPresented: $showRecapSheet) {
                ListeningRecapView(appState: appState)
            }
        }
    }

    private var scanBanner: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                ProgressView()
                Text("Scanning Library (\(appState.scanProgress.scannedFiles)/\(max(1, appState.scanProgress.totalDiscovered)))")
                    .font(.subheadline.weight(.semibold))
                Spacer()
            }
            if !appState.scanProgress.currentFileName.isEmpty {
                Text(appState.scanProgress.currentFileName)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(14)
        .auricGlassCard(cornerRadius: 14)
    }

    private var listeningRecapCard: some View {
        Button {
            Haptics.lightImpact()
            showRecapSheet = true
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Label("Local Listening Recap", systemImage: "chart.bar.xaxis")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(appState.accentColor.color)
                    Spacer()
                    HStack(spacing: 4) {
                        Text("Details")
                            .font(.caption.weight(.semibold))
                        Image(systemName: "chevron.right")
                            .font(.caption2.weight(.bold))
                    }
                    .foregroundStyle(.secondary)
                }

                HStack(spacing: 16) {
                    statPill(
                        value: "\(appState.listeningStats.totalMinutesListened)m",
                        label: "Listened"
                    )
                    statPill(
                        value: "\(appState.listeningStats.hiResTrackCount)",
                        label: "Hi-Res Tracks"
                    )
                    statPill(
                        value: "\(appState.listeningStats.bitPerfectPercentage)%",
                        label: "Bit-Perfect"
                    )
                }

                if let topArtist = appState.listeningStats.topArtist {
                    Text("Top Artist: \(topArtist)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(16)
            .auricGlassCard(cornerRadius: 18)
        }
        .buttonStyle(.plain)
    }

    private func statPill(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.title3.bold().monospacedDigit())
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var emptyLibraryCallout: some View {
        VStack(spacing: 18) {
            Image(systemName: "waveform.badge.plus")
                .font(.system(size: 52, weight: .light))
                .foregroundStyle(appState.accentColor.color)

            Text("Your Bit-Perfect Library")
                .font(.title2.bold())

            Text("Add a folder of FLAC, ALAC, WAV, AIFF, or MP3 files from the Files app or an external USB-C drive—or drop files into On My iPhone › Auric.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)

            Button {
                showFolderPicker = true
            } label: {
                Label("Add Music Folder", systemImage: "folder.badge.plus")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 14)
                    .background(
                        Capsule()
                            .fill(appState.accentColor.color)
                    )
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
        .padding(.horizontal, 20)
        .auricGlassCard(cornerRadius: 24)
    }

    private var jumpBackInSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(appState.recentlyPlayedTracks.isEmpty ? "Jump Back In" : "Recently Played")
                    .font(.title3.bold())
                Spacer()
                if !appState.recentlyPlayedTracks.isEmpty {
                    NavigationLink {
                        RecentlyPlayedBrowserView(appState: appState)
                    } label: {
                        Text("See All")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(appState.accentColor.color)
                    }
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 14) {
                    ForEach(jumpBackInTracks) { track in
                        Button {
                            appState.audioEngine.play(track: track, inQueue: jumpBackInTracks)
                        } label: {
                            HStack(spacing: 10) {
                                ArtworkImageView(artworkKey: track.artworkKey, cornerRadius: 8)
                                    .frame(width: 52, height: 52)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(track.title)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Text(track.artist)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(10)
                            .frame(width: 230)
                            .auricGlassCard(cornerRadius: 14)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var dailyMixesSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Made For You")
                .font(.title3.bold())

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(dailyMixes) { mix in
                        Button {
                            if let first = mix.tracks.first {
                                Haptics.lightImpact()
                                appState.audioEngine.play(track: first, inQueue: mix.tracks)
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                PlaylistMosaicCoverView(artworkKeys: mix.artworkKeys, cornerRadius: 14)
                                    .frame(width: 156, height: 156)

                                Text(mix.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                Text(mix.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(width: 156)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var recentlyAddedAlbumsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Recently Added")
                    .font(.title3.bold())
                Spacer()
                NavigationLink {
                    RecentlyAddedBrowserView(appState: appState)
                } label: {
                    Text("See All")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(appState.accentColor.color)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 16) {
                    ForEach(appState.recentlyAddedAlbums.prefix(12)) { album in
                        NavigationLink {
                            AlbumDetailView(album: album, appState: appState)
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                ArtworkImageView(
                                    artworkKey: album.artworkKey,
                                    cornerRadius: 12,
                                    fullResolution: false
                                )
                                .frame(width: 152, height: 152)

                                Text(album.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)

                                Text(album.albumArtist)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            .frame(width: 152)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var favoritesShelfSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "star.fill")
                    .foregroundStyle(appState.accentColor.color)
                Text("Favorites")
                    .font(.title3.bold())
                Spacer()
                NavigationLink {
                    FavoritesBrowserView(appState: appState)
                } label: {
                    Text("See All")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(appState.accentColor.color)
                }
            }

            ForEach(appState.favoriteTracks.prefix(5)) { track in
                TrackRowView(track: track, appState: appState, queueContext: appState.favoriteTracks)
            }
        }
    }

    private var hiResLosslessSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "waveform")
                    .foregroundStyle(AuricTheme.hiResGold)
                Text("Hi-Res Lossless Masters")
                    .font(.title3.bold())
            }

            ForEach(hiResTracks.prefix(5)) { track in
                TrackRowView(track: track, appState: appState, queueContext: hiResTracks)
            }
        }
    }

    private var rediscoverSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Rediscover")
                .font(.title3.bold())

            ForEach(rediscoverTracks.prefix(5)) { track in
                TrackRowView(track: track, appState: appState, queueContext: rediscoverTracks)
            }
        }
    }
}
