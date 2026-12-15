import AVKit
import SwiftUI
import UIKit

enum NowPlayingDisplayMode: Equatable {
    case artwork
    case lyrics
    case queue
}

struct NowPlayingView: View {
    @Bindable var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var artworkMorphNamespace

    @State private var displayMode: NowPlayingDisplayMode = .artwork
    @State private var showHistoryInQueue: Bool = false
    @State private var showQualitySheet: Bool = false
    @State private var showTrackInfoSheet: Bool = false
    @State private var showAddToPlaylistSheet: Bool = false
    @State private var showSleepTimerSheet: Bool = false
    @State private var showEqualizerSheet: Bool = false
    @State private var showRemoveFromLibraryConfirmation: Bool = false
    @State private var navigateToAlbum: AlbumRecord?
    @State private var navigateToArtist: ArtistRecord?

    @State private var palette: ArtworkPalette = .defaultAuric
    @State private var lyricsDocument: LyricsDocument?
    @State private var isLoadingLyrics: Bool = false
    @State private var lyricsSyncOffset: TimeInterval = 0
    @State private var lyricsImmersiveFullscreen: Bool = false
    @State private var showFavoriteStarBurst: Bool = false
    @State private var favoriteBurstIsFavorited: Bool = true

    @State private var dismissDragOffset: CGFloat = 0
    @State private var artworkSwipeOffset: CGFloat = 0
    @State private var lockedGestureAxis: Axis? = nil
    @State private var safeAreaTopInset: CGFloat = NowPlayingView.windowSafeAreaInsets.top
    @State private var safeAreaBottomInset: CGFloat = NowPlayingView.windowSafeAreaInsets.bottom

    private let heroArtworkID = "auricNowPlayingHeroArtwork"

    @MainActor
    private static var windowSafeAreaInsets: UIEdgeInsets {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let allWindows = scenes.flatMap(\.windows)
        if let keyWin = allWindows.first(where: { $0.isKeyWindow && $0.safeAreaInsets.top > 0 }) {
            return keyWin.safeAreaInsets
        }
        if let topWin = allWindows.first(where: { $0.safeAreaInsets.top > 0 }) {
            return topWin.safeAreaInsets
        }
        return UIEdgeInsets(top: 54, left: 0, bottom: 34, right: 0)
    }

    private var engine: AudioPlayerEngine { appState.audioEngine }

    private var currentTrack: EffectiveTrack? {
        engine.currentTrack
    }

    private var upNextEntries: [(queueIndex: Int, entry: QueueEntry)] {
        let entries = engine.queueEntries
        guard !entries.isEmpty else { return [] }
        let start = max(0, engine.currentIndex + 1)
        guard start < entries.count else { return [] }
        return (start ..< entries.count).map { idx in
            (queueIndex: idx, entry: entries[idx])
        }
    }

