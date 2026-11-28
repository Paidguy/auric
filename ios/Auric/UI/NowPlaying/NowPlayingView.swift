import SwiftUI

struct NowPlayingView: View {
    @Bindable var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var dragOffset: CGFloat = 0
    @State private var showSignalPathSheet = false
    @State private var showEqualizerSheet = false
    @State private var showQueueSheet = false
    @State private var showAddToPlaylistSheet = false
    @State private var showTrackInfoSheet = false
    @State private var isFullScreenLyricsActive = false
    @State private var palette: ArtworkPalette = .defaultAuric

    private var engine: AudioPlayerEngine { appState.audioEngine }
    private var track: EffectiveTrack? { engine.currentTrack }
    private var currentTrackURL: URL? {
        guard let raw = track?.raw else { return nil }
        return appState.bookmarkManager.resolveTrackURL(for: raw)
    }

    var body: some View {
        ZStack {
            DynamicArtworkBackdropView(
                palette: palette,
                artworkKey: track?.artworkKey,
                isPlaying: engine.isPlaying,
                style: appState.backdropStyle
            )

            if appState.animatedArtworkEnabled && appState.animatedBackdropEnabled,
               let track {
                MotionArtworkView(
                    artworkKey: track.artworkKey,
                    audioFileURL: currentTrackURL,
                    albumTitle: track.album,
                    albumFolderPath: nil,
                    cornerRadius: 0,
                    showShadow: false,
                    allowAnimation: true
                )
                .blur(radius: 40)
                .opacity(0.35)
                .ignoresSafeArea()
            }

            VStack(spacing: 0) {
                topBar
                    .padding(.horizontal, 20)
                    .padding(.top, 12)
                    .padding(.bottom, 6)

                if isFullScreenLyricsActive {
                    lyricsModeHeader
                        .padding(.horizontal, 24)
                        .padding(.bottom, 8)

                    if let lyricsDoc = appState.currentLyrics {
                        AppleStyleLyricsView(
                            document: lyricsDoc,
                            appState: appState,
                            palette: palette
                        )
                    } else {
                        NoLyricsPlaceholderView(appState: appState)
                    }
                } else {
                    Spacer(minLength: 4)

                    artworkSection

                    Spacer(minLength: 8)

                    if appState.visualizerStyle != .off {
                        LiveSpectrumVisualizerView(
                            isPlaying: engine.isPlaying,
                            style: appState.visualizerStyle,
                            accentColor: appState.accentColor.color
                        )
                        .padding(.horizontal, 36)
                        .padding(.bottom, 8)
                    }

                    if appState.nowPlayingLayout == .audiophileConsole {
                        audiophileSignalConsoleStrip
                            .padding(.horizontal, 24)
                            .padding(.bottom, 10)
                    } else if appState.nowPlayingLayout == .classicStudio,
                              let lyricsDoc = appState.currentLyrics,
                              !lyricsDoc.lines.isEmpty {
                        CompactLyricsPreviewCard(
                            document: lyricsDoc,
                            playbackTime: max(0, engine.currentTime - engine.outputLatency)
                        ) {
                            Haptics.selection()
                            withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) {
                                isFullScreenLyricsActive = true
                            }
                        }
                        .padding(.horizontal, 28)
                        .padding(.bottom, 10)
                    }

                    trackHeaderSection
                        .padding(.horizontal, 28)
                }

                scrubberSection
                    .padding(.horizontal, 28)
                    .padding(.top, isFullScreenLyricsActive ? 6 : 14)

                transportSection
                    .padding(.horizontal, 28)
                    .padding(.top, isFullScreenLyricsActive ? 12 : 18)

                if !isFullScreenLyricsActive && appState.nowPlayingLayout != .minimalistCanvas {
                    volumeSection
                        .padding(.horizontal, 28)
                        .padding(.top, 14)
                }

                bottomAccessoryRow
                    .padding(.horizontal, 28)
                    .padding(.top, 14)
                    .padding(.bottom, 18)
            }
        }
        .offset(y: max(0, dragOffset))
        .simultaneousGesture(
            DragGesture(minimumDistance: 12)
                .onChanged { value in
                    if value.translation.height > 0 && abs(value.translation.height) > abs(value.translation.width) {
                        dragOffset = value.translation.height
                    }
                }
                .onEnded { value in
                    if value.translation.height > 120 || value.predictedEndTranslation.height > 260 {
                        Haptics.lightImpact()
                        dismiss()
                    } else {
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                            dragOffset = 0
                        }
                    }
                }
        )
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showSignalPathSheet) {
            SignalPathSheetView(snapshot: engine.signalPath)
        }
        .sheet(isPresented: $showEqualizerSheet) {
            EqualizerSheetView(appState: appState)
        }
        .sheet(isPresented: $showQueueSheet) {
            NowPlayingQueueSheet(appState: appState)
        }
        .sheet(isPresented: $showAddToPlaylistSheet) {
            if let track {
                AddToPlaylistSheetView(track: track, appState: appState)
            }
        }
        .sheet(isPresented: $showTrackInfoSheet) {
            if let track {
                TrackInfoSheetView(track: track, appState: appState)
            }
        }
        .task(id: track?.id) {
            palette = await ArtworkCache.shared.palette(forKey: track?.artworkKey)
            await appState.loadLyricsForCurrentTrack()
        }
    }

    private var topBar: some View {
        HStack(alignment: .center) {
            Button {
                Haptics.lightImpact()
                dismiss()
            } label: {
                Image(systemName: "chevron.down")
                    .font(.system(size: 19, weight: .bold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss Now Playing")

            if engine.sleepTimerOption != .off {
                HStack(spacing: 5) {
                    Image(systemName: "moon.zzz.fill")
                        .font(.caption2)
                    if let rem = engine.sleepTimerRemainingSeconds {
                        Text(Formatters.formatDuration(rem))
                            .font(.caption2.monospacedDigit())
                    } else {
                        Text("End of Track")
                            .font(.caption2)
                    }
                }
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 9)
                .padding(.vertical, 4)
                .background(Capsule().fill(.white.opacity(0.18)))
            }

            Spacer()

            Button {
                Haptics.lightImpact()
                dismiss()
            } label: {
                Capsule()
                    .fill(Color.white.opacity(0.35))
                    .frame(width: 42, height: 5)
                    .frame(width: 60, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss Now Playing")

            Spacer()

            Menu {
                if let track {
                    Button {
                        showAddToPlaylistSheet = true
                    } label: {
                        Label("Add to Playlist...", systemImage: "music.note.list")
                    }

                    Button {
                        showTrackInfoSheet = true
                    } label: {
                        Label("Track Info & Online Metadata", systemImage: "info.circle")
                    }

                    Button {
                        Haptics.lightImpact()
                        appState.toggleFavorite(for: track)
                    } label: {
                        Label(
                            track.isFavorite ? "Remove from Favorites" : "Favorite",
                            systemImage: track.isFavorite ? "star.slash" : "star"
                        )
                    }
                }

                Divider()

                Button {
                    showEqualizerSheet = true
                } label: {
                    Label("Parametric EQ & Audio DSP...", systemImage: "slider.vertical.3")
                }

                Menu {
                    ForEach(NowPlayingLayoutStyle.allCases) { layout in
                        Button {
                            Haptics.selection()
                            appState.nowPlayingLayout = layout
                        } label: {
                            HStack {
                                Text(layout.displayName)
                                if appState.nowPlayingLayout == layout {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    Label("Player Layout", systemImage: "rectangle.3.group")
                }

                Menu {
                    ForEach(SleepTimerOption.allCases) { opt in
                        Button {
                            Haptics.selection()
                            engine.setSleepTimer(opt)
                        } label: {
                            HStack {
                                Text(opt.rawValue)
                                if engine.sleepTimerOption == opt {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                } label: {
                    Label("Sleep Timer", systemImage: "moon.zzz")
                }
            } label: {
                Image(systemName: "ellipsis.circle.fill")
                    .font(.system(size: 24))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("More Track Options")
        }
    }

    private var lyricsModeHeader: some View {
        HStack(spacing: 12) {
            ArtworkImageView(artworkKey: track?.artworkKey, cornerRadius: 8)
                .frame(width: 46, height: 46)
                .onTapGesture {
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) {
                        isFullScreenLyricsActive = false
                    }
                }

            VStack(alignment: .leading, spacing: 2) {
                Text(track?.title ?? "Not Playing")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(track?.artist ?? "")
                    .font(.subheadline)
                    .foregroundStyle(.white.opacity(0.7))
                    .lineLimit(1)
            }

            Spacer()

            if let track {
                Button {
                    Haptics.lightImpact()
                    appState.toggleFavorite(for: track)
                } label: {
                    Image(systemName: track.isFavorite ? "star.fill" : "star")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(track.isFavorite ? appState.accentColor.color : .white.opacity(0.75))
                        .frame(width: 38, height: 38)
                        .background(Circle().fill(.white.opacity(0.12)))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var artworkSection: some View {
        LivingAnimatedCoverView(
            artworkKey: track?.artworkKey,
            audioFileURL: currentTrackURL,
            albumTitle: track?.album,
            albumFolderPath: nil,
            isPlaying: engine.isPlaying,
            style: appState.artworkMotionStyle,
            palette: palette,
            cornerRadius: appState.artworkCornerStyle.cornerRadius,
            enable3DTouchTilt: appState.enable3DTouchTilt
        )
    }

    private var audiophileSignalConsoleStrip: some View {
        Button {
            Haptics.lightImpact()
            engine.refreshSignalPath()
            showSignalPathSheet = true
        } label: {
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("SOURCE")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.5))
                    Text("\(track?.codec ?? "PCM") · \(Formatters.formatSampleRate(track?.sampleRate ?? 44_100))")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Image(systemName: "arrow.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.35))

                Spacer(minLength: 4)

                VStack(alignment: .leading, spacing: 2) {
                    Text("ENGINE")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.5))
                    Text(engine.bitPerfectMode ? "Bit-Perfect 1.0x" : (engine.eqEnabled ? "6-Band EQ (\(engine.eqPreset.rawValue))" : "Float32 Mixer"))
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(engine.bitPerfectMode ? AuricTheme.bitPerfectGreen : AuricTheme.hiResGold)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                Image(systemName: "arrow.right")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white.opacity(0.35))

                Spacer(minLength: 4)

                VStack(alignment: .trailing, spacing: 2) {
                    Text("OUTPUT DAC")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.5))
                    Text(engine.signalPath.output.routeName)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.white.opacity(0.10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
                    )
            )
        }
        .buttonStyle(.plain)
    }

    private var trackHeaderSection: some View {
        HStack(alignment: .center, spacing: 14) {
            VStack(alignment: .leading, spacing: 4) {
                Text(track?.title ?? "Not Playing")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Text(track?.artist ?? "Select a track to begin")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
            }

            Spacer()

            if let track {
                Button {
                    Haptics.lightImpact()
                    appState.toggleFavorite(for: track)
                } label: {
                    Image(systemName: track.isFavorite ? "star.fill" : "star")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(track.isFavorite ? appState.accentColor.color : .white.opacity(0.75))
                        .frame(width: 44, height: 44)
                        .background(Circle().fill(.white.opacity(0.12)))
                }
                .buttonStyle(ScaleTouchButtonStyle())
                .accessibilityLabel(track.isFavorite ? "Remove from Favorites" : "Add to Favorites")
            }
        }
    }

    private var scrubberSection: some View {
        VStack(spacing: 8) {
            CustomInteractiveScrubber(
                currentTime: engine.currentTime,
                duration: engine.duration,
                accentColor: appState.accentColor.color,
                style: appState.scrubberStyle,
                trackSeed: track?.id ?? 1,
                onSeek: { targetTime in
                    Haptics.selection()
                    engine.seek(to: targetTime)
                }
            )

            HStack {
                Text(Formatters.formatDuration(engine.currentTime))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.65))

                Spacer()

                if let track {
                    QualityBadgeButton(
                        badgeText: track.qualityBadge,
                        isHiRes: track.isHiRes,
                        isBitPerfect: engine.signalPath.verification.isBitPerfect
                    ) {
                        engine.refreshSignalPath()
                        showSignalPathSheet = true
                    }
                }

                Spacer()

                Text(Formatters.formatRemainingDuration(
                    engine.currentTime,
                    total: engine.duration
                ))
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .foregroundStyle(.white.opacity(0.65))
            }
        }
    }

    private var transportSection: some View {
        HStack {
            Button {
                Haptics.selection()
                engine.toggleShuffle()
            } label: {
                Image(systemName: "shuffle")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(engine.isShuffleEnabled ? appState.accentColor.color : .white.opacity(0.6))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Shuffle")

            Spacer()

            Button {
                Haptics.lightImpact()
                engine.skipToPrevious()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .contentShape(Rectangle())
            }
            .buttonStyle(ScaleTouchButtonStyle())
            .accessibilityLabel("Previous")

            Spacer()

            Button {
                Haptics.mediumImpact()
                engine.togglePlayPause()
            } label: {
                ZStack {
                    Circle()
                        .fill(Color.white)
                        .frame(width: 68, height: 68)
                        .shadow(color: Color.black.opacity(0.25), radius: 8, x: 0, y: 3)

                    Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                        .font(.system(size: 30, weight: .bold))
                        .foregroundStyle(Color.black)
                        .offset(x: engine.isPlaying ? 0 : 2)
                }
            }
            .buttonStyle(ScaleTouchButtonStyle())
            .accessibilityLabel(engine.isPlaying ? "Pause" : "Play")

            Spacer()

            Button {
                Haptics.lightImpact()
                engine.skipToNext()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .contentShape(Rectangle())
            }
            .buttonStyle(ScaleTouchButtonStyle())
            .accessibilityLabel("Next")

            Spacer()

            Button {
                Haptics.selection()
                engine.cycleRepeatMode()
            } label: {
                Image(systemName: engine.repeatMode.systemImage)
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(engine.repeatMode != .off ? appState.accentColor.color : .white.opacity(0.6))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Repeat")
        }
    }

    private var volumeSection: some View {
        HStack(spacing: 14) {
            Image(systemName: "speaker.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.6))
                .frame(width: 28, height: 38)

            SystemVolumeSlider()
                .frame(height: 38)

            Image(systemName: "speaker.wave.3.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.white.opacity(0.6))
                .frame(width: 28, height: 38)
        }
    }

    private var bottomAccessoryRow: some View {
        HStack {
            Button {
                Haptics.selection()
                withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) {
                    isFullScreenLyricsActive.toggle()
                }
            } label: {
                Image(systemName: "quote.bubble.fill")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(isFullScreenLyricsActive ? appState.accentColor.color : .white.opacity(0.82))
                    .frame(width: 44, height: 44)
                    .background(
                        Circle()
                            .fill(isFullScreenLyricsActive ? .white.opacity(0.18) : .clear)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Lyrics")

            Spacer()

            Button {
                Haptics.lightImpact()
                showEqualizerSheet = true
            } label: {
                Image(systemName: "slider.vertical.3")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle((!engine.bitPerfectMode && engine.eqEnabled) ? appState.accentColor.color : .white.opacity(0.82))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Equalizer & Audio DSP")

            Spacer()

            Button {
                Haptics.lightImpact()
                engine.refreshSignalPath()
                showSignalPathSheet = true
            } label: {
                Image(systemName: "point.3.connected.trianglepath.dotted")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(engine.signalPath.verification.isBitPerfect ? AuricTheme.bitPerfectGreen : .white.opacity(0.8))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Signal Path")

            Spacer()

            AirPlayRoutePickerButton()
                .frame(width: 44, height: 44)

            Spacer()

            Button {
                Haptics.lightImpact()
                showQueueSheet = true
            } label: {
                Image(systemName: "list.bullet")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Up Next Queue")
        }
    }
}

// MARK: - Mornye-Style No Lyrics Placeholder with Online LRCLIB Search Trigger

struct NoLyricsPlaceholderView: View {
    @Bindable var appState: AppState
    @State private var showOnlineSearchSheet = false

    var body: some View {
        VStack(spacing: 16) {
            Spacer()
            Image(systemName: "quote.bubble")
                .font(.system(size: 44, weight: .light))
                .foregroundStyle(.white.opacity(0.6))

            Text("No Lyrics Found")
                .font(.title3.bold())
                .foregroundStyle(.white)

            Text("Add a sidecar .ttml or .lrc file in the same folder, embed LYRICS/USLT tags, or search LRCLIB online below.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.7))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)

            if let track = appState.audioEngine.currentTrack {
                Button {
                    Haptics.lightImpact()
                    showOnlineSearchSheet = true
                } label: {
                    Label("Search Online Lyrics (LRCLIB)", systemImage: "magnifyingglass")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 12)
                        .background(Capsule().fill(appState.accentColor.color))
                }
                .buttonStyle(.plain)
                .sheet(isPresented: $showOnlineSearchSheet) {
                    OnlineLyricsSearchSheet(track: track, appState: appState)
                }
            }
            Spacer()
        }
    }
}

// MARK: - Mornye-Style 6-Band Parametric Equalizer & DSP Studio Sheet

struct EqualizerSheetView: View {
    @Bindable var appState: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var engine = appState.audioEngine
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    // Bit-Perfect Bypass Banner
                    VStack(alignment: .leading, spacing: 10) {
                        Toggle(isOn: $engine.bitPerfectMode) {
                            HStack(spacing: 10) {
                                Image(systemName: engine.bitPerfectMode ? "checkmark.seal.fill" : "waveform.path.ecg")
                                    .foregroundStyle(engine.bitPerfectMode ? AuricTheme.bitPerfectGreen : appState.accentColor.color)
                                    .font(.title3)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Bit-Perfect Hardware Lock")
                                        .font(.headline)
                                    Text(engine.bitPerfectMode ? "All DSP bypassed · Unity gain (1.0)" : "Custom DSP active · 32-bit float mixer")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .padding(16)
                    .auricGlassCard(cornerRadius: 18)

                    // 6-Band Parametric Equalizer Card
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Toggle("6-Band Parametric EQ", isOn: $engine.eqEnabled)
                                .font(.headline)
                                .disabled(engine.bitPerfectMode)
                        }

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(EQPreset.allCases) { preset in
                                    let isSelected = engine.eqPreset == preset
                                    Button {
                                        Haptics.selection()
                                        engine.eqPreset = preset
                                    } label: {
                                        Text(preset.rawValue)
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(isSelected ? .white : .primary)
                                            .padding(.horizontal, 12)
                                            .padding(.vertical, 7)
                                            .background(
                                                Capsule()
                                                    .fill(isSelected ? appState.accentColor.color : Color.secondary.opacity(0.14))
                                            )
                                    }
                                    .buttonStyle(.plain)
                                    .disabled(engine.bitPerfectMode || !engine.eqEnabled)
                                }
                            }
                        }

                        // Preamp Gain Slider
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Preamp Gain")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(String(format: "%+.1f dB", engine.preampGainDb))
                                    .font(.caption.monospacedDigit().weight(.bold))
                                    .foregroundStyle(appState.accentColor.color)
                            }
                            Slider(value: $engine.preampGainDb, in: -12.0 ... 6.0, step: 0.5)
                                .disabled(engine.bitPerfectMode || !engine.eqEnabled)
                        }

                        Divider()

                        // 6 Vertical Band Controls
                        let currentGains = engine.activeEQGainsDb
                        HStack(spacing: 8) {
                            ForEach(0 ..< 6, id: \.self) { idx in
                                let gainVal = idx < currentGains.count ? currentGains[idx] : 0.0
                                VStack(spacing: 8) {
                                    Text(String(format: "%+.1f", gainVal))
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundStyle(gainVal == 0 ? .secondary : appState.accentColor.color)

                                    VerticalBandSlider(
                                        value: Binding(
                                            get: { idx < engine.activeEQGainsDb.count ? engine.activeEQGainsDb[idx] : 0.0 },
                                            set: { newVal in engine.updateEQBand(index: idx, gainDb: newVal) }
                                        ),
                                        accentColor: appState.accentColor.color,
                                        isEnabled: !engine.bitPerfectMode && engine.eqEnabled
                                    )
                                    .frame(height: 150)

                                    Text(EQPreset.bandFrequenciesLabels[idx])
                                        .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                        .padding(.vertical, 6)

                        HStack {
                            Button("Flatten All Bands (0 dB)") {
                                Haptics.selection()
                                engine.eqPreset = .flat
                                engine.preampGainDb = 0.0
                            }
                            .font(.caption.weight(.semibold))
                            .disabled(engine.bitPerfectMode || !engine.eqEnabled)

                            Spacer()
                        }
                    }
                    .padding(16)
                    .auricGlassCard(cornerRadius: 18)
                    .opacity(engine.bitPerfectMode ? 0.55 : 1.0)

                    // ReplayGain & AutoMix / Crossfade
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Loudness & Transitions")
                            .font(.headline)

                        Toggle("ReplayGain Normalization", isOn: $engine.replayGainEnabled)
                            .disabled(engine.bitPerfectMode)

                        Toggle("Gapless Sample Pre-Scheduling", isOn: $engine.gaplessEnabled)

                        Toggle("AutoMix Crossfade", isOn: $engine.crossfadeEnabled)
                            .disabled(engine.bitPerfectMode)

                        if !engine.bitPerfectMode && engine.crossfadeEnabled {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text("Crossfade Duration")
                                        .font(.caption)
                                    Spacer()
                                    Text(String(format: "%.0f s", engine.crossfadeSeconds))
                                        .font(.caption.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                                Slider(value: $engine.crossfadeSeconds, in: 1 ... 12, step: 1)
                            }
                        }
                    }
                    .padding(16)
                    .auricGlassCard(cornerRadius: 18)
                }
                .padding(20)
            }
            .navigationTitle("Equalizer & Audio DSP")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.large])
    }
}

struct VerticalBandSlider: View {
    @Binding var value: Float
    let accentColor: Color
    let isEnabled: Bool

    var body: some View {
        GeometryReader { geo in
            let height = max(20, geo.size.height)
            // Map [-12, +12] to [0, 1] from bottom to top
            let normalized = CGFloat((value + 12.0) / 24.0)
            let clampedNorm = min(1.0, max(0.0, normalized))
            let knobY = height * (1.0 - clampedNorm)
            let centerY = height * 0.5

            ZStack(alignment: .top) {
                Capsule()
                    .fill(Color.secondary.opacity(0.20))
                    .frame(width: 6, height: height)

                // Zero dB center tick
                Rectangle()
                    .fill(Color.secondary.opacity(0.45))
                    .frame(width: 16, height: 1)
                    .offset(y: centerY)

                // Active gain fill from center
                let fillHeight = abs(knobY - centerY)
                let fillTop = min(knobY, centerY)
                Capsule()
                    .fill(isEnabled ? accentColor : Color.secondary)
                    .frame(width: 6, height: max(2, fillHeight))
                    .offset(y: fillTop)

                Circle()
                    .fill(Color.white)
                    .frame(width: 18, height: 18)
                    .shadow(color: .black.opacity(0.25), radius: 3, x: 0, y: 1)
                    .overlay(Circle().stroke(isEnabled ? accentColor : .secondary, lineWidth: 2))
                    .offset(y: max(0, min(height - 18, knobY - 9)))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        guard isEnabled else { return }
                        let frac = 1.0 - min(1.0, max(0.0, gesture.location.y / height))
                        let rawDb = Float(frac * 24.0 - 12.0)
                        let stepped = (rawDb * 2.0).rounded() / 2.0
                        if stepped != value {
                            value = stepped
                        }
                    }
            )
        }
    }
}

struct NowPlayingQueueSheet: View {
    @Bindable var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab: QueueTab = .upNext

    enum QueueTab: String, CaseIterable, Identifiable {
        case upNext = "Playing Next"
        case history = "History"

        var id: String { rawValue }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Picker("Queue Mode", selection: $selectedTab) {
                    ForEach(QueueTab.allCases) { tab in
                        Text(tab.rawValue).tag(tab)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 20)
                .padding(.vertical, 10)

                switch selectedTab {
                case .upNext:
                    upNextList
                case .history:
                    historyList
                }
            }
            .navigationTitle("Queue")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if selectedTab == .upNext && appState.audioEngine.queue.count > 1 {
                        EditButton()
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if selectedTab == .upNext && appState.audioEngine.queue.count > 1 {
                        Button("Clear") {
                            appState.audioEngine.clearUpNext()
                        }
                        .foregroundStyle(.red)
                    }
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
    }

    private var upNextList: some View {
        List {
            if appState.audioEngine.queue.isEmpty {
                ContentUnavailableView("Queue is Empty", systemImage: "music.note.list")
            } else {
                ForEach(Array(appState.audioEngine.queue.enumerated()), id: \.element.id) { index, item in
                    Button {
                        appState.audioEngine.play(track: item, inQueue: appState.audioEngine.queue)
                    } label: {
                        HStack(spacing: 12) {
                            ArtworkImageView(artworkKey: item.artworkKey, cornerRadius: 6)
                                .frame(width: 42, height: 42)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.subheadline.weight(index == appState.audioEngine.currentIndex ? .bold : .regular))
                                    .foregroundStyle(index == appState.audioEngine.currentIndex ? appState.accentColor.color : .primary)
                                    .lineLimit(1)
                                Text(item.artist)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if index == appState.audioEngine.currentIndex {
                                Image(systemName: "speaker.wave.2.fill")
                                    .font(.caption)
                                    .foregroundStyle(appState.accentColor.color)
                            } else {
                                Text(Formatters.formatDuration(item.duration))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
                .onMove { source, destination in
                    appState.audioEngine.moveQueueItem(from: source, to: destination)
                }
                .onDelete { offsets in
                    appState.audioEngine.removeFromQueue(at: offsets)
                }
            }
        }
        .listStyle(.plain)
    }

    private var historyList: some View {
        List {
            if appState.audioEngine.history.isEmpty {
                ContentUnavailableView("No Recent History", systemImage: "clock.arrow.circlepath")
            } else {
                ForEach(appState.audioEngine.history) { item in
                    Button {
                        appState.audioEngine.play(track: item, inQueue: appState.audioEngine.queue)
                    } label: {
                        HStack(spacing: 12) {
                            ArtworkImageView(artworkKey: item.artworkKey, cornerRadius: 6)
                                .frame(width: 42, height: 42)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.subheadline)
                                    .lineLimit(1)
                                Text(item.artist)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            Text(Formatters.formatDuration(item.duration))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .listStyle(.plain)
    }
}
