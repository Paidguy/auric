import SwiftUI

struct VerticalBandSlider: View {
    @Binding var value: Float
    let accentColor: Color
    let isEnabled: Bool

    private let range: ClosedRange<Float> = -12 ... 12

    var body: some View {
        GeometryReader { geometry in
            let height = geometry.size.height
            let centerY = height / 2
            let valueY = centerY * (1 - CGFloat(value / range.upperBound))

            ZStack {
                Capsule()
                    .fill(Color.secondary.opacity(0.18))
                    .frame(width: 4)

                Capsule()
                    .fill(isEnabled ? accentColor : Color.secondary)
                    .frame(width: 4, height: abs(centerY - valueY))
                    .offset(y: (centerY + valueY) / 2 - centerY)

                Circle()
                    .fill(isEnabled ? accentColor : Color.secondary)
                    .frame(width: 16, height: 16)
                    .overlay {
                        Circle().strokeBorder(.background, lineWidth: 2)
                    }
                    .offset(y: valueY - centerY)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        guard isEnabled, height > 0 else { return }
                        let position = max(0, min(height, gesture.location.y))
                        value = range.upperBound * Float(1 - 2 * position / height)
                    }
            )
            .accessibilityElement()
            .accessibilityLabel("Equalizer band")
            .accessibilityValue("\(Int(value.rounded())) dB")
            .accessibilityAdjustableAction { direction in
                guard isEnabled else { return }
                switch direction {
                case .increment:
                    value = min(range.upperBound, value + 1)
                case .decrement:
                    value = max(range.lowerBound, value - 1)
                @unknown default:
                    break
                }
            }
        }
    }
}

// MARK: - Root Settings View (Clean Hierarchical Submenus)

struct SettingsView: View {
    @Bindable var appState: AppState
    @State private var showResetConfirmation = false
    @State private var cacheSizeBytes: Int64 = 0

    var body: some View {
        let engine = appState.audioEngine

        NavigationStack {
            Form {
                // MARK: - 1. Interface & Customization

                Section {
                    NavigationLink {
                        AppInterfaceSettingsView(appState: appState)
                    } label: {
                        LabeledContent {
                            Text(appState.nowPlayingCoverStyle.displayName)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        } label: {
                            Label {
                                Text("Now Playing & Appearance")
                            } icon: {
                                AuricSettingsIconBadge(systemName: "paintbrush.fill", color: .pink)
                            }
                        }
                    }

                    NavigationLink {
                        LyricsAndArtworkSettingsView(appState: appState)
                    } label: {
                        LabeledContent {
                            Text(appState.lyricsDisplayType.shortBadge)
                                .foregroundStyle(.secondary)
                        } label: {
                            Label {
                                Text("Lyrics & Artwork")
                            } icon: {
                                AuricSettingsIconBadge(systemName: "quote.bubble.fill", color: .purple)
                            }
                        }
                    }

                    NavigationLink {
                        HomeCustomizationSettingsView(appState: appState)
                    } label: {
                        LabeledContent {
                            Text("\(appState.visibleHomeSections.count) of \(HomeScreenSection.allCases.count)")
                                .foregroundStyle(.secondary)
                        } label: {
                            Label {
                                Text("Home Screen Layout")
                            } icon: {
                                AuricSettingsIconBadge(systemName: "house.fill", color: AuricTheme.appleMusicRed)
                            }
                        }
                    }
                } header: {
                    Text("Interface & Customization")
                } footer: {
                    Text("Customize player cover styles, backdrop rendering, lyrics mode and typography, animated artwork, Lock Screen motion sync, and Home screen sections.")
                }

                // MARK: - 2. Playback & Audio Engine

                Section {
                    NavigationLink {
                        PlaybackSettingsView(appState: appState)
                    } label: {
                        LabeledContent {
                            Text(engine.bitPerfectMode ? "Bit-Perfect" : (engine.eqEnabled ? engine.eqPreset.rawValue : "Standard"))
                                .foregroundStyle(.secondary)
                        } label: {
                            Label {
                                Text("Playback & Audio Engine")
                            } icon: {
                                AuricSettingsIconBadge(systemName: "waveform", color: .orange)
                            }
                        }
                    }

                    NavigationLink {
                        EqualizerSettingsView(appState: appState)
                    } label: {
                        LabeledContent {
                            Text((!engine.bitPerfectMode && engine.eqEnabled) ? engine.eqPreset.rawValue : "Off")
                                .foregroundStyle(.secondary)
                        } label: {
                            Label {
                                Text("Parametric Equalizer")
                            } icon: {
                                AuricSettingsIconBadge(systemName: "slider.vertical.3", color: .blue)
                            }
                        }
                    }
                } header: {
                    Text("Playback & Audio")
                }

                // MARK: - 3. Library & Storage

                Section {
                    NavigationLink {
                        LibraryOrganizationSettingsView(appState: appState)
                    } label: {
                        LabeledContent {
                            Text("\(appState.tracks.count) Songs")
                                .foregroundStyle(.secondary)
                        } label: {
                            Label {
                                Text("Library & Sorting")
                            } icon: {
                                AuricSettingsIconBadge(systemName: "square.stack.fill", color: .indigo)
                            }
                        }
                    }

                    NavigationLink {
                        StorageAndCacheSettingsView(appState: appState, cacheSizeBytes: $cacheSizeBytes)
                    } label: {
                        LabeledContent {
                            Text(Formatters.formatFileSize(cacheSizeBytes))
                                .foregroundStyle(.secondary)
                        } label: {
                            Label {
                                Text("Local Files & Storage")
                            } icon: {
                                AuricSettingsIconBadge(systemName: "internaldrive.fill", color: .green)
                            }
                        }
                    }
                } header: {
                    Text("Library & Storage")
                }

                // MARK: - 4. About

                Section("About") {
                    NavigationLink {
                        AboutSettingsView(appState: appState)
                    } label: {
                        LabeledContent {
                            Text("1.0.0")
                                .foregroundStyle(.secondary)
                        } label: {
                            Label {
                                Text("About Auric")
                            } icon: {
                                AuricSettingsIconBadge(systemName: "music.note", color: AuricTheme.appleMusicRed)
                            }
                        }
                    }

                    Button("Reset All Settings", role: .destructive) {
                        showResetConfirmation = true
                    }
                }
            }
            .navigationTitle("Settings")
            .alert("Reset All Settings?", isPresented: $showResetConfirmation) {
                Button("Cancel", role: .cancel) {}
                Button("Reset", role: .destructive) {
                    appState.resetSettingsToDefault()
                    Haptics.success()
                }
            } message: {
                Text("This restores appearance, cover styles, lyrics preferences, Home screen sections, library sorting, and audio settings to their default values.")
            }
            .task {
                cacheSizeBytes = await ArtworkCache.shared.cacheSizeBytes()
            }
        }
    }
}