    var body: some View {
        GeometryReader { fullGeo in
            let screenWidth = max(320, fullGeo.size.width)
            let fullHeight = max(560, fullGeo.size.height)
            let hwInsets = Self.windowSafeAreaInsets
            let safeTop = max(20, safeAreaTopInset > 0 ? safeAreaTopInset : hwInsets.top)
            let safeBottom = max(0, safeAreaBottomInset > 0 ? safeAreaBottomInset : hwInsets.bottom)

            ZStack {
                Color.black.opacity(max(0, 0.58 - Double(dismissDragOffset) / 700.0))

                ZStack(alignment: .top) {
                    NowPlayingReactiveBackdrop(
                        palette: palette,
                        artworkKey: currentTrack?.artworkKey,
                        engine: engine
                    )
                    .frame(width: screenWidth, height: fullHeight)

                    if let track = currentTrack {
                        switch displayMode {
                        case .artwork:
                            immersiveArtworkPrimaryLayout(
                                track: track,
                                screenWidth: screenWidth,
                                fullHeight: fullHeight,
                                safeTop: safeTop,
                                safeBottom: safeBottom
                            )
                        case .lyrics:
                            VStack(spacing: 0) {
                                grabberBar
                                    .padding(.top, safeTop + 2)
                                inlineLyricsSection(track: track)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                if !lyricsImmersiveFullscreen {
                                    pinnedPlaybackFooter(track: track)
                                        .transition(.move(edge: .bottom).combined(with: .opacity))
                                } else {
                                    bottomActionToolbar
                                        .padding(.top, 8)
                                        .transition(.opacity)
                                }
                            }
                            .padding(.horizontal, 28)
                            .padding(.bottom, max(16, safeBottom + 6))
                            .frame(width: screenWidth, height: fullHeight, alignment: .top)
                            .animation(reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.86), value: lyricsImmersiveFullscreen)
                        case .queue:
                            VStack(spacing: 0) {
                                grabberBar
                                    .padding(.top, safeTop + 2)
                                inlineQueueSection(track: track)
                                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                                pinnedPlaybackFooter(track: track)
                            }
                            .padding(.horizontal, 28)
                            .padding(.bottom, max(16, safeBottom + 6))
                            .frame(width: screenWidth, height: fullHeight, alignment: .top)
                        }
                    } else {
                        emptyNowPlayingView
                            .frame(width: screenWidth, height: fullHeight)
                    }
                }
                .frame(width: screenWidth, height: fullHeight, alignment: .top)
                .clipped()
                .offset(y: max(0, dismissDragOffset))
                .scaleEffect(dismissDragOffset > 0 ? max(0.92, 1.0 - dismissDragOffset / 2200) : 1.0)
            }
            .frame(width: screenWidth, height: fullHeight, alignment: .top)
        }
        .ignoresSafeArea()
        .background(
            GeometryReader { safeGeo in
                Color.clear
                    .onAppear {
                        let hw = Self.windowSafeAreaInsets
                        safeAreaTopInset = max(safeGeo.safeAreaInsets.top, hw.top)
                        safeAreaBottomInset = max(safeGeo.safeAreaInsets.bottom, hw.bottom)
                    }
                    .onChange(of: safeGeo.safeAreaInsets.top) { _, newTop in
                        if newTop > 0 { safeAreaTopInset = newTop }
                    }
                    .onChange(of: safeGeo.safeAreaInsets.bottom) { _, newBottom in
                        if newBottom >= 0 { safeAreaBottomInset = newBottom }
                    }
            }
        )
        .preferredColorScheme(.dark)
        .task(id: currentTrack?.id) {
            await loadPaletteAndLyrics()
        }
        .sheet(isPresented: $showQualitySheet) {
            QualityDetailSheetView(
                appState: appState,
                onOpenEqualizer: {
                    showQualitySheet = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                        showEqualizerSheet = true
                    }
                }
            )
        }
        .sheet(isPresented: $showTrackInfoSheet) {
            if let track = currentTrack {
                TrackInfoSheetView(track: track, appState: appState)
            }
        }
        .sheet(isPresented: $showAddToPlaylistSheet) {
            if let track = currentTrack {
                AddToPlaylistSheetView(track: track, appState: appState)
            }
        }
        .sheet(isPresented: $showSleepTimerSheet) {
            SleepTimerSheetView(appState: appState)
        }
        .sheet(isPresented: $showEqualizerSheet) {
            NavigationStack {
                EqualizerSettingsView(appState: appState)
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Done") { showEqualizerSheet = false }
                                .fontWeight(.semibold)
                        }
                    }
            }
            .auricSheetPresentation()
        }
        .sheet(item: $navigateToAlbum) { album in
            NavigationStack {
                AlbumDetailView(album: album, appState: appState)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { navigateToAlbum = nil }
                        }
                    }
            }
            .auricSheetPresentation()
        }
        .sheet(item: $navigateToArtist) { artist in
            NavigationStack {
                ArtistDetailView(artist: artist, appState: appState)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Close") { navigateToArtist = nil }
                                .foregroundStyle(.white)
                        }
                    }
            }
            .auricSheetPresentation()
        }
        .confirmationDialog(
            currentTrack.map { "Remove \"\($0.title)\" from Library?" } ?? "Remove from Library?",
            isPresented: $showRemoveFromLibraryConfirmation,
            titleVisibility: .visible
        ) {
            if let track = currentTrack {
                if appState.isTrackStoredInAppDocuments(track) {
                    Button("Delete Local File & Remove", role: .destructive) {
                        appState.removeTrackFromLibrary(track, deleteLocalFileIfInAppDocuments: true)
                    }
                    Button("Remove from Library Only", role: .destructive) {
                        appState.removeTrackFromLibrary(track, deleteLocalFileIfInAppDocuments: false)
                    }
                } else {
                    Button("Remove from Library", role: .destructive) {
                        appState.removeTrackFromLibrary(track, deleteLocalFileIfInAppDocuments: false)
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            if let track = currentTrack, appState.isTrackStoredInAppDocuments(track) {
                Text("This song is stored inside Auric's local folder on your iPhone. You can delete the audio file from device storage or only remove it from your library index.")
            } else {
                Text("This removes the song from your Auric library index. The original audio file in its external folder will not be modified.")
            }
        }
        .userActivity(AuricUserActivityType.nowPlayingTrack, isActive: currentTrack != nil) { activity in
            guard let track = currentTrack else { return }
            activity.title = "\(track.title) — \(track.artist)"
            activity.isEligibleForSearch = true
            activity.isEligibleForPrediction = true
            activity.userInfo = [
                "trackId": track.id,
                "title": track.title,
                "artist": track.artist,
                "album": track.album
            ]
        }
    }

    // MARK: - Subtle Top Grabber (Supports Tap & Vertical Drag-to-Dismiss in All Modes)

    private var grabberBar: some View {
        Button {
            Haptics.lightImpact()
            dismiss()
        } label: {
            Capsule()
                .fill(Color.white.opacity(0.36))
                .frame(width: 36, height: 5)
                .frame(maxWidth: .infinity, minHeight: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .highPriorityGesture(verticalDismissGesture)
        .accessibilityLabel("Close Now Playing")
    }

    // MARK: - Unified Vertical Dismiss Gesture & Axis-Locked Artwork Canvas Gesture

    private var verticalDismissGesture: some Gesture {
        DragGesture(minimumDistance: 10, coordinateSpace: .global)
            .onChanged { value in
                let dy = value.translation.height
                let dx = value.translation.width
                guard dy > 0 && dy > abs(dx) * 0.85 else { return }
                dismissDragOffset = dy * 0.88
            }
            .onEnded { value in
                let dy = value.translation.height
                let predictedY = value.predictedEndTranslation.height
                if dy > 105 || predictedY > 210 {
                    Haptics.lightImpact()
                    dismiss()
                } else {
                    withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                        dismissDragOffset = 0
                    }
                }
            }
    }

    private var axisLockedArtworkCanvasGesture: some Gesture {
        DragGesture(minimumDistance: 12, coordinateSpace: .global)
            .onChanged { value in
                let dx = value.translation.width
                let dy = value.translation.height

                if lockedGestureAxis == nil {
                    if abs(dx) > 10 || abs(dy) > 10 {
                        lockedGestureAxis = abs(dx) > abs(dy) * 1.15 ? .horizontal : .vertical
                    }
                }

                switch lockedGestureAxis {
                case .horizontal:
                    dismissDragOffset = 0
                    artworkSwipeOffset = dx * 0.48
                case .vertical:
                    artworkSwipeOffset = 0
                    if dy > 0 {
                        dismissDragOffset = dy * 0.88
                    }
                case nil:
                    break
                }
            }
            .onEnded { value in
                let axis = lockedGestureAxis
                lockedGestureAxis = nil

                switch axis {
                case .horizontal:
                    let dx = value.translation.width
                    let predictedX = value.predictedEndTranslation.width
                    if dx < -64 || predictedX < -150 {
                        Haptics.lightImpact()
                        engine.skipToNext()
                    } else if dx > 64 || predictedX > 150 {
                        Haptics.lightImpact()
                        engine.skipToPrevious()
                    }
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.80)) {
                        artworkSwipeOffset = 0
                    }

                case .vertical:
                    let dy = value.translation.height
                    let predictedY = value.predictedEndTranslation.height
                    if dy > 105 || predictedY > 210 {
                        Haptics.lightImpact()
                        dismiss()
                    } else {
                        withAnimation(.spring(response: 0.34, dampingFraction: 0.84)) {
                            dismissDragOffset = 0
                        }
                    }

                case nil:
                    withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                        artworkSwipeOffset = 0
                        dismissDragOffset = 0
                    }
                }
            }
    }

    private func triggerDoubleTapFavorite(for track: EffectiveTrack) {
        let nextFavoritedState = !track.isFavorite
        favoriteBurstIsFavorited = nextFavoritedState
        Haptics.success()
        appState.toggleFavorite(for: track)
        withAnimation(.spring(response: 0.28, dampingFraction: 0.66)) {
            showFavoriteStarBurst = true
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: 680_000_000)
            withAnimation(.easeOut(duration: 0.24)) {
                showFavoriteStarBurst = false
            }
        }
    }

    @ViewBuilder
    private var favoriteStarBurstOverlay: some View {
        if showFavoriteStarBurst {
            ZStack {
                Circle()
                    .fill(.ultraThinMaterial)
                    .frame(width: 84, height: 84)
                    .shadow(color: .black.opacity(0.32), radius: 18, x: 0, y: 8)

                Image(systemName: favoriteBurstIsFavorited ? "star.fill" : "star.slash.fill")
                    .font(.system(size: 36, weight: .bold))
                    .foregroundStyle(favoriteBurstIsFavorited ? AuricTheme.appleMusicRed : .white.opacity(0.88))
            }
            .transition(.scale(scale: 0.55).combined(with: .opacity))
            .allowsHitTesting(false)
        }
    }

    // MARK: - Mode 1: Unified Primary Artwork Layout (Single Deterministic Full-Screen Coordinate System)

    private func immersiveArtworkPrimaryLayout(
        track: EffectiveTrack,
        screenWidth: CGFloat,
        fullHeight: CGFloat,
        safeTop: CGFloat,
        safeBottom: CGFloat
    ) -> some View {
        let resolvedURL = appState.bookmarkManager.resolveTrackURL(for: track.raw)
        let folderPath = appState.albums.first(where: { $0.id == track.raw.albumId })?.folderPath
        let cornerRadius: CGFloat = 12
        let hasCustomArt = (track.overrideRecord?.customArtworkKey?.isEmpty == false)

        return VStack(spacing: 0) {
            // 1. Unified Upper Artwork Stage (occupies exact space from physical y = 0 down to Track Title)
            // In Full-Bleed Poster mode (.immersiveHero), the poster extends 72pt past stageH behind the Track Title & Artist row
            // so the optical dissolve melts seamlessly behind the typography just like Apple Music.
            GeometryReader { stageGeo in
                let stageW = max(240, stageGeo.size.width)
                let stageH = max(220, stageGeo.size.height)
                let topSafeClearance = safeTop + 32
                let availableCardZoneHeight = max(168, stageH - topSafeClearance - 16)
                let fullBleedPosterHeight = stageH + 72

                ZStack(alignment: .top) {
                    switch appState.nowPlayingCoverStyle {
                    case .immersiveHero:
                        AppleMusicImmersiveHeroArtworkView(
                            artworkKey: track.artworkKey,
                            audioFileURL: resolvedURL,
                            albumTitle: track.album,
                            albumFolderPath: folderPath,
                            artistName: track.albumArtist.isEmpty ? track.artist : track.albumArtist,
                            trackTitle: track.title,
                            hasCustomUserArtwork: hasCustomArt,
                            palette: palette,
                            isPlaying: engine.isPlaying,
                            containerWidth: stageW,
                            heroHeight: fullBleedPosterHeight,
                            safeTopInset: safeTop
                        )
                        .frame(width: stageW, height: fullBleedPosterHeight, alignment: .top)
                        .offset(x: artworkSwipeOffset)
                        .overlay(alignment: .center) {
                            favoriteStarBurstOverlay
                                .offset(y: -20)
                        }

                    case .floatingCard:
                        let cardSide = max(180, min(stageW - 56, availableCardZoneHeight))
                        VStack(spacing: 0) {
                            Spacer(minLength: 6)
                            MotionArtworkView(
                                artworkKey: track.artworkKey,
                                audioFileURL: resolvedURL,
                                albumTitle: track.album,
                                albumFolderPath: folderPath,
                                artistName: track.albumArtist.isEmpty ? track.artist : track.albumArtist,
                                trackTitle: track.title,
                                hasCustomUserArtwork: hasCustomArt,
                                cornerRadius: cornerRadius,
                                showShadow: true,
                                ambientShadowColor: palette.primary,
                                isPlaying: engine.isPlaying,
                                scalesWhenPaused: appState.scaleArtworkWhenPaused
                            )
                            .frame(width: cardSide, height: cardSide)
                            .overlay { favoriteStarBurstOverlay }
                            .offset(x: artworkSwipeOffset)
                            Spacer(minLength: 6)
                        }
                        .padding(.top, topSafeClearance)
                        .frame(width: stageW, height: stageH, alignment: .center)

                    case .compactFramed:
                        let framedSide = max(164, min(stageW - 92, availableCardZoneHeight - 28))
                        let outerRadius = cornerRadius + 8
                        VStack(spacing: 0) {
                            Spacer(minLength: 8)
                            ZStack {
                                RoundedRectangle(cornerRadius: outerRadius, style: .continuous)
                                    .fill(Color.white.opacity(0.09))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: outerRadius, style: .continuous)
                                            .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.8)
                                    )
                                    .frame(width: framedSide + 20, height: framedSide + 20)
                                    .shadow(color: Color.black.opacity(0.34), radius: 22, x: 0, y: 12)

                                MotionArtworkView(
                                    artworkKey: track.artworkKey,
                                    audioFileURL: resolvedURL,
                                    albumTitle: track.album,
                                    albumFolderPath: folderPath,
                                    artistName: track.albumArtist.isEmpty ? track.artist : track.albumArtist,
                                    trackTitle: track.title,
                                    hasCustomUserArtwork: hasCustomArt,
                                    cornerRadius: cornerRadius,
                                    showShadow: false,
                                    isPlaying: engine.isPlaying,
                                    scalesWhenPaused: false
                                )
                                .frame(width: framedSide, height: framedSide)
                                .overlay { favoriteStarBurstOverlay }
                            }
                            .scaleEffect(appState.scaleArtworkWhenPaused ? (engine.isPlaying ? 1.0 : 0.82) : 1.0)
                            .animation(reduceMotion ? nil : .spring(response: 0.44, dampingFraction: 0.76), value: engine.isPlaying)
                            .offset(x: artworkSwipeOffset)
                            Spacer(minLength: 8)
                        }
                        .padding(.top, topSafeClearance)
                        .frame(width: stageW, height: stageH, alignment: .center)
                    }

                    // Grabber always aligned cleanly below Dynamic Island / Status Bar across all cover styles
                    grabberBar
                        .padding(.top, safeTop + 2)
                }
                .frame(width: stageW, height: stageH, alignment: .top)
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    triggerDoubleTapFavorite(for: track)
                }
                .gesture(axisLockedArtworkCanvasGesture)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .zIndex(0)

            // 2. Balanced Lower Control Deck (Exact Apple Music 28pt Horizontal Alignment)
            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        AppleMusicMarqueeText(
                            text: track.title,
                            font: .system(size: 20, weight: .bold),
                            foregroundStyle: .white
                        )

                        Button {
                            if let matchedArtist = appState.artists.first(where: { $0.name == track.artist || $0.id == track.raw.artistId }) {
                                Haptics.selection()
                                navigateToArtist = matchedArtist
                            } else if let matchedAlbum = appState.albums.first(where: { $0.id == track.raw.albumId || $0.title == track.album }) {
                                Haptics.selection()
                                navigateToAlbum = matchedAlbum
                            }
                        } label: {
                            Text(track.artist)
                                .font(.system(size: 20, weight: .regular))
                                .foregroundStyle(.white.opacity(0.66))
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    trackActionButtons(track: track)
                }
                .padding(.top, 6)
                .padding(.bottom, 16)
                .contentShape(Rectangle())
                .simultaneousGesture(verticalDismissGesture)

                pinnedPlaybackFooter(track: track)
            }
            .padding(.horizontal, 28)
            .padding(.bottom, max(16, safeBottom + 6))
            .zIndex(1)
        }
        .frame(width: screenWidth, height: fullHeight, alignment: .top)
    }

    // MARK: - Mode 2: Inline Synced Lyrics View (Isolated 30Hz Time Leaf)

    private func inlineLyricsSection(track: EffectiveTrack) -> some View {
        VStack(spacing: 12) {
            compactTrackHeader(track: track)

            NowPlayingSyncedLyricsContainer(
                engine: engine,
                document: lyricsDocument,
                syncOffset: lyricsSyncOffset,
                isLoading: isLoadingLyrics,
                onAdjustSyncOffset: { newOffset in
                    let clamped = (max(-5.0, min(5.0, newOffset)) * 20).rounded() / 20
                    lyricsSyncOffset = clamped
                    DefaultLyricsManager.shared.setSyncOffset(clamped, forTrackId: track.id)
                },
                onReloadLyrics: {
                    Task {
                        await reloadCurrentTrackLyrics(track: track)
                    }
                }
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .black, location: 0.05),
                        .init(color: .black, location: 0.90),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
        .padding(.bottom, 6)
    }

    // MARK: - Mode 3: Inline Continue Playing Queue View

    private func inlineQueueSection(track: EffectiveTrack) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            compactTrackHeader(track: track)

            // 4-Pill Mode Strip (Shuffle, Repeat, Continuous Loop, History)
            HStack(spacing: 10) {
                queueModePill(
                    systemName: "shuffle",
                    isActive: engine.isShuffleEnabled,
                    accessibilityLabel: "Shuffle"
                ) {
                    Haptics.selection()
                    engine.toggleShuffle()
                }

                queueModePill(
                    systemName: engine.repeatMode.systemImage,
                    isActive: engine.repeatMode != .off,
                    accessibilityLabel: "Repeat"
                ) {
                    Haptics.selection()
                    engine.cycleRepeatMode()
                }

                queueModePill(
                    systemName: "infinity",
                    isActive: engine.repeatMode == .all,
                    accessibilityLabel: "Autoplay Loop"
                ) {
                    Haptics.selection()
                    engine.repeatMode = (engine.repeatMode == .all) ? .off : .all
                }

                queueModePill(
                    systemName: "clock.arrow.circlepath",
                    isActive: showHistoryInQueue,
                    accessibilityLabel: "Listening History"
                ) {
                    Haptics.selection()
                    withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) {
                        showHistoryInQueue.toggle()
                    }
                }
            }

            // Section Title + Subtitle + Clear Action
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(showHistoryInQueue ? "History" : "Continue Playing")
                        .font(.system(size: 17, weight: .bold))
                        .foregroundStyle(.white)

                    Text(queueSubtitle(track: track))
                        .font(.system(size: 14, weight: .regular))
                        .foregroundStyle(.white.opacity(0.58))
                        .lineLimit(1)
                }

                Spacer()

                if !showHistoryInQueue && !upNextEntries.isEmpty {
                    Button("Clear") {
                        Haptics.selection()
                        withAnimation(.spring(response: 0.30, dampingFraction: 0.84)) {
                            engine.clearUpNext()
                        }
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.76))
                }
            }
            .padding(.top, 2)

            // Transparent Scrollable & Drag-Reorderable Track List
            Group {
                if showHistoryInQueue {
                    if engine.history.isEmpty {
                        ScrollView(.vertical, showsIndicators: false) {
                            inlineQueueEmptyState(
                                icon: "clock",
                                title: "No Recently Played Songs",
                                subtitle: "Songs you listen to will appear here."
                            )
                        }
                    } else {
                        ScrollView(.vertical, showsIndicators: false) {
                            LazyVStack(spacing: 2) {
                                ForEach(Array(engine.history.enumerated()), id: \.offset) { _, item in
                                    inlineQueueTrackRow(
                                        track: item,
                                        queueIndex: nil,
                                        isHistory: true
                                    )
                                }
                            }
                            .padding(.top, 4)
                            .padding(.bottom, 18)
                        }
                    }
                } else {
                    if upNextEntries.isEmpty {
                        ScrollView(.vertical, showsIndicators: false) {
                            inlineQueueEmptyState(
                                icon: "music.note.list",
                                title: "End of Queue",
                                subtitle: "Tap any song or album to queue more music."
                            )
                        }
                    } else {
                        List {
                            ForEach(upNextEntries, id: \.entry.entryId) { item in
                                inlineQueueTrackRow(
                                    track: item.entry.track,
                                    queueIndex: item.queueIndex,
                                    isHistory: false
                                )
                                .listRowInsets(EdgeInsets(top: 1, leading: 0, bottom: 1, trailing: 0))
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                    Button(role: .destructive) {
                                        Haptics.selection()
                                        engine.removeFromQueue(at: IndexSet(integer: item.queueIndex))
                                    } label: {
                                        Label("Remove", systemImage: "trash")
                                    }
                                }
                                .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                    if item.queueIndex > engine.currentIndex + 1 {
                                        Button {
                                            Haptics.selection()
                                            let topIndex = min(engine.queue.count, engine.currentIndex + 1)
                                            engine.moveQueueItem(from: IndexSet(integer: item.queueIndex), to: topIndex)
                                        } label: {
                                            Label("Top", systemImage: "arrow.up.to.line")
                                        }
                                        .tint(AuricTheme.appleMusicRed)
                                    }
                                }
                            }
                            .onMove { sourceOffsets, destinationOffset in
                                let base = max(0, engine.currentIndex + 1)
                                let queueSource = IndexSet(sourceOffsets.map { base + $0 })
                                let queueDestination = base + destinationOffset
                                Haptics.selection()
                                engine.moveQueueItem(from: queueSource, to: queueDestination)
                            }
                            .onDelete { offsets in
                                let base = max(0, engine.currentIndex + 1)
                                let queueOffsets = IndexSet(offsets.map { base + $0 })
                                Haptics.selection()
                                engine.removeFromQueue(at: queueOffsets)
                            }
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                        .scrollIndicators(.hidden)
                    }
                }
            }
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: .clear, location: 0.0),
                        .init(color: .black, location: 0.03),
                        .init(color: .black, location: 0.88),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
        .padding(.bottom, 8)
    }

    private func queueSubtitle(track: EffectiveTrack) -> String {
        if showHistoryInQueue {
            return engine.history.isEmpty ? "Recently played songs" : "\(engine.history.count) songs played"
        }
        if upNextEntries.isEmpty {
            return "From \(track.album)"
        }
        return "From \(track.album) · \(upNextEntries.count) up next"
    }

    private func queueModePill(
        systemName: String,
        isActive: Bool,
        accessibilityLabel: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(isActive ? Color.black.opacity(0.88) : Color.white.opacity(0.88))
                .frame(maxWidth: .infinity)
                .frame(height: 38)
                .background(
                    Capsule()
                        .fill(isActive ? Color.white.opacity(0.88) : Color.white.opacity(0.14))
                )
        }
        .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.94))
        .accessibilityLabel(accessibilityLabel)
    }

    private func inlineQueueTrackRow(
        track: EffectiveTrack,
        queueIndex: Int?,
        isHistory: Bool
    ) -> some View {
        HStack(spacing: 12) {
            Button {
                Haptics.lightImpact()
                if let idx = queueIndex, !isHistory {
                    engine.playQueueItem(at: idx)
                } else {
                    engine.play(track: track)
                }
            } label: {
                HStack(spacing: 12) {
                    ArtworkImageView(artworkKey: track.artworkKey, cornerRadius: 7)
                        .frame(width: 48, height: 48)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        Text(track.artist)
                            .font(.system(size: 14, weight: .regular))
                            .foregroundStyle(.white.opacity(0.62))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let idx = queueIndex, !isHistory {
                Menu {
                    Button {
                        Haptics.selection()
                        let target = min(engine.queue.count, engine.currentIndex + 1)
                        if idx > target {
                            engine.moveQueueItem(from: IndexSet(integer: idx), to: target)
                        }
                    } label: {
                        Label("Move to Top of Queue", systemImage: "arrow.up.to.line")
                    }

                    if idx > engine.currentIndex + 1 {
                        Button {
                            Haptics.selection()
                            engine.moveQueueItem(from: IndexSet(integer: idx), to: idx - 1)
                        } label: {
                            Label("Move Up", systemImage: "arrow.up")
                        }
                    }

                    if idx + 1 < engine.queue.count {
                        Button {
                            Haptics.selection()
                            engine.moveQueueItem(from: IndexSet(integer: idx), to: idx + 2)
                        } label: {
                            Label("Move Down", systemImage: "arrow.down")
                        }
                    }

                    Button {
                        Haptics.lightImpact()
                        appState.toggleFavorite(for: track)
                    } label: {
                        Label(
                            track.isFavorite ? "Undo Favorite" : "Favorite",
                            systemImage: track.isFavorite ? "star.slash" : "star"
                        )
                    }

                    Divider()

                    Button(role: .destructive) {
                        Haptics.selection()
                        withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                            engine.removeFromQueue(at: IndexSet(integer: idx))
                        }
                        appState.showToast("Removed from Queue", systemImage: "minus.circle.fill")
                    } label: {
                        Label("Remove from Queue", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "line.3.horizontal")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(0.46))
                        .frame(width: 42, height: 42)
                        .contentShape(Rectangle())
                }
            } else {
                Menu {
                    Button {
                        Haptics.selection()
                        engine.playNext(track)
                    } label: {
                        Label("Play Next", systemImage: "text.line.first.and.arrowtriangle.forward")
                    }

                    Button {
                        Haptics.selection()
                        engine.addToQueue(track)
                    } label: {
                        Label("Add to Queue", systemImage: "text.line.last.and.arrowtriangle.forward")
                    }
                } label: {
                    Image(systemName: "text.line.first.and.arrowtriangle.forward")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.white.opacity(0.56))
                        .frame(width: 42, height: 42)
                        .contentShape(Rectangle())
                }
            }
        }
        .padding(.vertical, 5)
    }

    private func inlineQueueEmptyState(icon: String, title: String, subtitle: String) -> some View {
        VStack(spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 28, weight: .medium))
                .foregroundStyle(.white.opacity(0.42))
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.82))
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.white.opacity(0.54))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 44)
    }

    // MARK: - Compact Track Header (Shared by Lyrics & Queue Modes, with Morphing Artwork & Drag-to-Dismiss)

    private func compactTrackHeader(track: EffectiveTrack) -> some View {
        HStack(spacing: 12) {
            Button {
                Haptics.selection()
                withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) {
                    lyricsImmersiveFullscreen = false
                    displayMode = .artwork
                }
            } label: {
                HStack(spacing: 12) {
                    ArtworkImageView(artworkKey: track.artworkKey, cornerRadius: 8)
                        .frame(width: 54, height: 54)
                        .shadow(color: .black.opacity(0.28), radius: 8, x: 0, y: 4)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        Text(track.artist)
                            .font(.system(size: 16, weight: .regular))
                            .foregroundStyle(.white.opacity(0.64))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            trackActionButtons(track: track)
        }
        .simultaneousGesture(verticalDismissGesture)
    }

    // MARK: - Clean Borderless Apple Music Favorite (☆) & More Menu (•••)

    private func trackActionButtons(track: EffectiveTrack) -> some View {
        HStack(spacing: 12) {
            Button {
                Haptics.lightImpact()
                appState.toggleFavorite(for: track)
            } label: {
                Image(systemName: track.isFavorite ? "star.fill" : "star")
                    .font(.system(size: 20, weight: .medium))
                    .foregroundStyle(track.isFavorite ? Color.white : Color.white.opacity(0.88))
                    .frame(width: 34, height: 38)
                    .contentShape(Rectangle())
            }
            .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.84))
            .accessibilityLabel(track.isFavorite ? "Undo Favorite" : "Favorite")

            Menu {
                Section {
                    Button {
                        showAddToPlaylistSheet = true
                    } label: {
                        Label("Add to a Playlist...", systemImage: "text.badge.plus")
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
                        showTrackInfoSheet = true
                    } label: {
                        Label("View Credits & Info", systemImage: "info.circle")
                    }

                    if let fileURL = appState.bookmarkManager.resolveTrackURL(for: track.raw) {
                        ShareLink(item: fileURL) {
                            Label("Share Song...", systemImage: "square.and.arrow.up")
                        }
                    }
                }

                if displayMode == .lyrics {
                    Section("Lyrics") {
                        Button {
                            Haptics.selection()
                            withAnimation(.spring(response: 0.34, dampingFraction: 0.86)) {
                                lyricsImmersiveFullscreen.toggle()
                            }
                        } label: {
                            Label(
                                lyricsImmersiveFullscreen ? "Show Playback Controls" : "Full-Screen Lyrics",
                                systemImage: lyricsImmersiveFullscreen ? "rectangle.bottomthird.inset.filled" : "arrow.up.left.and.arrow.down.right"
                            )
                        }

                        Menu {
                            ForEach(LyricsDisplayType.allCases) { mode in
                                Button {
                                    Haptics.selection()
                                    appState.lyricsDisplayType = mode
                                } label: {
                                    HStack {
                                        Label(mode.displayName, systemImage: mode.systemImage)
                                        if appState.lyricsDisplayType == mode {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        } label: {
                            Label("Lyrics Style", systemImage: "textformat.size")
                        }

                        Menu {
                            Button {
                                Haptics.selection()
                                let clamped = (max(-5.0, min(5.0, lyricsSyncOffset - 0.25)) * 20).rounded() / 20
                                lyricsSyncOffset = clamped
                                DefaultLyricsManager.shared.setSyncOffset(clamped, forTrackId: track.id)
                            } label: {
                                Label("Earlier (−0.25s)", systemImage: "minus")
                            }

                            Button {
                                Haptics.selection()
                                let clamped = (max(-5.0, min(5.0, lyricsSyncOffset + 0.25)) * 20).rounded() / 20
                                lyricsSyncOffset = clamped
                                DefaultLyricsManager.shared.setSyncOffset(clamped, forTrackId: track.id)
                            } label: {
                                Label("Later (+0.25s)", systemImage: "plus")
                            }

                            if abs(lyricsSyncOffset) >= 0.01 {
                                Button {
                                    Haptics.selection()
                                    lyricsSyncOffset = 0
                                    DefaultLyricsManager.shared.setSyncOffset(0, forTrackId: track.id)
                                } label: {
                                    Label("Reset Timing (0.00s)", systemImage: "arrow.counterclockwise")
                                }
                            }
                        } label: {
                            Label(
                                abs(lyricsSyncOffset) < 0.01 ? "Lyrics Sync Offset" : String(format: "Sync Offset (%+.2fs)", lyricsSyncOffset),
                                systemImage: "timer"
                            )
                        }

                        Button {
                            Task {
                                await reloadCurrentTrackLyrics(track: track)
                            }
                        } label: {
                            Label("Reload Lyrics", systemImage: "arrow.clockwise")
                        }
                    }
                }

                Section {
                    Menu {
                        ForEach(NowPlayingCoverStyle.allCases) { style in
                            Button {
                                Haptics.selection()
                                withAnimation(.spring(response: 0.38, dampingFraction: 0.84)) {
                                    appState.nowPlayingCoverStyle = style
                                }
                            } label: {
                                HStack {
                                    Label(style.displayName, systemImage: style.systemImage)
                                    if appState.nowPlayingCoverStyle == style {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        Label("Cover Style", systemImage: appState.nowPlayingCoverStyle.systemImage)
                    }

                    Button {
                        showQualitySheet = true
                    } label: {
                        Label("Audio Quality & Signal Path", systemImage: "waveform")
                    }

                    Button {
                        showEqualizerSheet = true
                    } label: {
                        Label("Equalizer", systemImage: "slider.vertical.3")
                    }

                    Button {
                        showSleepTimerSheet = true
                    } label: {
                        Label(
                            engine.sleepTimerOption == .off
                                ? "Sleep Timer"
                                : "Sleep Timer · \(engine.sleepTimerOption.rawValue)",
                            systemImage: "moon.zzz"
                        )
                    }
                }

                Section {
                    Button(role: .destructive) {
                        showRemoveFromLibraryConfirmation = true
                    } label: {
                        Label("Delete from Library...", systemImage: "trash")
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.88))
                    .frame(width: 34, height: 38)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("More Options")
        }
    }

    // MARK: - Pinned Unified Playback Footer (Scrubber + Transport + Volume + Bottom Bar)

    private func pinnedPlaybackFooter(track: EffectiveTrack) -> some View {
        VStack(spacing: 20) {
            // Isolated 30Hz Scrubber + Timestamps + Quality / Sleep Timer Badge
            NowPlayingScrubberSectionView(
                appState: appState,
                track: track,
                onShowQualitySheet: { showQualitySheet = true },
                onShowSleepTimerSheet: { showSleepTimerSheet = true }
            )

            // Authentic Apple Music Transport Controls
            HStack(spacing: 50) {
                Button {
                    Haptics.lightImpact()
                    engine.skipToPrevious()
                } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 60, height: 60)
                        .contentShape(Rectangle())
                }
                .buttonStyle(AppleMusicTransportButtonStyle(haloDiameter: 60, scaleAmount: 0.84))
                .accessibilityLabel("Previous Track")

                Button {
                    Haptics.mediumImpact()
                    engine.togglePlayPause()
                } label: {
                    Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 44, weight: .bold))
                        .foregroundStyle(.white)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 72, height: 66)
                        .contentShape(Rectangle())
                }
                .buttonStyle(AppleMusicTransportButtonStyle(haloDiameter: 72, scaleAmount: 0.86))
                .accessibilityLabel(engine.isPlaying ? "Pause" : "Play")

                Button {
                    Haptics.lightImpact()
                    engine.skipToNext()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 60, height: 60)
                        .contentShape(Rectangle())
                }
                .buttonStyle(AppleMusicTransportButtonStyle(haloDiameter: 60, scaleAmount: 0.84))
                .accessibilityLabel("Next Track")
            }

            // Knobless Expanding Hardware Volume Bar
            InteractiveVolumeBar()

            // Minimal 3-Icon Bottom Bar (Lyrics / AirPlay / Inline Queue)
            bottomActionToolbar
        }
    }

    private var bottomActionToolbar: some View {
        HStack {
            Button {
                Haptics.selection()
                withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
                    if displayMode == .lyrics {
                        lyricsImmersiveFullscreen = false
                        displayMode = .artwork
                    } else {
                        lyricsImmersiveFullscreen = false
                        displayMode = .lyrics
                    }
                }
            } label: {
                let isActive = (displayMode == .lyrics)
                Image(systemName: isActive ? "quote.bubble.fill" : "quote.bubble")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(isActive ? Color.black.opacity(0.86) : Color.white.opacity(0.72))
                    .frame(width: 48, height: 42)
                    .background(
                        Circle()
                            .fill(isActive ? Color.white.opacity(0.88) : Color.clear)
                            .frame(width: 40, height: 40)
                    )
                    .contentShape(Rectangle())
            }
            .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.90))
            .accessibilityLabel("Lyrics")

            Spacer()

            AirPlayRoutePickerButton()
                .frame(width: 48, height: 42)
                .contentShape(Rectangle())
                .accessibilityLabel("AirPlay and Audio Output")

            Spacer()

            Button {
                Haptics.selection()
                withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
                    lyricsImmersiveFullscreen = false
                    displayMode = (displayMode == .queue) ? .artwork : .queue
                }
            } label: {
                let isActive = (displayMode == .queue)
                let badgeIcon: String? = {
                    if engine.repeatMode != .off {
                        return engine.repeatMode.systemImage
                    } else if engine.isShuffleEnabled {
                        return "shuffle"
                    }
                    return nil
                }()

                ZStack {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(isActive ? Color.black.opacity(0.86) : Color.white.opacity(0.72))

                    if let badgeIcon, !isActive {
                        ZStack {
                            Circle()
                                .fill(Color.white.opacity(0.28))
                                .frame(width: 16, height: 16)
                            Image(systemName: badgeIcon)
                                .font(.system(size: 8, weight: .bold))
                                .foregroundStyle(.white)
                        }
                        .offset(x: 11, y: -9)
                    }
                }
                .frame(width: 48, height: 42)
                .background(
                    Circle()
                        .fill(isActive ? Color.white.opacity(0.88) : Color.clear)
                        .frame(width: 40, height: 40)
                )
                .contentShape(Rectangle())
            }
            .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.90))
            .accessibilityLabel("Playing Next")
        }
        .padding(.horizontal, 18)
    }

    // MARK: - Empty State

    private var emptyNowPlayingView: some View {
        VStack(spacing: 16) {
            Image(systemName: "music.note")
                .font(.system(size: 54, weight: .light))
                .foregroundStyle(.white.opacity(0.45))

            Text("Not Playing")
                .font(.title2.bold())
                .foregroundStyle(.white)

            Text("Choose a song from your library to begin listening.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.65))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)

            Button {
                dismiss()
            } label: {
                Text("Done")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 10)
                    .auricGlassCapsule(clear: true, interactive: true)
            }
            .buttonStyle(.plain)
            .padding(.top, 8)
        }
    }

    // MARK: - Async Palette & Lyrics Loader

    private func loadPaletteAndLyrics() async {
        guard let track = currentTrack else {
            palette = .defaultAuric
            lyricsDocument = nil
            lyricsSyncOffset = 0
            return
        }

        lyricsSyncOffset = DefaultLyricsManager.shared.syncOffset(forTrackId: track.id)

        let extracted = await ArtworkCache.shared.palette(forKey: track.artworkKey)
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.7)) {
            palette = extracted
        }

        isLoadingLyrics = true
        let fileURL = appState.bookmarkManager.resolveTrackURL(for: track.raw)
        let fetched = await DefaultLyricsManager.shared.resolveLyrics(for: track, fileURL: fileURL)
        if engine.currentTrack?.id == track.id {
            lyricsDocument = fetched
            isLoadingLyrics = false
        }
    }

    private func reloadCurrentTrackLyrics(track: EffectiveTrack) async {
        isLoadingLyrics = true
        let fileURL = appState.bookmarkManager.resolveTrackURL(for: track.raw)
        let fetched = await DefaultLyricsManager.shared.reloadLyrics(for: track, fileURL: fileURL)
        if engine.currentTrack?.id == track.id {
            lyricsDocument = fetched
            isLoadingLyrics = false
        }
    }
}

