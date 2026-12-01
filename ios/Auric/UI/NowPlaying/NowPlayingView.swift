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
        if let keyWindow = scenes.flatMap(\.windows).first(where: \.isKeyWindow) {
            return keyWindow.safeAreaInsets
        }
        return UIEdgeInsets(top: 54, left: 0, bottom: 34, right: 0)
    }

    private var engine: AudioPlayerEngine { appState.audioEngine }

    private var currentTrack: EffectiveTrack? {
        engine.currentTrack
    }

    private var upNextEntries: [(queueIndex: Int, track: EffectiveTrack)] {
        guard !engine.queue.isEmpty else { return [] }
        let start = max(0, engine.currentIndex + 1)
        guard start < engine.queue.count else { return [] }
        return (start ..< engine.queue.count).map { idx in
            (queueIndex: idx, track: engine.queue[idx])
        }
    }

    var body: some View {
        ZStack {
            // Safe-area probe (never ignores safe area) keeps top/bottom insets exact on rotation & all iPhones
            Color.clear
                .background(
                    GeometryReader { safeGeo in
                        Color.clear
                            .onAppear {
                                if safeGeo.safeAreaInsets.top > 0 {
                                    safeAreaTopInset = safeGeo.safeAreaInsets.top
                                }
                                safeAreaBottomInset = safeGeo.safeAreaInsets.bottom
                            }
                            .onChange(of: safeGeo.safeAreaInsets.top) { _, newTop in
                                if newTop > 0 { safeAreaTopInset = newTop }
                            }
                            .onChange(of: safeGeo.safeAreaInsets.bottom) { _, newBottom in
                                safeAreaBottomInset = newBottom
                            }
                    }
                )
                .allowsHitTesting(false)

            // Unified full-display canvas spanning physical (0, 0) to (screenWidth, fullHeight)
            GeometryReader { fullGeo in
                let screenWidth = max(320, fullGeo.size.width)
                let fullHeight = max(560, fullGeo.size.height)
                let safeTop = safeAreaTopInset
                let safeBottom = safeAreaBottomInset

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
                                    pinnedPlaybackFooter(track: track)
                                }
                                .padding(.horizontal, 24)
                                .padding(.bottom, max(14, safeBottom + 6))
                                .frame(width: screenWidth, height: fullHeight, alignment: .top)
                            case .queue:
                                VStack(spacing: 0) {
                                    grabberBar
                                        .padding(.top, safeTop + 2)
                                    inlineQueueSection(track: track)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                                    pinnedPlaybackFooter(track: track)
                                }
                                .padding(.horizontal, 24)
                                .padding(.bottom, max(14, safeBottom + 6))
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
        }
        .preferredColorScheme(.dark)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = appState.keepScreenAwakeInNowPlaying
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
        .onChange(of: appState.keepScreenAwakeInNowPlaying) { _, keepAwake in
            UIApplication.shared.isIdleTimerDisabled = keepAwake
        }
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
    }

    // MARK: - Subtle Top Grabber (Supports Tap & Vertical Drag-to-Dismiss in All Modes)

    private var grabberBar: some View {
        Button {
            Haptics.lightImpact()
            dismiss()
        } label: {
            Capsule()
                .fill(Color.white.opacity(0.42))
                .frame(width: 40, height: 5)
                .frame(maxWidth: .infinity, minHeight: 34)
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

    // MARK: - Mode 1: Unified Primary Artwork Layout (Single Deterministic Coordinate System)

    private func immersiveArtworkPrimaryLayout(
        track: EffectiveTrack,
        screenWidth: CGFloat,
        fullHeight: CGFloat,
        safeTop: CGFloat,
        safeBottom: CGFloat
    ) -> some View {
        let resolvedURL = appState.bookmarkManager.resolveTrackURL(for: track.raw)
        let folderPath = appState.albums.first(where: { $0.id == track.raw.albumId })?.folderPath
        let cornerRadius = appState.coverCornerRadiusPreset.radiusPoints
        let hasCustomArt = (track.overrideRecord?.customArtworkKey?.isEmpty == false)
        let useCircleButtons = (appState.nowPlayingActionButtonStyle == .translucentCircles)

        return VStack(spacing: 0) {
            // 1. Unified Upper Artwork Stage (occupies exact space from physical y = 0 down to Track Title)
            GeometryReader { stageGeo in
                let stageW = max(240, stageGeo.size.width)
                let stageH = max(220, stageGeo.size.height)
                let topSafeClearance = safeTop + 38
                let safeStageHeight = max(168, stageH - topSafeClearance - 14)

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
                            heroHeight: stageH
                        )
                        .frame(width: stageW, height: stageH, alignment: .top)
                        .offset(x: artworkSwipeOffset)
                        .overlay { favoriteStarBurstOverlay }

                    case .floatingCard:
                        let cardSide = max(180, min(stageW - 48, safeStageHeight))
                        VStack(spacing: 0) {
                            Spacer(minLength: topSafeClearance)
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
                            Spacer(minLength: 14)
                        }
                        .frame(width: stageW, height: stageH)

                    case .compactFramed:
                        let framedSide = max(164, min(stageW - 88, safeStageHeight - 28))
                        let outerRadius = cornerRadius + 8
                        VStack(spacing: 0) {
                            Spacer(minLength: topSafeClearance)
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
                            .scaleEffect(appState.scaleArtworkWhenPaused ? (engine.isPlaying ? 1.0 : 0.90) : 1.0)
                            .animation(reduceMotion ? nil : .spring(response: 0.44, dampingFraction: 0.76), value: engine.isPlaying)
                            .offset(x: artworkSwipeOffset)
                            Spacer(minLength: 14)
                        }
                        .frame(width: stageW, height: stageH)
                    }

                    // Grabber always aligned cleanly below Dynamic Island / Status Bar across all cover styles
                    grabberBar
                        .padding(.top, safeTop + 2)
                }
                .frame(width: stageW, height: stageH, alignment: .top)
                .clipped()
                .contentShape(Rectangle())
                .onTapGesture(count: 2) {
                    if appState.doubleTapArtworkToFavorite {
                        triggerDoubleTapFavorite(for: track)
                    }
                }
                .gesture(axisLockedArtworkCanvasGesture)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // 2. Balanced Lower Control Deck (Track Title & Artist + Scrubber + Transport + Volume + Bottom Bar)
            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        AppleMusicMarqueeText(
                            text: track.title,
                            font: .system(size: 22, weight: .bold),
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
                                .font(.system(size: 19, weight: .regular))
                                .foregroundStyle(.white.opacity(0.76))
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, minHeight: 26, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }

                    trackActionButtons(track: track, enclosedInCircles: useCircleButtons)
                }
                .padding(.top, 8)
                .padding(.bottom, 12)
                .contentShape(Rectangle())
                .simultaneousGesture(verticalDismissGesture)

                pinnedPlaybackFooter(track: track)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, max(14, safeBottom + 6))
        }
        .frame(width: screenWidth, height: fullHeight, alignment: .top)
    }

    // MARK: - Mode 2: Inline Synced Lyrics View (Isolated 30Hz Time Leaf)

    private func inlineLyricsSection(track: EffectiveTrack) -> some View {
        VStack(spacing: 14) {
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
                        .init(color: .black, location: 0.06),
                        .init(color: .black, location: 0.90),
                        .init(color: .clear, location: 1.0)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
        }
        .padding(.bottom, 10)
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
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(.white)

                    Text(queueSubtitle(track: track))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.white.opacity(0.56))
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

            // Transparent Scrollable Track List
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 2) {
                    if showHistoryInQueue {
                        if engine.history.isEmpty {
                            inlineQueueEmptyState(
                                icon: "clock",
                                title: "No Recently Played Songs",
                                subtitle: "Songs you listen to will appear here."
                            )
                        } else {
                            ForEach(Array(engine.history.enumerated()), id: \.offset) { _, item in
                                inlineQueueTrackRow(
                                    track: item,
                                    queueIndex: nil,
                                    isHistory: true
                                )
                            }
                        }
                    } else {
                        if upNextEntries.isEmpty {
                            inlineQueueEmptyState(
                                icon: "music.note.list",
                                title: "End of Queue",
                                subtitle: "Tap any song or album to queue more music."
                            )
                        } else {
                            ForEach(upNextEntries, id: \.queueIndex) { entry in
                                inlineQueueTrackRow(
                                    track: entry.track,
                                    queueIndex: entry.queueIndex,
                                    isHistory: false
                                )
                            }
                        }
                    }
                }
                .padding(.top, 4)
                .padding(.bottom, 18)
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
                .frame(height: 36)
                .background(
                    Capsule()
                        .fill(isActive ? Color.white.opacity(0.88) : Color.white.opacity(0.15))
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
                engine.play(track: track, inQueue: engine.queue)
            } label: {
                HStack(spacing: 12) {
                    ArtworkImageView(artworkKey: track.artworkKey, cornerRadius: 7)
                        .frame(width: 46, height: 46)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        Text(track.artist)
                            .font(.system(size: 13, weight: .regular))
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
                Button {
                    Haptics.selection()
                    engine.playNext(track)
                } label: {
                    Image(systemName: "text.line.first.and.arrowtriangle.forward")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(.white.opacity(0.56))
                        .frame(width: 42, height: 42)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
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
                    displayMode = .artwork
                }
            } label: {
                HStack(spacing: 12) {
                    ArtworkImageView(artworkKey: track.artworkKey, cornerRadius: 8)
                        .frame(width: 48, height: 48)
                        .shadow(color: .black.opacity(0.28), radius: 8, x: 0, y: 4)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.white)
                            .lineLimit(1)

                        Text(track.artist)
                            .font(.system(size: 14, weight: .regular))
                            .foregroundStyle(.white.opacity(0.66))
                            .lineLimit(1)
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            trackActionButtons(
                track: track,
                enclosedInCircles: appState.nowPlayingActionButtonStyle == .translucentCircles
            )
        }
        .simultaneousGesture(verticalDismissGesture)
    }

    // MARK: - Clean Apple Music Favorite (☆) & Structured More Menu (•••)

    private func trackActionButtons(track: EffectiveTrack, enclosedInCircles: Bool = false) -> some View {
        let skipSec = appState.skipIntervalSeconds.rawValue

        return HStack(spacing: enclosedInCircles ? 10 : 8) {
            Button {
                Haptics.lightImpact()
                appState.toggleFavorite(for: track)
            } label: {
                Image(systemName: track.isFavorite ? "star.fill" : "star")
                    .font(.system(size: enclosedInCircles ? 15 : 21, weight: enclosedInCircles ? .semibold : .medium))
                    .foregroundStyle(track.isFavorite ? (enclosedInCircles ? .white : AuricTheme.appleMusicRed) : .white.opacity(0.92))
                    .frame(width: 44, height: 44)
                    .background {
                        if enclosedInCircles {
                            Circle()
                                .fill(track.isFavorite ? AuricTheme.appleMusicRed.opacity(0.88) : Color.white.opacity(0.16))
                                .frame(width: 36, height: 36)
                        }
                    }
                    .contentShape(Rectangle())
            }
            .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.86))
            .accessibilityLabel(track.isFavorite ? "Undo Favorite" : "Favorite")

            Menu {
                Section {
                    Button {
                        Haptics.lightImpact()
                        appState.toggleFavorite(for: track)
                    } label: {
                        Label(
                            track.isFavorite ? "Undo Favorite" : "Favorite",
                            systemImage: track.isFavorite ? "star.slash" : "star"
                        )
                    }

                    Button {
                        Haptics.selection()
                        engine.seekRelative(by: -TimeInterval(skipSec))
                    } label: {
                        Label("Rewind \(skipSec) Seconds", systemImage: "gobackward.\(skipSec)")
                    }

                    Button {
                        Haptics.selection()
                        engine.seekRelative(by: TimeInterval(skipSec))
                    } label: {
                        Label("Fast-Forward \(skipSec) Seconds", systemImage: "goforward.\(skipSec)")
                    }

                    if let fileURL = appState.bookmarkManager.resolveTrackURL(for: track.raw) {
                        ShareLink(item: fileURL) {
                            Label("Share Song...", systemImage: "square.and.arrow.up")
                        }
                    }
                }

                Section {
                    Button {
                        showTrackInfoSheet = true
                    } label: {
                        Label("View Credits & Info", systemImage: "info.circle")
                    }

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
                }

                Section("Audio & Playback Tools") {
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

                    Menu {
                        Button {
                            Haptics.selection()
                            engine.setABLoopStart()
                        } label: {
                            Label(
                                engine.abLoopStart.map { "Loop Start (A): \(Formatters.formatDuration($0))" } ?? "Set Loop Start (A)",
                                systemImage: "a.circle"
                            )
                        }

                        Button {
                            Haptics.selection()
                            engine.setABLoopEnd()
                        } label: {
                            Label(
                                engine.abLoopEnd.map { "Loop End (B): \(Formatters.formatDuration($0))" } ?? "Set Loop End (B)",
                                systemImage: "b.circle"
                            )
                        }

                        if engine.abLoopStart != nil || engine.abLoopEnd != nil {
                            Divider()
                            Button(role: .destructive) {
                                Haptics.selection()
                                engine.clearABLoop()
                            } label: {
                                Label("Clear A–B Loop", systemImage: "xmark.circle")
                            }
                        }
                    } label: {
                        Label(
                            engine.isABLoopActive ? "A–B Section Loop (Active)" : "A–B Section Loop",
                            systemImage: engine.isABLoopActive ? "repeat.circle.fill" : "repeat.circle"
                        )
                    }
                }

                Section("Player Customization") {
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

                    if appState.nowPlayingCoverStyle == .immersiveHero {
                        Menu {
                            ForEach(HeroArtworkScalingMode.allCases) { mode in
                                Button {
                                    Haptics.selection()
                                    withAnimation(.snappy(duration: 0.25)) {
                                        appState.heroArtworkScalingMode = mode
                                    }
                                } label: {
                                    HStack {
                                        Label(mode.displayName, systemImage: mode.systemImage)
                                        if appState.heroArtworkScalingMode == mode {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                            }
                        } label: {
                            Label("Hero Framing", systemImage: appState.heroArtworkScalingMode.systemImage)
                        }
                    }

                    Menu {
                        ForEach(NowPlayingBackdropStyle.allCases) { style in
                            Button {
                                Haptics.selection()
                                withAnimation(.easeInOut(duration: 0.35)) {
                                    appState.nowPlayingBackdropStyle = style
                                }
                            } label: {
                                HStack {
                                    Label(style.displayName, systemImage: style.systemImage)
                                    if appState.nowPlayingBackdropStyle == style {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        Label("Backdrop Style", systemImage: appState.nowPlayingBackdropStyle.systemImage)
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
                        Label("Lyrics Mode", systemImage: appState.lyricsDisplayType.systemImage)
                    }

                    Menu {
                        ForEach(AnimatedArtworkSourceMode.allCases) { mode in
                            Button {
                                Haptics.selection()
                                appState.animatedArtworkSourceMode = mode
                            } label: {
                                HStack {
                                    Label(mode.displayName, systemImage: mode.systemImage)
                                    if appState.animatedArtworkSourceMode == mode {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                        }
                    } label: {
                        Label("Animated Artwork", systemImage: appState.animatedArtworkSourceMode.systemImage)
                    }
                }

                Section {
                    Button {
                        Haptics.selection()
                        engine.toggleShuffle()
                    } label: {
                        Label(
                            engine.isShuffleEnabled ? "Turn Off Shuffle" : "Shuffle Queue",
                            systemImage: "shuffle"
                        )
                    }

                    Button {
                        Haptics.selection()
                        engine.cycleRepeatMode()
                    } label: {
                        Label(
                            "Repeat: \(engine.repeatMode.label)",
                            systemImage: engine.repeatMode.systemImage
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
                    .font(.system(size: enclosedInCircles ? 15 : 21, weight: .bold))
                    .foregroundStyle(.white.opacity(0.92))
                    .frame(width: 44, height: 44)
                    .background {
                        if enclosedInCircles {
                            Circle()
                                .fill(Color.white.opacity(0.16))
                                .frame(width: 36, height: 36)
                        }
                    }
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("More Options")
        }
    }

    // MARK: - Pinned Unified Playback Footer (Scrubber + Transport + Volume + Bottom Bar)

    private func pinnedPlaybackFooter(track: EffectiveTrack) -> some View {
        let skipSec = appState.skipIntervalSeconds.rawValue
        let showSkipBtns = appState.showSkipButtonsInNowPlaying

        return VStack(spacing: 18) {
            // Isolated 30Hz Scrubber + Timestamps + Quality / A-B Loop / Sleep Timer Badge
            NowPlayingScrubberSectionView(
                appState: appState,
                track: track,
                onShowQualitySheet: { showQualitySheet = true },
                onShowSleepTimerSheet: { showSleepTimerSheet = true }
            )

            // Authentic Apple Music Transport Controls with Optional ±Skip Interval Buttons
            HStack(spacing: showSkipBtns ? 20 : 48) {
                if showSkipBtns {
                    Button {
                        Haptics.selection()
                        engine.seekRelative(by: -TimeInterval(skipSec))
                    } label: {
                        Image(systemName: "gobackward.\(skipSec)")
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.84))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.86))
                    .accessibilityLabel("Rewind \(skipSec) Seconds")
                }

                Button {
                    Haptics.lightImpact()
                    engine.skipToPrevious()
                } label: {
                    Image(systemName: "backward.fill")
                        .font(.system(size: showSkipBtns ? 28 : 32, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: showSkipBtns ? 56 : 64, height: 64)
                        .contentShape(Rectangle())
                }
                .buttonStyle(AppleMusicTransportButtonStyle(haloDiameter: showSkipBtns ? 56 : 62, scaleAmount: 0.84))
                .accessibilityLabel("Previous Track")

                Button {
                    Haptics.mediumImpact()
                    engine.togglePlayPause()
                } label: {
                    Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: showSkipBtns ? 42 : 46, weight: .bold))
                        .foregroundStyle(.white)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: showSkipBtns ? 70 : 76, height: 70)
                        .contentShape(Rectangle())
                }
                .buttonStyle(AppleMusicTransportButtonStyle(haloDiameter: showSkipBtns ? 70 : 76, scaleAmount: 0.86))
                .accessibilityLabel(engine.isPlaying ? "Pause" : "Play")

                Button {
                    Haptics.lightImpact()
                    engine.skipToNext()
                } label: {
                    Image(systemName: "forward.fill")
                        .font(.system(size: showSkipBtns ? 28 : 32, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: showSkipBtns ? 56 : 64, height: 64)
                        .contentShape(Rectangle())
                }
                .buttonStyle(AppleMusicTransportButtonStyle(haloDiameter: showSkipBtns ? 56 : 62, scaleAmount: 0.84))
                .accessibilityLabel("Next Track")

                if showSkipBtns {
                    Button {
                        Haptics.selection()
                        engine.seekRelative(by: TimeInterval(skipSec))
                    } label: {
                        Image(systemName: "goforward.\(skipSec)")
                            .font(.system(size: 21, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.84))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.86))
                    .accessibilityLabel("Fast-Forward \(skipSec) Seconds")
                }
            }

            // Knobless Expanding Hardware Volume Bar
            InteractiveVolumeBar()

            // Minimal 3-Icon Bottom Bar (Lyrics / AirPlay / Inline Queue with Official Repeat/Shuffle Corner Badge)
            HStack {
                Button {
                    Haptics.selection()
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
                        displayMode = (displayMode == .lyrics) ? .artwork : .lyrics
                    }
                } label: {
                    let isActive = (displayMode == .lyrics)
                    Image(systemName: isActive ? "quote.bubble.fill" : "quote.bubble")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(isActive ? Color.black.opacity(0.86) : Color.white.opacity(0.75))
                        .frame(width: 54, height: 44)
                        .background(
                            Capsule()
                                .fill(isActive ? Color.white.opacity(0.88) : Color.clear)
                                .frame(width: 46, height: 36)
                        )
                        .contentShape(Rectangle())
                }
                .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.90))
                .accessibilityLabel("Lyrics")

                Spacer()

                AirPlayRoutePickerButton()
                    .frame(width: 54, height: 44)
                    .contentShape(Rectangle())
                    .accessibilityLabel("AirPlay and Audio Output")

                Spacer()

                Button {
                    Haptics.selection()
                    withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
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
                            .foregroundStyle(isActive ? Color.black.opacity(0.86) : Color.white.opacity(0.75))

                        if let badgeIcon, !isActive {
                            ZStack {
                                Circle()
                                    .fill(Color.white.opacity(0.28))
                                    .frame(width: 17, height: 17)
                                Image(systemName: badgeIcon)
                                    .font(.system(size: 8.5, weight: .bold))
                                    .foregroundStyle(.white)
                            }
                            .offset(x: 11, y: -9)
                        }
                    }
                    .frame(width: 54, height: 44)
                    .background(
                        Capsule()
                            .fill(isActive ? Color.white.opacity(0.88) : Color.clear)
                            .frame(width: 46, height: 36)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.90))
                .accessibilityLabel("Playing Next")
            }
            .padding(.horizontal, 18)
        }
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
                        HStack(spacing: 5) {
                            if engine.signalPath.verification.isBitPerfect {
                                Circle()
                                    .fill(AuricTheme.bitPerfectGreen)
                                    .frame(width: 5.5, height: 5.5)
                            } else {
                                Image(systemName: "waveform")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundStyle(track.isHiRes ? AuricTheme.hiResGold : .white.opacity(0.76))
                            }
                            Text(qualityBadgeTitle)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(.white.opacity(0.80))

                            if !engine.bitPerfectMode && engine.eqEnabled {
                                Text("· EQ")
                                    .font(.system(size: 9.5, weight: .bold))
                                    .foregroundStyle(AuricTheme.hiResGold)
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3.5)
                        .background(Color.white.opacity(0.11), in: Capsule())
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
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