// MARK: - 1A. Now Playing & Appearance Submenu

struct AppInterfaceSettingsView: View {
    @Bindable var appState: AppState

    var body: some View {
        Form {
            Section {
                Picker("Theme", selection: $appState.appearanceMode) {
                    ForEach(AppAppearanceMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.inline)
                .labelsHidden()
            } header: {
                Text("App Theme")
            } footer: {
                Text("Choose whether Auric follows your iOS system appearance or stays in Light or Dark mode.")
            }

            Section {
                HStack(spacing: 12) {
                    ForEach(NowPlayingCoverStyle.allCases) { style in
                        NowPlayingCoverStylePreviewCard(
                            style: style,
                            isSelected: appState.nowPlayingCoverStyle == style
                        ) {
                            Haptics.selection()
                            withAnimation(.snappy(duration: 0.25)) {
                                appState.nowPlayingCoverStyle = style
                            }
                        }
                    }
                }
                .padding(.vertical, 6)

                Text(appState.nowPlayingCoverStyle.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                if appState.nowPlayingCoverStyle == .immersiveHero {
                    Picker("Hero Framing", selection: $appState.heroArtworkScalingMode) {
                        ForEach(HeroArtworkScalingMode.allCases) { mode in
                            Label(mode.shortLabel, systemImage: mode.systemImage).tag(mode)
                        }
                    }

                    Text(appState.heroArtworkScalingMode.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Picker("Cover Corner Radius", selection: $appState.coverCornerRadiusPreset) {
                        ForEach(CoverCornerRadiusPreset.allCases) { preset in
                            Text(preset.displayName).tag(preset)
                        }
                    }

                    Toggle("Shrink Cover When Paused", isOn: $appState.scaleArtworkWhenPaused)
                }

                Toggle("Double-Tap Cover to Favorite", isOn: $appState.doubleTapArtworkToFavorite)
            } header: {
                Text("Now Playing Cover Style")
            } footer: {
                Text("Immersive Full-Bleed aligns your cover seamlessly from the top display edge into an artwork-derived ambient backdrop. Floating Studio Card and Minimal Framed center a crisp 1:1 cover with customizable corner radius and pause scaling.")
            }

            Section {
                Picker("Backdrop Style", selection: $appState.nowPlayingBackdropStyle) {
                    ForEach(NowPlayingBackdropStyle.allCases) { style in
                        Label(style.displayName, systemImage: style.systemImage).tag(style)
                    }
                }

                Text(appState.nowPlayingBackdropStyle.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Picker("Action Buttons Style", selection: $appState.nowPlayingActionButtonStyle) {
                    ForEach(NowPlayingActionButtonStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }

                Picker("Mini Player Size", selection: $appState.miniPlayerStyle) {
                    ForEach(MiniPlayerStyleOption.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }
            } header: {
                Text("Now Playing Backdrop & Mini Player")
            }

            Section {
                Toggle("Marquee Scrolling for Long Titles", isOn: $appState.marqueeScrollingTitlesEnabled)
                Toggle("Show Audio Quality Badge in Player", isOn: $appState.showQualityBadgeInNowPlaying)
                Toggle("Show ±\(appState.skipIntervalSeconds.rawValue)s Skip Buttons in Now Playing", isOn: $appState.showSkipButtonsInNowPlaying)
                Toggle("Show Next Track Button in Mini Player", isOn: $appState.showSkipForwardInMiniPlayer)
                Toggle("Keep Screen Awake in Now Playing", isOn: $appState.keepScreenAwakeInNowPlaying)
                Toggle("Haptic Feedback", isOn: $appState.hapticsEnabled)
            } header: {
                Text("Player Controls & Haptics")
            } footer: {
                Text("Customize scrolling track titles, inline ±skip buttons, Mini Player controls, display sleep behavior, and tactile haptic feedback across the app.")
            }
        }
        .navigationTitle("Now Playing & Appearance")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 1B. Dedicated Lyrics & Artwork Submenu

struct LyricsAndArtworkSettingsView: View {
    @Bindable var appState: AppState
    @State private var isRefreshingOnlineAssets = false

    var body: some View {
        Form {
            Section {
                Picker("Lyrics Mode", selection: $appState.lyricsDisplayType) {
                    ForEach(LyricsDisplayType.allCases) { mode in
                        Label(mode.displayName, systemImage: mode.systemImage).tag(mode)
                    }
                }

                Text(appState.lyricsDisplayType.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Picker("Font Size", selection: $appState.lyricsFontSizePreset) {
                    ForEach(LyricsFontSizePreset.allCases) { preset in
                        Text(preset.displayName).tag(preset)
                    }
                }

                Picker("Text Alignment", selection: $appState.lyricsTextAlignment) {
                    ForEach(LyricsTextAlignmentOption.allCases) { align in
                        Label(align.displayName, systemImage: align.systemImage).tag(align)
                    }
                }

                Picker("Inactive Lines Style", selection: $appState.lyricsInactiveLineStyle) {
                    ForEach(LyricsInactiveLineStyle.allCases) { style in
                        Text(style.displayName).tag(style)
                    }
                }

                Picker("Auto-Scroll Focus Position", selection: $appState.lyricsAutoScrollAnchor) {
                    ForEach(LyricsAutoScrollAnchorOption.allCases) { anchor in
                        Text(anchor.displayName).tag(anchor)
                    }
                }

                Toggle("Show Translations & Romanization", isOn: $appState.showLyricsTranslations)
                Toggle("Show Instrumental Interlude Dots", isOn: $appState.showInstrumentalInterludeDots)
                Toggle("Online Synced Lyrics Lookup (LRCLIB)", isOn: $appState.onlineLyricsEnabled)
            } header: {
                Text("Lyrics Presentation")
            } footer: {
                Text("Auric always checks embedded lyrics and sidecar .lrc / .ttml files first. When Online Synced Lyrics Lookup is enabled, missing lyrics are automatically fetched and cached for offline use.")
            }

            Section {
                Picker("Animated Artwork", selection: $appState.animatedArtworkSourceMode) {
                    ForEach(AnimatedArtworkSourceMode.allCases) { mode in
                        Label(mode.displayName, systemImage: mode.systemImage).tag(mode)
                    }
                }

                Text(appState.animatedArtworkSourceMode.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)

                Toggle("Sync Animated Artwork to Lock Screen", isOn: $appState.lockScreenAnimatedArtworkEnabled)
                    .disabled(appState.animatedArtworkSourceMode == .off)
            } header: {
                Text("Animated Album Artwork")
            } footer: {
                Text("Animated covers play silently on the Now Playing and Album screens. When Lock Screen sync is enabled, Auric extracts motion keyframes and updates the iOS Lock Screen and Control Center artwork while playing.")
            }

            Section {
                Toggle("Online Album Cover Fallback", isOn: $appState.onlineArtworkFallbackEnabled)
                Toggle("Online Artist Photos & Biographies", isOn: $appState.onlineArtistInfoEnabled)

                Button {
                    Haptics.selection()
                    guard !isRefreshingOnlineAssets else { return }
                    isRefreshingOnlineAssets = true
                    appState.showToast("Fetching Missing Covers & Artist Info...", systemImage: "arrow.triangle.2.circlepath")
                    appState.resolveMissingStaticArtworksInBackground(forceAllMissing: true)
                    appState.resolveMissingArtistProfilesInBackground(forceRefresh: true)
                    Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 1_500_000_000)
                        isRefreshingOnlineAssets = false
                    }
                } label: {
                    HStack {
                        Label("Fetch Missing Album & Artist Artwork Now", systemImage: "sparkles.rectangle.stack")
                        if isRefreshingOnlineAssets {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(isRefreshingOnlineAssets)
            } header: {
                Text("Artist Imagery & Album Covers")
            } footer: {
                Text("Local embedded tags and folder artwork always take priority. When online lookups are enabled, Auric automatically retrieves missing album covers (Cover Art Archive / iTunes) and artist portraits & biographies (Deezer / TheAudioDB / MusicBrainz) and caches them locally.")
            }
        }
        .navigationTitle("Lyrics & Artwork")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct NowPlayingCoverStylePreviewCard: View {
    let style: NowPlayingCoverStyle
    let isSelected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(spacing: 8) {
                // Miniature Phone Schematic Preview
                ZStack(alignment: .top) {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.34, green: 0.14, blue: 0.22),
                                    Color(red: 0.12, green: 0.08, blue: 0.14)
                                ],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )

                    switch style {
                    case .immersiveHero:
                        VStack(spacing: 0) {
                            LinearGradient(
                                colors: [
                                    AuricTheme.appleMusicRed.opacity(0.85),
                                    Color(red: 0.48, green: 0.18, blue: 0.42).opacity(0.75),
                                    .clear
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .frame(height: 66)
                            Spacer(minLength: 0)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                    case .floatingCard:
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [AuricTheme.appleMusicRed, Color.purple],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 44, height: 44)
                            .shadow(color: .black.opacity(0.42), radius: 5, x: 0, y: 3)
                            .padding(.top, 12)

                    case .compactFramed:
                        ZStack {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(Color.white.opacity(0.14))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.7)
                                )
                                .frame(width: 44, height: 44)

                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [AuricTheme.appleMusicRed, Color.indigo],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 36, height: 36)
                        }
                        .padding(.top, 12)
                    }

                    // Mini Grabber + Lower Scrubber/Controls Schematic
                    VStack(spacing: 5) {
                        Capsule()
                            .fill(Color.white.opacity(0.45))
                            .frame(width: 14, height: 2)
                            .padding(.top, 5)

                        Spacer()

                        VStack(alignment: .leading, spacing: 2.5) {
                            Capsule()
                                .fill(Color.white.opacity(0.88))
                                .frame(width: 34, height: 3)
                            Capsule()
                                .fill(Color.white.opacity(0.48))
                                .frame(width: 22, height: 2.5)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 9)

                        Capsule()
                            .fill(Color.white.opacity(0.35))
                            .frame(height: 2)
                            .padding(.horizontal, 9)

                        HStack(spacing: 8) {
                            Circle().fill(Color.white.opacity(0.75)).frame(width: 4, height: 4)
                            Circle().fill(Color.white).frame(width: 6, height: 6)
                            Circle().fill(Color.white.opacity(0.75)).frame(width: 4, height: 4)
                        }
                        .padding(.bottom, 7)
                    }
                }
                .frame(height: 108)
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(
                            isSelected ? AuricTheme.appleMusicRed : Color.secondary.opacity(0.24),
                            lineWidth: isSelected ? 2.2 : 0.8
                        )
                )

                Text(style.displayName)
                    .font(.caption2.weight(isSelected ? .bold : .medium))
                    .foregroundStyle(isSelected ? AuricTheme.appleMusicRed : .primary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .frame(height: 28, alignment: .top)

                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(isSelected ? AuricTheme.appleMusicRed : .secondary.opacity(0.45))
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 1C. Dedicated Home Screen Customization Submenu

struct HomeCustomizationSettingsView: View {
    @Bindable var appState: AppState

    var body: some View {
        List {
            Section {
                ForEach(appState.orderedHomeSections) { section in
                    HStack(spacing: 12) {
                        Image(systemName: section.systemImage)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(AuricTheme.appleMusicRed)
                            .frame(width: 26, alignment: .center)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(section.title)
                                .font(.body.weight(.medium))
                            Text(section.subtitle)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer(minLength: 8)

                        Toggle(
                            section.title,
                            isOn: Binding(
                                get: { appState.isHomeSectionEnabled(section) },
                                set: { enabled in
                                    Haptics.selection()
                                    appState.setHomeSection(section, enabled: enabled)
                                }
                            )
                        )
                        .labelsHidden()
                        .tint(AuricTheme.appleMusicRed)
                    }
                    .padding(.vertical, 2)
                }
                .onMove { source, destination in
                    appState.moveHomeSections(from: source, to: destination)
                }
            } header: {
                Text("Home Screen Sections")
            } footer: {
                Text("Toggle which sections appear on your Home screen and drag the handles to change their order. Sections with no matching music in your library are hidden automatically.")
            }

            Section {
                Button("Restore Default Home Layout") {
                    Haptics.selection()
                    withAnimation {
                        appState.resetHomeSectionsToDefault()
                    }
                }
                .foregroundStyle(AuricTheme.appleMusicRed)
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Home Screen")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 2. Playback & Audio Submenu

struct PlaybackSettingsView: View {
    @Bindable var appState: AppState

    var body: some View {
        @Bindable var audioEngine = appState.audioEngine
        let sp = audioEngine.signalPath

        Form {
            Section {
                Toggle("Lossless Bit-Perfect Output", isOn: $audioEngine.bitPerfectMode)
                Toggle("Gapless Playback", isOn: $audioEngine.gaplessEnabled)
            } header: {
                Text("Signal Path")
            } footer: {
                Text("Bit-Perfect Output preserves the original sample rate and bit depth of your local files and bypasses volume normalization, Equalizer, Stereo Balance, and Crossfade.")
            }

            Section {
                Toggle("Sound Check (ReplayGain)", isOn: $audioEngine.replayGainEnabled)
                    .disabled(audioEngine.bitPerfectMode)

                if !audioEngine.bitPerfectMode && audioEngine.replayGainEnabled {
                    Picker("ReplayGain Mode", selection: $audioEngine.replayGainMode) {
                        ForEach(ReplayGainMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                }

                NavigationLink {
                    EqualizerSettingsView(appState: appState)
                } label: {
                    LabeledContent(
                        "Equalizer & Balance",
                        value: (!audioEngine.bitPerfectMode && audioEngine.eqEnabled) ? audioEngine.eqPreset.rawValue : "Off"
                    )
                }

                Toggle("Dual-Deck Crossfade", isOn: $audioEngine.crossfadeEnabled)
                    .disabled(audioEngine.bitPerfectMode)

                if !audioEngine.bitPerfectMode && audioEngine.crossfadeEnabled {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Crossfade Duration")
                            Spacer()
                            Text("\(Int(audioEngine.crossfadeSeconds)) s")
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                        }
                        Slider(value: $audioEngine.crossfadeSeconds, in: 1 ... 12, step: 1)
                    }
                }
            } header: {
                Text("Sound Processing")
            } footer: {
                if audioEngine.bitPerfectMode {
                    Text("Turn off Lossless Bit-Perfect Output above to enable Sound Check, Equalizer, Stereo Balance, or Dual-Deck Crossfade.")
                } else {
                    Text("Dual-Deck Crossfade overlaps the outgoing and incoming tracks with an equal-power sine/cosine curve.")
                }
            }

            Section {
                Picker("Skip Forward / Backward Interval", selection: $appState.skipIntervalSeconds) {
                    ForEach(SkipIntervalOption.allCases) { opt in
                        Text(opt.displayName).tag(opt)
                    }
                }

                Toggle("Show ±\(appState.skipIntervalSeconds.rawValue)s Skip Buttons in Now Playing", isOn: $appState.showSkipButtonsInNowPlaying)
                Toggle("Show Next Track Button in Mini Player", isOn: $appState.showSkipForwardInMiniPlayer)
            } header: {
                Text("Transport & Skip Controls")
            } footer: {
                Text("Configures the skip duration used by the Now Playing skip buttons, the Now Playing menu, and iOS Lock Screen / headphone skip commands.")
            }

            Section {
                Picker("I/O Buffer Size", selection: $audioEngine.preferredBufferMilliseconds) {
                    Text("Ultra-Low Latency (10 ms)").tag(10.0)
                    Text("Balanced (30 ms)").tag(30.0)
                    Text("High Stability (60 ms)").tag(60.0)
                }

                LabeledContent("Active Output Route", value: sp.output.routeName)
                LabeledContent("Hardware Sample Rate", value: Formatters.formatSampleRate(sp.output.hardwareSampleRate))
                LabeledContent("Measured Latency", value: String(format: "%.1f ms", sp.output.outputLatencyMs))
            } header: {
                Text("Hardware Output & Buffer")
            } footer: {
                Text("Balanced (30 ms) is recommended for daily listening. Choose High Stability (60 ms) when streaming Hi-Res 192 kHz files from external USB drives.")
            }

            Section("Queue & Sleep Timer") {
                Toggle(
                    "Shuffle",
                    isOn: Binding(
                        get: { audioEngine.isShuffleEnabled },
                        set: { _ in audioEngine.toggleShuffle() }
                    )
                )

                Picker("Repeat", selection: $audioEngine.repeatMode) {
                    ForEach(RepeatMode.allCases, id: \.self) { mode in
                        Text(mode.label).tag(mode)
                    }
                }

                Picker(
                    "Sleep Timer",
                    selection: Binding(
                        get: { audioEngine.sleepTimerOption },
                        set: { audioEngine.setSleepTimer($0) }
                    )
                ) {
                    ForEach(SleepTimerOption.allCases) { option in
                        Text(option.rawValue).tag(option)
                    }
                }
            }
        }
        .navigationTitle("Playback & Audio")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Real-Time Parametric EQ Frequency Response Curve View

private struct EQFrequencyResponseCurveView: View {
    let gainsDb: [Float]
    let preampDb: Float
    let isEnabled: Bool

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let h = geo.size.height
            let midY = h * 0.5
            let maxDb: CGFloat = 14.0

            let points: [CGPoint] = (0 ..< max(1, gainsDb.count)).map { idx in
                let x = w * (CGFloat(idx) / CGFloat(max(1, gainsDb.count - 1)))
                let effectiveDb = isEnabled ? CGFloat(gainsDb[idx] + preampDb * 0.45) : 0.0
                let clamped = max(-maxDb, min(maxDb, effectiveDb))
                let y = midY - (clamped / maxDb) * (midY - 10)
                return CGPoint(x: x, y: y)
            }

            ZStack {
                // Subtle Grid Lines (+6 dB, 0 dB, -6 dB)
                ForEach([-6.0, 0.0, 6.0], id: \.self) { dbLine in
                    let y = midY - (CGFloat(dbLine) / maxDb) * (midY - 10)
                    Path { p in
                        p.move(to: CGPoint(x: 0, y: y))
                        p.addLine(to: CGPoint(x: w, y: y))
                    }
                    .stroke(
                        dbLine == 0 ? Color.secondary.opacity(0.32) : Color.secondary.opacity(0.14),
                        style: StrokeStyle(lineWidth: dbLine == 0 ? 1.0 : 0.7, dash: dbLine == 0 ? [] : [4, 4])
                    )
                }

                if points.count >= 2 {
                    // Area Fill Under Spline
                    Path { path in
                        path.move(to: CGPoint(x: points[0].x, y: midY))
                        path.addLine(to: points[0])
                        for i in 0 ..< points.count - 1 {
                            let p0 = points[i]
                            let p1 = points[i + 1]
                            let midX = (p0.x + p1.x) * 0.5
                            path.addCurve(
                                to: p1,
                                control1: CGPoint(x: midX, y: p0.y),
                                control2: CGPoint(x: midX, y: p1.y)
                            )
                        }
                        if let last = points.last {
                            path.addLine(to: CGPoint(x: last.x, y: midY))
                        }
                        path.closeSubpath()
                    }
                    .fill(
                        LinearGradient(
                            colors: [
                                (isEnabled ? AuricTheme.appleMusicRed : Color.secondary).opacity(0.26),
                                (isEnabled ? AuricTheme.appleMusicRed : Color.secondary).opacity(0.02)
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )

                    // Smooth Cubic Response Curve
                    Path { path in
                        path.move(to: points[0])
                        for i in 0 ..< points.count - 1 {
                            let p0 = points[i]
                            let p1 = points[i + 1]
                            let midX = (p0.x + p1.x) * 0.5
                            path.addCurve(
                                to: p1,
                                control1: CGPoint(x: midX, y: p0.y),
                                control2: CGPoint(x: midX, y: p1.y)
                            )
                        }
                    }
                    .stroke(
                        isEnabled ? AuricTheme.appleMusicRed : Color.secondary.opacity(0.5),
                        style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round)
                    )

                    // Band Node Dots
                    ForEach(0 ..< points.count, id: \.self) { idx in
                        Circle()
                            .fill(isEnabled ? AuricTheme.appleMusicRed : Color.secondary)
                            .frame(width: 6, height: 6)
                            .position(points[idx])
                    }
                }
            }
        }
        .frame(height: 82)
        .padding(.vertical, 4)
    }
}

// MARK: - Equalizer Settings Subview

struct EqualizerSettingsView: View {
    @Bindable var appState: AppState

    private func balanceLabel(_ value: Float) -> String {
        if abs(value) < 0.02 {
            return "Center"
        } else if value < 0 {
            return String(format: "Left %.0f%%", abs(value) * 100)
        } else {
            return String(format: "Right %.0f%%", value * 100)
        }
    }

    var body: some View {
        @Bindable var engine = appState.audioEngine
        let isEQActive = !engine.bitPerfectMode && engine.eqEnabled

        Form {
            if engine.bitPerfectMode {
                Section {
                    HStack(spacing: 10) {
                        Image(systemName: "waveform.badge.exclamationmark")
                            .foregroundStyle(AuricTheme.appleMusicRed)
                        Text("Lossless Bit-Perfect is enabled. Turn it off below to adjust the Equalizer and Stereo Balance.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Button("Turn Off Bit-Perfect & Enable EQ") {
                        Haptics.selection()
                        engine.bitPerfectMode = false
                        engine.eqEnabled = true
                    }
                    .foregroundStyle(AuricTheme.appleMusicRed)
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
                .disabled(!isEQActive)
            }

            Section("6-Band Parametric Response") {
                let currentGains = engine.activeEQGainsDb

                EQFrequencyResponseCurveView(
                    gainsDb: currentGains,
                    preampDb: engine.preampGainDb,
                    isEnabled: isEQActive
                )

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
                                isEnabled: isEQActive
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

                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Preamp Gain")
                        Spacer()
                        Text(String(format: "%+.1f dB", engine.preampGainDb))
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                        if abs(engine.preampGainDb) > 0.05 {
                            Button("0 dB") {
                                Haptics.selection()
                                engine.preampGainDb = 0.0
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AuricTheme.appleMusicRed)
                        }
                    }
                    Slider(value: $engine.preampGainDb, in: -12.0 ... 6.0, step: 0.5)
                        .disabled(!isEQActive)
                }

                Button("Reset Equalizer to Flat") {
                    Haptics.selection()
                    engine.eqPreset = .flat
                    engine.preampGainDb = 0.0
                }
                .disabled(!isEQActive)
            }

            Section {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Stereo Balance")
                        Spacer()
                        Text(balanceLabel(engine.stereoBalance))
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                        if abs(engine.stereoBalance) > 0.01 {
                            Button("Center") {
                                Haptics.selection()
                                engine.stereoBalance = 0.0
                            }
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(AuricTheme.appleMusicRed)
                        }
                    }
                    HStack(spacing: 10) {
                        Text("L")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                        Slider(value: $engine.stereoBalance, in: -1.0 ... 1.0, step: 0.05)
                            .disabled(engine.bitPerfectMode)
                        Text("R")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Channel Balance")
            } footer: {
                Text("Adjusts Left/Right stereo output pan. Automatically bypassed when Lossless Bit-Perfect Output is enabled.")
            }
        }
        .navigationTitle("Equalizer")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 3A. Library Organization Submenu

struct LibraryOrganizationSettingsView: View {
    @Bindable var appState: AppState
    @State private var showFolderPicker = false
    @State private var showAudioFilePicker = false
    @State private var showClearHistoryConfirmation = false

    var body: some View {
        Form {
            Section("Music Sources") {
                NavigationLink {
                    MusicFoldersSettingsView(appState: appState, showFolderPicker: $showFolderPicker)
                } label: {
                    LabeledContent("Music Folders", value: "\(appState.folders.count)")
                }

                Button {
                    Haptics.lightImpact()
                    showAudioFilePicker = true
                } label: {
                    Label("Import Audio Files...", systemImage: "square.and.arrow.down")
                }

                Button {
                    Haptics.lightImpact()
                    appState.rescanAllFolders()
                } label: {
                    HStack {
                        Label("Rescan Library", systemImage: "arrow.clockwise")
                            .foregroundStyle(.primary)
                        Spacer()
                        if appState.scanProgress.isScanning {
                            ProgressView()
                        }
                    }
                }
                .disabled(appState.scanProgress.isScanning)
            }

            Section("Layout & Display") {
                Picker("Album Grid Columns", selection: $appState.albumGridColumns) {
                    ForEach(AlbumGridColumnCount.allCases) { col in
                        Label(col.displayName, systemImage: col.systemImage).tag(col)
                    }
                }

                Toggle("Show Recently Added in Library", isOn: $appState.showRecentlyAddedInLibrary)
                Toggle("Show Format Badges in Song Lists", isOn: $appState.showTrackQualityInLists)

                NavigationLink {
                    LibraryCategoriesCustomizationView(appState: appState)
                } label: {
                    LabeledContent(
                        "Visible Library Categories",
                        value: "\(appState.visibleLibrarySections.count) of \(LibrarySection.allCases.count)"
                    )
                }
            }

            Section("Default Sorting") {
                Picker("Default Song Sort", selection: $appState.defaultTrackSortOrder) {
                    ForEach(TrackSortOrder.allCases) { order in
                        Text(order.rawValue).tag(order)
                    }
                }

                Toggle(
                    "Songs Order: \(appState.defaultTrackSortOrder.directionLabel(ascending: appState.defaultTrackSortAscending))",
                    isOn: $appState.defaultTrackSortAscending
                )

                Picker("Default Album Sort", selection: $appState.defaultAlbumSortOrder) {
                    ForEach(AlbumSortOrder.allCases) { order in
                        Text(order.rawValue).tag(order)
                    }
                }

                Toggle(
                    "Albums Order: \(appState.defaultAlbumSortOrder.directionLabel(ascending: appState.defaultAlbumSortAscending))",
                    isOn: $appState.defaultAlbumSortAscending
                )

                Picker("Default Artist Sort", selection: $appState.defaultArtistSortOrder) {
                    ForEach(ArtistSortOrder.allCases) { order in
                        Text(order.rawValue).tag(order)
                    }
                }

                Picker("Default Playlist Sort", selection: $appState.defaultPlaylistListSortOrder) {
                    ForEach(PlaylistListSortOrder.allCases) { order in
                        Text(order.rawValue).tag(order)
                    }
                }
            }

            if !appState.recentlyPlayedTracks.isEmpty {
                Section("Listening History") {
                    Button("Clear Listening History...", role: .destructive) {
                        showClearHistoryConfirmation = true
                    }
                }
            }
        }
        .navigationTitle("Library & Sorting")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            "Clear Listening History?",
            isPresented: $showClearHistoryConfirmation,
            titleVisibility: .visible
        ) {
            Button("Clear History", role: .destructive) {
                appState.clearListeningHistory()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This clears your recently played list and resets local play counts.")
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

struct LibraryCategoriesCustomizationView: View {
    @Bindable var appState: AppState

    var body: some View {
        List {
            Section {
                ForEach(appState.orderedLibrarySections) { section in
                    HStack(spacing: 14) {
                        Image(systemName: section.systemImage)
                            .font(.system(size: 18))
                            .foregroundStyle(AuricTheme.appleMusicRed)
                            .frame(width: 26, alignment: .center)

                        Text(section.title)
                            .font(.body)

                        Spacer()

                        Toggle(
                            section.title,
                            isOn: Binding(
                                get: { appState.isLibrarySectionEnabled(section) },
                                set: {
                                    Haptics.selection()
                                    appState.setLibrarySection(section, enabled: $0)
                                }
                            )
                        )
                        .labelsHidden()
                        .tint(AuricTheme.appleMusicRed)
                    }
                }
                .onMove { source, destination in
                    appState.moveLibrarySections(from: source, to: destination)
                }
            } footer: {
                Text("Choose which categories appear at the top of the Library tab and drag to reorder them.")
            }

            Section {
                Button("Restore Default Categories") {
                    Haptics.selection()
                    withAnimation {
                        appState.resetLibrarySectionsToDefault()
                    }
                }
                .foregroundStyle(AuricTheme.appleMusicRed)
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Library Categories")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 3B. Local Files & Storage Submenu

struct StorageAndCacheSettingsView: View {
    @Bindable var appState: AppState
    @Binding var cacheSizeBytes: Int64
    @State private var showFolderPicker = false
    @State private var showAudioFilePicker = false
    @State private var showClearCacheConfirmation = false

    private var totalLibraryBytes: Int64 {
        appState.tracks.reduce(Int64(0)) { $0 + $1.raw.fileSize }
    }

    private var inAppDocumentsTracks: [EffectiveTrack] {
        appState.tracks.filter { appState.isTrackStoredInAppDocuments($0) }
    }

    private var inAppDocumentsBytes: Int64 {
        inAppDocumentsTracks.reduce(Int64(0)) { $0 + $1.raw.fileSize }
    }

    private var externalFolderTracksCount: Int {
        max(0, appState.tracks.count - inAppDocumentsTracks.count)
    }

    private var externalFolderBytes: Int64 {
        max(0, totalLibraryBytes - inAppDocumentsBytes)
    }

    private var losslessTrackCount: Int {
        appState.tracks.filter(\.isLossless).count
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("On My iPhone › Auric", value: "\(inAppDocumentsTracks.count) songs (\(Formatters.formatFileSize(inAppDocumentsBytes)))")
                LabeledContent("Linked External Folders", value: "\(externalFolderTracksCount) songs (\(Formatters.formatFileSize(externalFolderBytes)))")
                LabeledContent("Total Indexed Audio", value: Formatters.formatFileSize(totalLibraryBytes))
                LabeledContent("Lossless Tracks", value: "\(losslessTrackCount) of \(appState.tracks.count)")
            } header: {
                Text("Offline Storage Breakdown")
            } footer: {
                Text("Songs stored in On My iPhone › Auric live inside the app's local container. Songs in Linked External Folders are played in-place from Files without duplicating storage.")
            }

            Section {
                NavigationLink {
                    MusicFoldersSettingsView(appState: appState, showFolderPicker: $showFolderPicker)
                } label: {
                    LabeledContent("Linked Music Folders", value: "\(appState.folders.count)")
                }

                Button {
                    Haptics.lightImpact()
                    showAudioFilePicker = true
                } label: {
                    Label("Import Audio Files to Device...", systemImage: "square.and.arrow.down")
                }
            } header: {
                Text("Local Files & Folders")
            }

            Section {
                LabeledContent("Artwork & Thumbnail Cache", value: Formatters.formatFileSize(cacheSizeBytes))

                Button("Clear Artwork & Lyrics Memory Cache") {
                    Task {
                        await ArtworkCache.shared.clearMemoryCache()
                        await DefaultLyricsManager.shared.clearCache()
                        cacheSizeBytes = await ArtworkCache.shared.cacheSizeBytes()
                        Haptics.success()
                        appState.showToast("Memory Cache Cleared", systemImage: "checkmark.circle.fill")
                    }
                }
                .foregroundStyle(AuricTheme.appleMusicRed)

                Button("Reset Animated Artwork & Artist Profile Cache") {
                    Task {
                        await AnimatedArtworkService.shared.clearMemoryCache()
                        await MusicBrainzService.shared.clearInMemoryCaches()
                        try? AppDatabase.shared.clearAnimatedArtworkCache()
                        try? AppDatabase.shared.clearArtistProfilesCache()
                        appState.reloadFromDatabase()
                        Haptics.success()
                        appState.showToast("Motion & Artist Cache Reset", systemImage: "arrow.triangle.2.circlepath")
                        if appState.onlineArtistInfoEnabled {
                            appState.resolveMissingArtistProfilesInBackground(forceRefresh: true)
                        }
                    }
                }
                .foregroundStyle(AuricTheme.appleMusicRed)

                if cacheSizeBytes > 0 {
                    Button("Rebuild Disk Artwork Cache...", role: .destructive) {
                        showClearCacheConfirmation = true
                    }
                }
            } header: {
                Text("Cache Management")
            } footer: {
                Text("Artwork thumbnails, animated HLS stream lookups, and online artist profiles are cached locally for instant offline access.")
            }
        }
        .navigationTitle("Local Files & Storage")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            "Rebuild Disk Artwork Cache?",
            isPresented: $showClearCacheConfirmation,
            titleVisibility: .visible
        ) {
            Button("Clear & Rebuild Artwork Cache", role: .destructive) {
                Task {
                    await ArtworkCache.shared.clearAllDiskAndMemoryCache()
                    await DefaultLyricsManager.shared.clearCache()
                    cacheSizeBytes = await ArtworkCache.shared.cacheSizeBytes()
                    Haptics.success()
                    appState.showToast("Rebuilding Artwork Cache...", systemImage: "arrow.clockwise")
                    await appState.rescanAllFoldersAsync()
                    cacheSizeBytes = await ArtworkCache.shared.cacheSizeBytes()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This removes cached cover thumbnails (\(Formatters.formatFileSize(cacheSizeBytes))) and rescans your folders.")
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
        .task {
            cacheSizeBytes = await ArtworkCache.shared.cacheSizeBytes()
        }
    }
}

// MARK: - Music Folders Subview

struct MusicFoldersSettingsView: View {
    @Bindable var appState: AppState
    @Binding var showFolderPicker: Bool
    @State private var folderPendingRemoval: LibraryFolderRecord?

    var body: some View {
        Form {
            Section {
                ForEach(appState.folders) { folder in
                    let count = appState.tracks.filter { $0.raw.folderId == folder.id }.count
                    HStack(spacing: 12) {
                        Image(systemName: folder.isBuiltInDocuments ? "iphone" : (folder.isAvailable ? "folder.fill" : "externaldrive.badge.exclamationmark"))
                            .foregroundStyle(folder.isAvailable ? AuricTheme.appleMusicRed : .orange)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(folder.displayName)
                                .font(.body)
                            Text(folder.isBuiltInDocuments ? "On My iPhone › Auric · \(count) songs" : (folder.isAvailable ? "\(count) songs · \(folder.relativePathHint)" : "Disconnected"))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer()

                        if !folder.isBuiltInDocuments {
                            Button(role: .destructive) {
                                folderPendingRemoval = folder
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(.red)
                                    .frame(width: 30, height: 30)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Button {
                    showFolderPicker = true
                } label: {
                    Label("Add Music Folder...", systemImage: "folder.badge.plus")
                }
            } footer: {
                Text("Add folders from the Files app or external drives, or copy songs directly into On My iPhone › Auric.")
            }
        }
        .navigationTitle("Music Folders")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(
            "Remove \"\(folderPendingRemoval?.displayName ?? "Folder")\"?",
            isPresented: Binding(
                get: { folderPendingRemoval != nil },
                set: { if !$0 { folderPendingRemoval = nil } }
            ),
            titleVisibility: .visible
        ) {
            Button("Remove Folder from Library", role: .destructive) {
                if let fid = folderPendingRemoval?.id {
                    appState.removeFolder(id: fid)
                }
                folderPendingRemoval = nil
            }
            Button("Cancel", role: .cancel) {
                folderPendingRemoval = nil
            }
        } message: {
            Text("Unlinking this folder removes its songs from your Auric library without deleting any files from your device.")
        }
    }
}

// MARK: - 4. About Submenu

struct AboutSettingsView: View {
    @Bindable var appState: AppState

    var body: some View {
        Form {
            Section {
                HStack(spacing: 16) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(AuricTheme.appleMusicRed.gradient)
                            .frame(width: 56, height: 56)
                        Image(systemName: "music.note")
                            .font(.system(size: 26, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Auric")
                            .font(.title3.bold())
                        Text("Offline Lossless Music Player")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)

                LabeledContent("Version", value: "1.0.0")
                LabeledContent("Bundle ID", value: "com.paidguy.auric")
                LabeledContent("Audio Engine", value: "AVAudioEngine Bit-Perfect")
            }

            Section("Supported Offline Formats") {
                LabeledContent("Lossless Audio", value: "FLAC, ALAC, WAV, AIFF")
                LabeledContent("Compressed Audio", value: "AAC, MP3, M4A")
                LabeledContent("Lyrics", value: "Embedded, .LRC, .TTML")
                LabeledContent("Playlists", value: "Smart Rules, .M3U, .M3U8")
            }

            Section("Open Source & Acknowledgements") {
                LabeledContent("GRDB.swift", value: "SQLite & FTS5 Engine (MIT)")
                LabeledContent("Apple Frameworks", value: "SwiftUI, AVFoundation, MediaPlayer")
            }
        }
        .navigationTitle("About Auric")
        .navigationBarTitleDisplayMode(.inline)
    }
}