// MARK: - Isolated Leaf Views (Eliminate Full-View Re-Evaluations During Playback)

private struct NowPlayingReactiveBackdrop: View {
    let palette: ArtworkPalette
    let artworkKey: String?
    let engine: AudioPlayerEngine

    var body: some View {
        DynamicArtworkBackdropView(
            palette: palette,
            artworkKey: artworkKey,
            isPlaying: engine.isPlaying
        )
    }
}

private struct NowPlayingSyncedLyricsContainer: View {
    let engine: AudioPlayerEngine
    let document: LyricsDocument?
    let syncOffset: TimeInterval
    let isLoading: Bool
    let onAdjustSyncOffset: (TimeInterval) -> Void
    let onReloadLyrics: () -> Void

    var body: some View {
        LyricsView(
            document: document,
            currentTime: engine.currentTime,
            isPlaying: engine.isPlaying,
            outputLatency: engine.outputLatency,
            syncOffset: syncOffset,
            isLoading: isLoading,
            onSeek: { time in
                engine.seek(to: time)
            },
            onAdjustSyncOffset: onAdjustSyncOffset,
            onReloadLyrics: onReloadLyrics
        )
    }
}

private struct NowPlayingScrubberSectionView: View {
    let appState: AppState
    let track: EffectiveTrack
    let onShowQualitySheet: () -> Void
    let onShowSleepTimerSheet: () -> Void

