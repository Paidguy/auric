import SwiftUI

struct NowPlayingView: View {
    @Bindable var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var dragOffset: CGFloat = 0
    @State private var scrubPreviewTime: TimeInterval? = nil
    @State private var showAudioQualitySheet = false
    @State private var showEqualizerSheet = false
    @State private var showQueueSheet = false
    @State private var showAddToPlaylistSheet = false
    @State private var showTrackInfoSheet = false
    @State private var isLyricsActive = false
    @State private var palette: ArtworkPalette = .defaultAuric

    private var engine: AudioPlayerEngine { appState.audioEngine }
    private var track: EffectiveTrack? { engine.currentTrack }
    private var currentTrackURL: URL? {
        guard let raw = track?.raw else { return nil }
        return appState.bookmarkManager.resolveTrackURL(for: raw)
    }

    private var activeDisplayTime: TimeInterval {
        scrubPreviewTime ?? engine.currentTime
    }

    var body: some View {
        ZStack {
            DynamicArtworkBackdropView(
                palette: palette,
                artworkKey: track?.artworkKey,
                isPlaying: engine.isPlaying
            )

            VStack(spacing: 0) {
                topGrabberBar
                    .padding(.top, 10)
                    .padding(.bottom, 6)

                if isLyricsActive {
                    lyricsCompactHeader
                        .padding(.horizontal, 28)
                        .padding(.bottom, 10)

                    if let lyricsDoc = appState.currentLyrics, !lyricsDoc.lines.isEmpty {
                        AppleStyleLyricsView(
                            document: lyricsDoc,
                            appState: appState
                        )
                    } else {
                        NoLyricsPlaceholderView()
                    }
                } else {
                    Spacer(minLength: 8)

                    artworkSection
                        .padding(.horizontal, 28)

                    Spacer(minLength: 18)

                    trackHeaderSection
                        .padding(.horizontal, 28)
                }

                scrubberSection
                    .padding(.horizontal, 28)
                    .padding(.top, isLyricsActive ? 8 : 16)

                transportSection
                    .padding(.horizontal, 36)
                    .padding(.top, isLyricsActive ? 14 : 22)

                if !isLyricsActive {
                    volumeSection
                        .padding(.horizontal, 28)
                        .padding(.top, 20)
                }

                bottomAccessoryBar
                    .padding(.horizontal, 44)
                    .padding(.top, 16)
                    .padding(.bottom, 18)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: dragOffset > 0 ? 40 : 0, style: .continuous))
        .scaleEffect(dragOffset > 0 ? max(0.92, 1.0 - (dragOffset / 2800.0)) : 1.0)
        .offset(y: max(0, dragOffset))
        .simultaneousGesture(
            DragGesture(minimumDistance: 16)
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
                        withAnimation(.spring(response: 0.32, dampingFraction: 0.84)) {
                            dragOffset = 0
                        }
                    }
                }
        )
        .preferredColorScheme(.dark)
        .sheet(isPresented: $showAudioQualitySheet) {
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

    // MARK: - Top Grabber

    private var topGrabberBar: some View {
        ZStack {
            Button {
                Haptics.lightImpact()
                dismiss()
            } label: {
                Capsule()
                    .fill(Color.white.opacity(0.34))
                    .frame(width: 40, height: 5)
                    .frame(width: 72, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Dismiss Now Playing")

            if engine.sleepTimerOption != .off {
                HStack {
                    Spacer()
                    HStack(spacing: 4) {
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
                    .foregroundStyle(.white.opacity(0.92))
                    .padding(.horizontal, 11)
                    .padding(.vertical, 5)
                    .auricGlassCapsule(clear: true)
                    .padding(.trailing, 24)
                }
            }
        }
    }

    // MARK: - Artwork

    private var artworkSection: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            HStack {
                Spacer(minLength: 0)
                MotionArtworkView(
                    artworkKey: track?.artworkKey,
                    audioFileURL: currentTrackURL,
                    albumTitle: track?.album,
                    albumFolderPath: nil,
                    cornerRadius: 14,
                    showShadow: true,
                    isPlaying: engine.isPlaying,
                    scalesWhenPaused: true
                )
                .frame(width: side, height: side)
                .gesture(
                    DragGesture(minimumDistance: 36)
                        .onEnded { value in
                            if abs(value.translation.width) > abs(value.translation.height) {
                                if value.translation.width < -50 {
                                    Haptics.lightImpact()
                                    engine.skipToNext()
                                } else if value.translation.width > 50 {
                                    Haptics.lightImpact()
                                    engine.skipToPrevious()
                                }
                            }
                        }
                )
                Spacer(minLength: 0)
            }
        }
        .frame(maxHeight: 348)
    }

    // MARK: - Lyrics Compact Header

    private var lyricsCompactHeader: some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) {
                    isLyricsActive = false
                }
            } label: {
                HStack(spacing: 12) {
                    ArtworkImageView(artworkKey: track?.artworkKey, cornerRadius: 8)
                        .frame(width: 48, height: 48)
                        .shadow(color: .black.opacity(0.24), radius: 8, x: 0, y: 4)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(track?.title ?? "Not Playing")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .lineLimit(1)
                        Text(track?.artist ?? "")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.70))
                            .lineLimit(1)
                    }
                }
            }
            .buttonStyle(.plain)

            Spacer()

            trackActionsMenu
        }
    }

    // MARK: - Track Header (Title, Artist, Favorite & More Liquid Glass Orbs)

    private var trackHeaderSection: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(track?.title ?? "Not Playing")
                    .font(.system(size: 21, weight: .bold))
                    .foregroundStyle(.white)
                    .lineLimit(1)

                Text(track?.artist ?? "")
                    .font(.system(size: 18, weight: .regular))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            AuricGlassGroup(spacing: 10) {
                HStack(spacing: 10) {
                    if let track {
                        Button {
                            Haptics.lightImpact()
                            appState.toggleFavorite(for: track)
                        } label: {
                            Image(systemName: track.isFavorite ? "star.fill" : "star")
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(track.isFavorite ? .white : .white.opacity(0.88))
                                .symbolEffect(.bounce, value: track.isFavorite)
                                .frame(width: 36, height: 36)
                                .auricGlassCircle(
                                    clear: !track.isFavorite,
                                    interactive: true,
                                    tint: track.isFavorite ? AuricTheme.appleMusicRed.opacity(0.55) : nil
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(track.isFavorite ? "Undo Favorite" : "Favorite")
                    }

                    trackActionsMenu
                }
            }
        }
    }

    private var trackActionsMenu: some View {
        Menu {
            if let track {
                Button {
                    showAddToPlaylistSheet = true
                } label: {
                    Label("Add to a Playlist...", systemImage: "text.badge.plus")
                }

                Button {
                    showTrackInfoSheet = true
                } label: {
                    Label("Song Info", systemImage: "info.circle")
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
            }

            Button {
                engine.refreshSignalPath()
                showAudioQualitySheet = true
            } label: {
                Label("Audio Quality", systemImage: "waveform")
            }

            Button {
                showEqualizerSheet = true
            } label: {
                Label("Equalizer", systemImage: "slider.vertical.3")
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
            Image(systemName: "ellipsis")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white.opacity(0.92))
                .frame(width: 36, height: 36)
                .auricGlassCircle(clear: true, interactive: true)
        }
        .accessibilityLabel("More")
    }

    // MARK: - Scrubber & Subtle Lossless Liquid Glass Pill

    private var scrubberSection: some View {
        VStack(spacing: 4) {
            CustomInteractiveScrubber(
                currentTime: engine.currentTime,
                duration: engine.duration,
                onSeek: { targetTime in
                    engine.seek(to: targetTime)
                },
                onScrubbingChanged: { preview in
                    scrubPreviewTime = preview
                }
            )

            HStack {
                Text(Formatters.formatDuration(activeDisplayTime))
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(scrubPreviewTime != nil ? .white : .white.opacity(0.60))

                Spacer()

                if let track, track.isLossless {
                    QualityBadgeButton(
                        label: track.isHiRes ? "Hi-Res Lossless" : "Lossless",
                        isHiRes: track.isHiRes
                    ) {
                        engine.refreshSignalPath()
                        showAudioQualitySheet = true
                    }
                }

                Spacer()

                Text(Formatters.formatRemainingDuration(activeDisplayTime, total: engine.duration))
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(scrubPreviewTime != nil ? .white : .white.opacity(0.60))
            }
        }
    }

    // MARK: - Borderless Apple Music Transport Controls

    private var transportSection: some View {
        HStack {
            Button {
                Haptics.lightImpact()
                engine.skipToPrevious()
            } label: {
                Image(systemName: "backward.fill")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 58, height: 58)
                    .contentShape(Circle())
            }
            .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.88))
            .accessibilityLabel("Previous")

            Spacer()

            Button {
                Haptics.mediumImpact()
                engine.togglePlayPause()
            } label: {
                Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                    .font(.system(size: 46, weight: .semibold))
                    .foregroundStyle(.white)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 74, height: 74)
                    .contentShape(Circle())
            }
            .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.88))
            .accessibilityLabel(engine.isPlaying ? "Pause" : "Play")

            Spacer()

            Button {
                Haptics.lightImpact()
                engine.skipToNext()
            } label: {
                Image(systemName: "forward.fill")
                    .font(.system(size: 32, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 58, height: 58)
                    .contentShape(Circle())
            }
            .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.88))
            .accessibilityLabel("Next")
        }
    }

    // MARK: - System Volume

    private var volumeSection: some View {
        HStack(spacing: 12) {
            Image(systemName: "speaker.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.56))

            SystemVolumeSlider()
                .frame(height: 32)

            Image(systemName: "speaker.wave.3.fill")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white.opacity(0.56))
        }
    }

    // MARK: - Authentic 3-Icon Liquid Glass Bottom Dock (Lyrics · AirPlay · Playing Next)

    private var bottomAccessoryBar: some View {
        AuricGlassGroup(spacing: 18) {
            HStack {
                Button {
                    Haptics.selection()
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) {
                        isLyricsActive.toggle()
                    }
                } label: {
                    Image(systemName: isLyricsActive ? "quote.bubble.fill" : "quote.bubble")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(isLyricsActive ? .white : .white.opacity(0.86))
                        .frame(width: 46, height: 46)
                        .auricGlassCircle(
                            clear: !isLyricsActive,
                            interactive: true,
                            tint: isLyricsActive ? Color.white.opacity(0.28) : nil
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Lyrics")

                Spacer()

                AirPlayRoutePickerButton()
                    .frame(width: 46, height: 46)
                    .auricGlassCircle(clear: true, interactive: true)

                Spacer()

                Button {
                    Haptics.lightImpact()
                    showQueueSheet = true
                } label: {
                    Image(systemName: "list.bullet")
                        .font(.system(size: 19, weight: .medium))
                        .foregroundStyle(.white.opacity(0.88))
                        .frame(width: 46, height: 46)
                        .auricGlassCircle(clear: true, interactive: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Playing Next")
            }
        }
    }
}

// MARK: - Clean No Lyrics Placeholder

struct NoLyricsPlaceholderView: View {
    var body: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "quote.bubble")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.white.opacity(0.52))

            Text("No Lyrics Available")
                .font(.title3.bold())
                .foregroundStyle(.white)

            Text("Lyrics will appear automatically when available for this song.")
                .font(.subheadline)
                .foregroundStyle(.white.opacity(0.68))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 40)
            Spacer()
        }
    }
}

