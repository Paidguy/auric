import SwiftUI

struct ArtistDetailView: View {
    let artist: ArtistRecord
    @Bindable var appState: AppState

    @State private var palette: ArtworkPalette = .defaultAuric
    @State private var showArtistInfoSheet = false
    @State private var selectedInfoTrack: EffectiveTrack?
    @State private var selectedPlaylistTrack: EffectiveTrack?
    @State private var showAllSongs = false
    @State private var resolvedProfile: ArtistProfileRecord?
    @State private var isRefreshingProfile = false

    private var artistProfile: ArtistProfileRecord? {
        resolvedProfile ?? appState.artistProfile(for: artist.name)
    }

    private var artistAlbums: [AlbumRecord] {
        appState.albums
            .filter { $0.albumArtist == artist.name }
            .sorted { ($0.year ?? 0) > ($1.year ?? 0) }
    }

    private var latestRelease: AlbumRecord? {
        artistAlbums.first
    }

    private var artistTracks: [EffectiveTrack] {
        appState.tracks
            .filter { $0.artist == artist.name || $0.albumArtist == artist.name }
            .sorted { a, b in
                if a.raw.playCount != b.raw.playCount {
                    return a.raw.playCount > b.raw.playCount
                }
                if a.isFavorite != b.isFavorite {
                    return a.isFavorite && !b.isFavorite
                }
                if a.album != b.album {
                    return a.album.localizedCaseInsensitiveCompare(b.album) == .orderedAscending
                }
                return (a.trackNumber ?? 0) < (b.trackNumber ?? 0)
            }
    }

    private var isArtistFavorite: Bool {
        !artistTracks.isEmpty && artistTracks.prefix(5).contains(where: { $0.isFavorite })
    }

    private var isCurrentlyPlayingArtist: Bool {
        guard let current = appState.audioEngine.currentTrack else { return false }
        return appState.audioEngine.isPlaying && (current.artist == artist.name || current.albumArtist == artist.name)
    }

    private var heroArtworkKey: String? {
        artistProfile?.portraitArtworkKey
            ?? artist.representativeArtworkKey
            ?? artistProfile?.bannerArtworkKey
            ?? latestRelease?.artworkKey
            ?? artistTracks.first?.artworkKey
    }