    @State private var scrubbingTime: TimeInterval?
    @State private var scrubRateLabel: String?

    private var engine: AudioPlayerEngine { appState.audioEngine }

    private var activeTime: TimeInterval {
        scrubbingTime ?? engine.currentTime
    }

    private var isScrubbing: Bool {
        scrubbingTime != nil
    }

    private var qualityBadgeTitle: String {
        if track.isHiRes {
            return "Hi-Res Lossless"
        } else if track.isLossless {
            return "Lossless"
        } else {
            return track.codec.uppercased()
        }
    }

    var body: some View {
        VStack(spacing: 4) {
            CustomInteractiveScrubber(
                currentTime: engine.currentTime,
                duration: max(1, engine.duration),
                loopStart: engine.abLoopStart,
                loopEnd: engine.abLoopEnd,
                onSeek: { newTime in
                    engine.seek(to: newTime)
                },
                onScrubbingChanged: { previewTime in
                    scrubbingTime = previewTime
                },
                onScrubRateChanged: { rate in
                    scrubRateLabel = rate
                }
            )

            ZStack {
                HStack {
                    Text(Formatters.formatDuration(activeTime))
                    Spacer()
                    Text(Formatters.formatRemainingDuration(activeTime, total: engine.duration))
                }
                .font(.system(size: 12, weight: .semibold).monospacedDigit())
                .foregroundStyle(.white.opacity(isScrubbing ? 0.92 : 0.56))

                if let scrubRateLabel, isScrubbing {
                    Text(scrubRateLabel)
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.92))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 2.5)
                        .background(Color.white.opacity(0.18), in: Capsule())
                        .transition(.opacity)
                } else if engine.abLoopStart != nil {
                    Button {
                        Haptics.selection()
                        if engine.abLoopEnd == nil {
                            engine.setABLoopEnd()
                        } else {
                            engine.clearABLoop()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "repeat.circle.fill")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(AuricTheme.hiResGold)
                            Text(engine.abLoopEnd == nil ? "A Set · Tap for B" : "A–B Loop")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.88))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.15), in: Capsule())
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else if let remaining = engine.sleepTimerRemainingSeconds, remaining > 0 {
                    Button {
                        onShowSleepTimerSheet()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "moon.zzz.fill")
                                .font(.system(size: 9))
                            Text(Formatters.formatDuration(remaining))
                                .monospacedDigit()
                        }
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.84))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .background(Color.white.opacity(0.14), in: Capsule())
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                } else if appState.showQualityBadgeInNowPlaying {
                    Button {
                        Haptics.lightImpact()
                        onShowQualitySheet()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "waveform")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(track.isHiRes ? AuricTheme.hiResGold : .white.opacity(0.74))
                            Text(qualityBadgeTitle)
                                .font(.system(size: 10.5, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.82))

                            if !engine.bitPerfectMode && engine.eqEnabled {
                                Text("· EQ")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(AuricTheme.hiResGold)
                            }
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3.5)
                        .background(
                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                .fill(Color.white.opacity(0.13))
                        )
                        .frame(minHeight: 26)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.94))
                }
            }
            .offset(y: isScrubbing ? 3 : 0)
            .animation(.spring(response: 0.24, dampingFraction: 0.78), value: isScrubbing)
        }
    }
}