// MARK: - Clean Equalizer Sheet

struct EqualizerSheetView: View {
    @Bindable var appState: AppState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var engine = appState.audioEngine
        NavigationStack {
            Form {
                if engine.bitPerfectMode {
                    Section {
                        Text("Turn off Bit-Perfect Output in Settings to use the Equalizer.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    Toggle("Equalizer", isOn: $engine.eqEnabled)
                        .disabled(engine.bitPerfectMode)

                    Picker("Preset", selection: $engine.eqPreset) {
                        ForEach(EQPreset.allCases) { preset in
                            Text(preset.rawValue).tag(preset)
                        }
                    }
                    .disabled(engine.bitPerfectMode || !engine.eqEnabled)
                }

                Section("6-Band Equalizer") {
                    let currentGains = engine.activeEQGainsDb
                    HStack(spacing: 8) {
                        ForEach(0 ..< 6, id: \.self) { idx in
                            let gainVal = idx < currentGains.count ? currentGains[idx] : 0.0
                            VStack(spacing: 8) {
                                Text(String(format: "%+.0f", gainVal))
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)

                                VerticalBandSlider(
                                    value: Binding(
                                        get: { idx < engine.activeEQGainsDb.count ? engine.activeEQGainsDb[idx] : 0.0 },
                                        set: { newVal in engine.updateEQBand(index: idx, gainDb: newVal) }
                                    ),
                                    accentColor: AuricTheme.appleMusicRed,
                                    isEnabled: !engine.bitPerfectMode && engine.eqEnabled
                                )
                                .frame(height: 150)

                                Text(EQPreset.bandFrequenciesLabels[idx])
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                    .padding(.vertical, 8)

                    Button("Reset to Flat") {
                        Haptics.selection()
                        engine.eqPreset = .flat
                        engine.preampGainDb = 0.0
                    }
                    .disabled(engine.bitPerfectMode || !engine.eqEnabled)
                }
            }
            .navigationTitle("Equalizer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.large])
        .auricSheetPresentation()
    }
}

struct VerticalBandSlider: View {
    @Binding var value: Float
    let accentColor: Color
    let isEnabled: Bool

    var body: some View {
        GeometryReader { geo in
            let height = max(20, geo.size.height)
            let normalized = CGFloat((value + 12.0) / 24.0)
            let clampedNorm = min(1.0, max(0.0, normalized))
            let knobY = height * (1.0 - clampedNorm)
            let centerY = height * 0.5

            ZStack(alignment: .top) {
                Capsule()
                    .fill(Color.secondary.opacity(0.20))
                    .frame(width: 5, height: height)

                Rectangle()
                    .fill(Color.secondary.opacity(0.35))
                    .frame(width: 14, height: 1)
                    .offset(y: centerY)

                let fillHeight = abs(knobY - centerY)
                let fillTop = min(knobY, centerY)
                Capsule()
                    .fill(isEnabled ? accentColor : Color.secondary)
                    .frame(width: 5, height: max(2, fillHeight))
                    .offset(y: fillTop)

                Circle()
                    .fill(Color.white)
                    .frame(width: 18, height: 18)
                    .shadow(color: .black.opacity(0.22), radius: 3, x: 0, y: 1)
                    .overlay(Circle().stroke(isEnabled ? accentColor : .secondary, lineWidth: 1.5))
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

// MARK: - Playing Next Queue Sheet (with Apple Music Liquid Glass Shuffle & Repeat Controls)

struct NowPlayingQueueSheet: View {
    @Bindable var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var selectedTab: QueueTab = .upNext

    enum QueueTab: String, CaseIterable, Identifiable {
        case upNext = "Playing Next"
        case history = "History"

        var id: String { rawValue }
    }

    private var engine: AudioPlayerEngine { appState.audioEngine }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    Picker("Queue", selection: $selectedTab) {
                        ForEach(QueueTab.allCases) { tab in
                            Text(tab.rawValue).tag(tab)
                        }
                    }
                    .pickerStyle(.segmented)

                    AuricGlassGroup(spacing: 8) {
                        HStack(spacing: 8) {
                            Button {
                                Haptics.selection()
                                engine.toggleShuffle()
                            } label: {
                                Image(systemName: "shuffle")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(engine.isShuffleEnabled ? .white : .primary)
                                    .frame(width: 34, height: 34)
                                    .auricGlassCircle(
                                        clear: false,
                                        interactive: true,
                                        tint: engine.isShuffleEnabled ? AuricTheme.appleMusicRed : nil
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Shuffle")

                            Button {
                                Haptics.selection()
                                engine.cycleRepeatMode()
                            } label: {
                                Image(systemName: engine.repeatMode.systemImage)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(engine.repeatMode != .off ? .white : .primary)
                                    .frame(width: 34, height: 34)
                                    .auricGlassCircle(
                                        clear: false,
                                        interactive: true,
                                        tint: engine.repeatMode != .off ? AuricTheme.appleMusicRed : nil
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Repeat")
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)

                switch selectedTab {
                case .upNext:
                    upNextList
                case .history:
                    historyList
                }
            }
            .navigationTitle("Playing Next")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if selectedTab == .upNext && engine.queue.count > 1 {
                        EditButton()
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    if selectedTab == .upNext && engine.queue.count > 1 {
                        Button("Clear") {
                            engine.clearUpNext()
                        }
                        .foregroundStyle(AuricTheme.appleMusicRed)
                    }
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.large])
        .auricSheetPresentation()
    }

    private var upNextList: some View {
        List {
            if engine.queue.isEmpty {
                ContentUnavailableView("Queue is Empty", systemImage: "music.note.list")
            } else {
                ForEach(Array(engine.queue.enumerated()), id: \.element.id) { index, item in
                    Button {
                        engine.play(track: item, inQueue: engine.queue)
                    } label: {
                        HStack(spacing: 12) {
                            ArtworkImageView(artworkKey: item.artworkKey, cornerRadius: 7)
                                .frame(width: 44, height: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title)
                                    .font(.subheadline.weight(index == engine.currentIndex ? .semibold : .regular))
                                    .foregroundStyle(index == engine.currentIndex ? AuricTheme.appleMusicRed : .primary)
                                    .lineLimit(1)
                                Text(item.artist)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                            if index == engine.currentIndex {
                                Image(systemName: "waveform")
                                    .font(.caption)
                                    .foregroundStyle(AuricTheme.appleMusicRed)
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
                    engine.moveQueueItem(from: source, to: destination)
                }
                .onDelete { offsets in
                    engine.removeFromQueue(at: offsets)
                }
            }
        }
        .listStyle(.plain)
    }

    private var historyList: some View {
        List {
            if engine.history.isEmpty {
                ContentUnavailableView("No Recent History", systemImage: "clock")
            } else {
                ForEach(engine.history) { item in
                    Button {
                        engine.play(track: item, inQueue: engine.queue)
                    } label: {
                        HStack(spacing: 12) {
                            ArtworkImageView(artworkKey: item.artworkKey, cornerRadius: 7)
                                .frame(width: 44, height: 44)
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