    var body: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 24) {
                heroHeaderSection

                if let release = latestRelease {
                    latestReleaseCard(album: release)
                        .padding(.horizontal, 20)
                }

                if !artistTracks.isEmpty {
                    topSongsSection
                }

                if !artistAlbums.isEmpty {
                    albumsSection
                }

                if let profile = artistProfile, !profile.isNegativeCache,
                   (profile.biography?.isEmpty == false || profile.country?.isEmpty == false || profile.formedYear != nil) {
                    aboutArtistCard(profile: profile)
                        .padding(.horizontal, 20)
                }
            }
            .auricTabBottomClearance()
        }
        .ignoresSafeArea(edges: .top)
        .background {
            artistCanvasBackdrop
        }
        .preferredColorScheme(.dark)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        Haptics.lightImpact()
                        if let first = artistTracks.first(where: { $0.isSupported }) {
                            appState.audioEngine.play(track: first, inQueue: artistTracks)
                        }
                    } label: {
                        Label("Play", systemImage: "play.fill")
                    }

                    Button {
                        Haptics.lightImpact()
                        appState.audioEngine.playShuffled(tracks: artistTracks)
                    } label: {
                        Label("Shuffle", systemImage: "shuffle")
                    }

                    Divider()

                    Button {
                        showArtistInfoSheet = true
                    } label: {
                        Label("About Artist", systemImage: "info.circle")
                    }

                    Button {
                        Haptics.selection()
                        Task {
                            await fetchOrRefreshArtistProfile(forceRefresh: true)
                        }
                    } label: {
                        Label(
                            isRefreshingProfile ? "Updating Artist Info..." : "Refresh Artist Photo & Bio",
                            systemImage: "arrow.triangle.2.circlepath"
                        )
                    }
                    .disabled(isRefreshingProfile)
                } label: {
                    Image(systemName: "ellipsis")
                        .fontWeight(.semibold)
                        .foregroundStyle(.white)
                }
            }
        }
        .task(id: artist.name) {
            resolvedProfile = appState.artistProfile(for: artist.name)
            if appState.onlineArtistInfoEnabled {
                await fetchOrRefreshArtistProfile(forceRefresh: false)
            }
        }
        .task(id: heroArtworkKey) {
            let extracted = await ArtworkCache.shared.palette(forKey: heroArtworkKey)
            withAnimation(.easeInOut(duration: 0.55)) {
                palette = extracted
            }
        }
        .onAppear {
            appState.activeContextualArtist = artist
        }
        .onDisappear {
            if appState.activeContextualArtist?.name == artist.name {
                appState.activeContextualArtist = nil
            }
        }
        .userActivity(AuricUserActivityType.viewingArtist) { activity in
            activity.title = artist.name
            activity.isEligibleForSearch = true
            activity.isEligibleForPrediction = true
            activity.userInfo = [
                "artistName": artist.name
            ]
        }
        .sheet(isPresented: $showArtistInfoSheet) {
            artistInfoSheet
        }
        .sheet(item: $selectedInfoTrack) { track in
            TrackInfoSheetView(track: track, appState: appState)
        }
        .sheet(item: $selectedPlaylistTrack) { track in
            AddToPlaylistSheetView(track: track, appState: appState)
        }
    }

    private func fetchOrRefreshArtistProfile(forceRefresh: Bool) async {
        guard !isRefreshingProfile else { return }
        isRefreshingProfile = true
        let fetched = await MusicBrainzService.shared.resolveArtistProfileIfNeeded(
            artistName: artist.name,
            existingArtworkKey: artist.representativeArtworkKey,
            forceRefresh: forceRefresh
        )
        isRefreshingProfile = false
        if let fetched {
            withAnimation(.easeInOut(duration: 0.35)) {
                resolvedProfile = fetched
            }
            appState.reloadFromDatabase()
            if forceRefresh {
                appState.showToast("Updated \(artist.name)", systemImage: "person.crop.circle.badge.checkmark")
            }
        } else if forceRefresh {
            appState.showToast("No online artist profile found", systemImage: "info.circle")
        }
    }

    // MARK: - Full-Page Tinted Canvas Backdrop

    private var artistCanvasBackdrop: some View {
        ZStack {
            LinearGradient(
                colors: [
                    palette.backgroundTop.opacity(0.95),
                    palette.secondary.opacity(0.42),
                    palette.backgroundBottom,
                    Color(red: 0.06, green: 0.06, blue: 0.07)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            if let key = heroArtworkKey, !key.isEmpty {
                ArtworkImageView(
                    artworkKey: key,
                    cornerRadius: 0,
                    showPlaceholderIcon: false,
                    showBorder: false
                )
                .blur(radius: 90)
                .scaleEffect(1.35)
                .opacity(0.28)
            }

            LinearGradient(
                colors: [
                    Color.black.opacity(0.10),
                    Color.black.opacity(0.32),
                    Color.black.opacity(0.62)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .ignoresSafeArea()
    }

    // MARK: - Full-Bleed Portrait Hero + Centered Name + [i] (▶) [☆] Row

    private var heroHeaderSection: some View {
        ZStack(alignment: .bottom) {
            GeometryReader { geo in
                let minY = geo.frame(in: .global).minY
                let height = max(410, 410 + (minY > 0 ? minY : 0))

                ArtworkImageView(
                    artworkKey: heroArtworkKey,
                    cornerRadius: 0,
                    fullResolution: true,
                    showBorder: false
                )
                .frame(width: geo.size.width, height: height)
                .clipped()
                    .mask(
                        LinearGradient(
                            stops: [
                                .init(color: .black, location: 0.0),
                                .init(color: .black, location: 0.54),
                                .init(color: .black.opacity(0.75), location: 0.72),
                                .init(color: .clear, location: 1.0)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .offset(y: minY > 0 ? -minY : 0)
            }
            .frame(height: 410)

            // Soft vignette behind title & controls for effortless readability
            LinearGradient(
                colors: [Color.clear, Color.black.opacity(0.38), Color.clear],
                startPoint: .top,
                endPoint: .bottom
            )
            .frame(height: 210)
            .allowsHitTesting(false)

            VStack(spacing: 18) {
                Text(artist.name)
                    .font(.system(size: 34, weight: .bold))
                    .tracking(-0.6)
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .shadow(color: Color.black.opacity(0.35), radius: 12, x: 0, y: 4)
                    .padding(.horizontal, 24)

                // Iconic iOS 26/27 Apple Music 3-Button Centered Hero Row: [i]  ( ▶ )  [☆]
                HStack(spacing: 24) {
                    Button {
                        Haptics.lightImpact()
                        showArtistInfoSheet = true
                    } label: {
                        Image(systemName: "info")
                            .font(.system(size: 16, weight: .bold))
                            .foregroundStyle(.white.opacity(0.92))
                            .frame(width: 44, height: 44)
                            .auricGlassCircle(clear: true, interactive: true)
                    }
                    .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.90))
                    .accessibilityLabel("About \(artist.name)")

                    Button {
                        Haptics.mediumImpact()
                        if isCurrentlyPlayingArtist {
                            appState.audioEngine.togglePlayPause()
                        } else if let first = artistTracks.first(where: { $0.isSupported }) {
                            appState.audioEngine.play(track: first, inQueue: artistTracks)
                        }
                    } label: {
                        Image(systemName: isCurrentlyPlayingArtist ? "pause.fill" : "play.fill")
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(Color(red: 0.10, green: 0.10, blue: 0.12))
                            .offset(x: isCurrentlyPlayingArtist ? 0 : 2)
                            .contentTransition(.symbolEffect(.replace))
                            .frame(width: 64, height: 64)
                            .background(Color.white, in: Circle())
                            .shadow(color: Color.black.opacity(0.28), radius: 16, x: 0, y: 8)
                    }
                    .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.90))
                    .accessibilityLabel(isCurrentlyPlayingArtist ? "Pause \(artist.name)" : "Play \(artist.name)")

                    Button {
                        Haptics.lightImpact()
                        if let first = artistTracks.first {
                            appState.toggleFavorite(for: first)
                        }
                    } label: {
                        Image(systemName: isArtistFavorite ? "star.fill" : "star")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(isArtistFavorite ? AuricTheme.appleMusicRed : .white.opacity(0.92))
                            .frame(width: 44, height: 44)
                            .auricGlassCircle(clear: true, interactive: true)
                    }
                    .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.90))
                    .accessibilityLabel(isArtistFavorite ? "Favorited" : "Favorite Artist")
                }
            }
            .padding(.bottom, 8)
        }
    }

    // MARK: - Featured Latest Release Translucent Card

    private func latestReleaseCard(album: AlbumRecord) -> some View {
        HStack(spacing: 14) {
            NavigationLink {
                AlbumDetailView(album: album, appState: appState)
            } label: {
                HStack(spacing: 14) {
                    ArtworkImageView(artworkKey: album.artworkKey, cornerRadius: 10)
                        .frame(width: 74, height: 74)
                        .shadow(color: Color.black.opacity(0.28), radius: 10, x: 0, y: 5)

                    VStack(alignment: .leading, spacing: 3) {
                        Text(album.year.map { "Latest Release · \($0)" } ?? "Latest Release")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white.opacity(0.66))

                        Text(album.title)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)

                        Text("\(album.trackCount) \(album.trackCount == 1 ? "Song" : "Songs")")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.60))
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                Haptics.lightImpact()
                if let albumId = album.id,
                   let tracks = try? AppDatabase.shared.fetchTracks(forAlbumId: albumId),
                   let first = tracks.first(where: { $0.isSupported }) {
                    appState.audioEngine.play(track: first, inQueue: tracks)
                }
            } label: {
                Image(systemName: "play.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(.white.opacity(0.92))
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.16), in: Circle())
            }
            .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.88))
            .accessibilityLabel("Play \(album.title)")
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.white.opacity(0.11))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6)
                )
        )
    }

    // MARK: - Top Songs Over Tinted Canvas

    private var topSongsSection: some View {
        let displayed = showAllSongs ? artistTracks : Array(artistTracks.prefix(6))

        return VStack(alignment: .leading, spacing: 10) {
            Button {
                if artistTracks.count > 6 {
                    Haptics.selection()
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                        showAllSongs.toggle()
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text("Top Songs")
                        .font(.title3.bold())
                        .foregroundStyle(.white)

                    if artistTracks.count > 6 {
                        Image(systemName: showAllSongs ? "chevron.down" : "chevron.right")
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white.opacity(0.54))
                    }
                    Spacer()
                }
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 20)

            VStack(spacing: 0) {
                ForEach(Array(displayed.enumerated()), id: \.element.id) { idx, track in
                    artistSongRow(track: track)
                        .padding(.horizontal, 20)

                    if idx + 1 < displayed.count {
                        Rectangle()
                            .fill(Color.white.opacity(0.10))
                            .frame(height: 0.5)
                            .padding(.leading, 80)
                            .padding(.trailing, 20)
                    }
                }
            }
        }
    }

    private func artistSongRow(track: EffectiveTrack) -> some View {
        let isCurrent = appState.audioEngine.currentTrack?.id == track.id

        return HStack(spacing: 12) {
            Button {
                Haptics.lightImpact()
                appState.audioEngine.play(track: track, inQueue: artistTracks)
            } label: {
                HStack(spacing: 12) {
                    ZStack {
                        ArtworkImageView(artworkKey: track.artworkKey, cornerRadius: 7)
                            .frame(width: 48, height: 48)

                        if isCurrent {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(Color.black.opacity(0.45))
                                .frame(width: 48, height: 48)
                            AnimatedEqualizerBars(
                                isPlaying: appState.audioEngine.isPlaying,
                                color: .white,
                                barWidth: 2.8,
                                maxHeight: 15
                            )
                        }
                    }

                    VStack(alignment: .leading, spacing: 2.5) {
                        HStack(spacing: 5) {
                            Text(track.title)
                                .font(.system(size: 16, weight: isCurrent ? .semibold : .medium))
                                .foregroundStyle(.white)
                                .lineLimit(1)

                            if track.isFavorite {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 9))
                                    .foregroundStyle(AuricTheme.appleMusicRed)
                            }
                        }

                        Text(songSubtitle(track: track))
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.60))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Menu {
                if track.isSupported {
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
                        selectedPlaylistTrack = track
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

                Button {
                    selectedInfoTrack = track
                } label: {
                    Label("Song Info", systemImage: "info.circle")
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.62))
                    .frame(width: 32, height: 40)
                    .contentShape(Rectangle())
            }
        }
        .padding(.vertical, 7)
    }

    private func songSubtitle(track: EffectiveTrack) -> String {
        if let year = track.year {
            return "\(track.album) · \(year)"
        }
        return track.album
    }

    // MARK: - Albums Horizontal Carousel

    private var albumsSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Albums")
                .font(.title3.bold())
                .foregroundStyle(.white)
                .padding(.horizontal, 20)

            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 14) {
                    ForEach(artistAlbums) { album in
                        NavigationLink {
                            AlbumDetailView(album: album, appState: appState)
                        } label: {
                            VStack(alignment: .leading, spacing: 7) {
                                ArtworkImageView(artworkKey: album.artworkKey, cornerRadius: 12)
                                    .frame(width: 164, height: 164)
                                    .shadow(color: Color.black.opacity(0.28), radius: 12, x: 0, y: 6)

                                Text(album.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)

                                if let year = album.year {
                                    Text(String(year))
                                        .font(.caption)
                                        .foregroundStyle(.white.opacity(0.60))
                                }
                            }
                            .frame(width: 164, alignment: .leading)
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

    // MARK: - Editorial About Artist Card

    private func aboutArtistCard(profile: ArtistProfileRecord) -> some View {
        let metaChips: [String] = [
            profile.genre,
            profile.country,
            profile.formedYear.map { "Formed \($0)" }
        ].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }

        return VStack(alignment: .leading, spacing: 12) {
            Text("About \(artist.name)")
                .font(.title3.bold())
                .foregroundStyle(.white)

            Button {
                Haptics.selection()
                showArtistInfoSheet = true
            } label: {
                VStack(alignment: .leading, spacing: 12) {
                    if let bannerKey = profile.bannerArtworkKey ?? profile.portraitArtworkKey, !bannerKey.isEmpty {
                        ArtworkImageView(artworkKey: bannerKey, cornerRadius: 12, fullResolution: true)
                            .frame(maxWidth: .infinity)
                            .frame(height: 148)
                            .clipped()
                    }

                    if !metaChips.isEmpty {
                        HStack(spacing: 8) {
                            ForEach(metaChips, id: \.self) { chip in
                                Text(chip)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.white.opacity(0.84))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .background(Color.white.opacity(0.14), in: Capsule())
                            }
                        }
                    }

                    if let bio = profile.biography, !bio.isEmpty {
                        Text(bio)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.82))
                            .lineSpacing(3)
                            .lineLimit(5)
                            .multilineTextAlignment(.leading)
                    }

                    HStack {
                        Text("Read Full Biography & Stats")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AuricTheme.hiResGold)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.white.opacity(0.45))
                    }
                }
                .padding(16)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(Color.white.opacity(0.10))
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.6)
                        )
                )
            }
            .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.98))
        }
    }

    // MARK: - Artist Info Sheet

    private var artistInfoSheet: some View {
        let totalDuration = artistTracks.reduce(0.0) { $0 + $1.duration }
        let localGenres = Array(Set(artistTracks.compactMap { $0.genre?.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty })).sorted()
        let losslessCount = artistTracks.filter { $0.isLossless }.count
        let profile = artistProfile

        return NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        ArtworkImageView(artworkKey: heroArtworkKey, cornerRadius: 32)
                            .frame(width: 64, height: 64)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(artist.name)
                                .font(.title3.bold())
                            Text("\(artistAlbums.count) albums · \(artistTracks.count) songs")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                if let bio = profile?.biography, !bio.isEmpty {
                    Section("Biography") {
                        Text(bio)
                            .font(.subheadline)
                            .foregroundStyle(.primary.opacity(0.90))
                            .lineSpacing(4)
                            .padding(.vertical, 4)
                    }
                }

                if let profile, !profile.isNegativeCache,
                   (profile.genre?.isEmpty == false || profile.country?.isEmpty == false || profile.formedYear != nil) {
                    Section("Artist Profile") {
                        if let genre = profile.genre, !genre.isEmpty {
                            LabeledContent("Primary Genre", value: genre)
                        }
                        if let country = profile.country, !country.isEmpty {
                            LabeledContent("Origin", value: country)
                        }
                        if let formed = profile.formedYear {
                            LabeledContent("Formed / Active Since", value: String(formed))
                        }
                    }
                }

                Section("In Your Library") {
                    LabeledContent("Albums", value: "\(artistAlbums.count)")
                    LabeledContent("Songs", value: "\(artistTracks.count)")
                    LabeledContent("Total Duration", value: Formatters.formatDuration(totalDuration))
                    if losslessCount > 0 {
                        LabeledContent("Lossless Tracks", value: "\(losslessCount)")
                    }
                    if !localGenres.isEmpty {
                        LabeledContent("Library Genres", value: localGenres.joined(separator: ", "))
                    }
                }

                Section {
                    Button {
                        Haptics.selection()
                        Task {
                            await fetchOrRefreshArtistProfile(forceRefresh: true)
                        }
                    } label: {
                        HStack {
                            Label(
                                isRefreshingProfile ? "Refreshing Online Artist Data..." : "Refresh Artist Photo & Biography",
                                systemImage: "arrow.triangle.2.circlepath"
                            )
                            if isRefreshingProfile {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(isRefreshingProfile)
                }
            }
            .navigationTitle("About Artist")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { showArtistInfoSheet = false }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .auricSheetPresentation()
    }
}