// MARK: - Live Stereo L/R Level & Peak Meter Component

private struct LiveStereoLevelMeterView: View {
    let engine: AudioPlayerEngine

    private func dbText(for linear: Float) -> String {
        guard linear > 0.0005 else { return "-∞ dB" }
        let db = 20.0 * log10(Double(min(1.0, linear)))
        return String(format: "%+.1f dB", max(-60.0, db))
    }

    var body: some View {
        VStack(spacing: 10) {
            channelBar(label: "L", level: engine.currentLeftLevel, peak: engine.currentPeakLevel)
            channelBar(label: "R", level: engine.currentRightLevel, peak: engine.currentPeakLevel)
        }
        .padding(.vertical, 4)
    }

    private func channelBar(label: String, level: Float, peak: Float) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.caption.weight(.bold).monospaced())
                .foregroundStyle(.secondary)
                .frame(width: 14, alignment: .leading)

            GeometryReader { geo in
                let w = geo.size.width
                let fillW = w * CGFloat(min(1.0, max(0.0, level)))
                let peakX = w * CGFloat(min(1.0, max(0.0, peak)))

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.primary.opacity(0.10))
                        .frame(height: 7)

                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [
                                    AuricTheme.bitPerfectGreen,
                                    AuricTheme.hiResGold,
                                    AuricTheme.appleMusicRed
                                ],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(0, fillW), height: 7)

                    if peak > 0.02 {
                        Capsule()
                            .fill(Color.primary.opacity(0.75))
                            .frame(width: 2, height: 9)
                            .offset(x: min(w - 2, max(0, peakX)))
                    }
                }
                .frame(height: 12)
            }
            .frame(height: 12)

            Text(dbText(for: level))
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 54, alignment: .trailing)
        }
    }
}

// MARK: - 3-Stage Audio Quality & Signal Path Inspector Sheet

struct QualityDetailSheetView: View {
    @Bindable var appState: AppState
    var onOpenEqualizer: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    private var engine: AudioPlayerEngine { appState.audioEngine }

    private func verificationTint(_ verification: BitPerfectVerification) -> Color {
        switch verification {
        case .bitPerfect:
            return AuricTheme.bitPerfectGreen
        case .losslessDirect:
            return AuricTheme.hiResGold
        case .compromised:
            return AuricTheme.appleMusicRed
        }
    }

    var body: some View {
        let sp = engine.signalPath
        let statusTint = verificationTint(sp.verification)

        NavigationStack {
            List {
                if let track = engine.currentTrack {
                    // Header Card: Track + Verification Status
                    Section {
                        HStack(spacing: 14) {
                            ArtworkImageView(artworkKey: track.artworkKey, cornerRadius: 10)
                                .frame(width: 58, height: 58)
                            VStack(alignment: .leading, spacing: 4) {
                                Text(track.title)
                                    .font(.headline)
                                    .lineLimit(1)
                                Text(track.artist)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)

                                HStack(spacing: 6) {
                                    Circle()
                                        .fill(statusTint)
                                        .frame(width: 7, height: 7)
                                    Text(sp.verification.badgeText)
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(statusTint)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    } footer: {
                        Text(sp.verification.headline)
                    }

                    // Live Stereo Level & Peak Telemetry
                    Section("Live Stereo Output Level") {
                        LiveStereoLevelMeterView(engine: engine)
                    }

                    // Stage 1: Source File
                    Section("1. Source File") {
                        LabeledContent("Format", value: sp.source.codec.uppercased())
                        LabeledContent("Sample Rate", value: Formatters.formatSampleRate(sp.source.sampleRate))
                        if let depth = sp.source.bitDepth {
                            LabeledContent("Bit Depth", value: "\(depth)-bit")
                        }
                        if let bitrate = sp.source.bitrateKbps {
                            LabeledContent("Bitrate", value: "\(bitrate) kbps")
                        }
                        LabeledContent("Channels", value: sp.source.channels == 1 ? "Mono (1 ch)" : "Stereo (\(sp.source.channels) ch)")
                    }

                    // Stage 2: Auric 64-Bit Audio Engine
                    Section("2. Auric 64-Bit Audio Engine") {
                        Toggle(isOn: $appState.audioEngine.bitPerfectMode) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Bit-Perfect Direct Mode")
                                Text("Bypasses EQ, Sound Check, Balance & Crossfade")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .tint(AuricTheme.bitPerfectGreen)

                        LabeledContent("Processing Rate", value: Formatters.formatSampleRate(sp.engine.processingSampleRate))
                        LabeledContent("Mixer Gain", value: sp.engine.mixerUnityGain ? "Unity (0.0 dB)" : String(format: "%+.1f dB", sp.engine.appliedReplayGainDb))
                        LabeledContent("Parametric EQ", value: sp.engine.eqActive ? sp.engine.eqPresetName : "Bypassed")
                        if abs(sp.engine.stereoBalance) > 0.005 {
                            LabeledContent("Stereo Balance", value: String(format: "%+.0f%%", sp.engine.stereoBalance * 100))
                        }
                        LabeledContent("Track Transition", value: sp.engine.crossfadeActive ? "Dual-Deck Crossfade" : (sp.engine.gaplessActive ? "Zero-Gap Pre-Schedule" : "Standard"))

                        if let onOpenEqualizer {
                            Button {
                                Haptics.selection()
                                onOpenEqualizer()
                            } label: {
                                Label("Open 6-Band Parametric Equalizer", systemImage: "slider.vertical.3")
                                    .foregroundStyle(AuricTheme.appleMusicRed)
                            }
                        }
                    }

                    // Stage 3: Hardware Output Route
                    Section("3. Hardware Output Route") {
                        LabeledContent("Output Device", value: sp.output.routeName)
                        LabeledContent("Interface", value: sp.output.portTypeDescription)
                        LabeledContent("DAC Sample Rate", value: Formatters.formatSampleRate(sp.output.hardwareSampleRate))
                        LabeledContent("Hardware Latency", value: String(format: "%.1f ms", sp.output.outputLatencyMs))
                        LabeledContent("I/O Buffer Size", value: String(format: "%.0f ms", sp.output.ioBufferDurationMs))
                    }
                }
            }
            .navigationTitle("Signal Path")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .auricSheetPresentation()
    }
}

// MARK: - Sleep Timer Sheet

struct SleepTimerSheetView: View {
    @Bindable var appState: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(SleepTimerOption.allCases) { option in
                    Button {
                        Haptics.selection()
                        appState.audioEngine.setSleepTimer(option)
                        dismiss()
                    } label: {
                        HStack {
                            Text(option.rawValue)
                                .foregroundStyle(.primary)
                            Spacer()
                            if appState.audioEngine.sleepTimerOption == option {
                                Image(systemName: "checkmark")
                                    .fontWeight(.semibold)
                                    .foregroundStyle(AuricTheme.appleMusicRed)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Sleep Timer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium])
        .auricSheetPresentation()
    }
}
