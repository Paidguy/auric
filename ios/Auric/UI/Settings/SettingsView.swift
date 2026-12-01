import GRDB
import SwiftUI
import UniformTypeIdentifiers

// MARK: - Root Settings Screen (Clean, Focused 5-Pillar Architecture)

struct SettingsView: View {
    @Bindable var appState: AppState
    @Environment(\.dismiss) private var dismiss
    var showsDoneButton: Bool = false

    @State private var showResetSettingsConfirmation = false

    private var marketingVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0"
    }

    private var eqSummaryText: String {
        if appState.audioEngine.bitPerfectMode {
            return "Bypassed (Bit-Perfect)"
        }
        return appState.audioEngine.eqEnabled
            ? appState.audioEngine.eqPreset.rawValue
            : "Off"
    }

    private var coverStyleBadgeText: String {
        switch appState.nowPlayingCoverStyle {
        case .immersiveHero: return "Full-Bleed"
        case .floatingCard: return "Floating Card"
        case .compactFramed: return "Framed"
        }
    }

    var body: some View {
        NavigationStack {
            List {
                // MARK: - 1. App Interface & Artwork
                Section {
                    NavigationLink {
                        AppInterfaceSettingsView(appState: appState)
                    } label: {
                        SettingsHubRow(
                            icon: "paintbrush.fill",
                            iconColor: AuricTheme.appleMusicRed,
                            title: "App Interface & Artwork",
                            subtitle: "Theme, cover style, animated artwork & Home layout",
                            badge: coverStyleBadgeText
                        )
                    }
                } header: {
                    Text("Appearance")
                }

                // MARK: - 2. Playback & Audio
                Section {
                    NavigationLink {
                        PlaybackSettingsView(appState: appState)
                    } label: {
                        SettingsHubRow(
                            icon: "hifispeaker.2.fill",
                            iconColor: .orange,
                            title: "Playback & Audio",
                            subtitle: "Bit-perfect output, gapless, crossfade & ReplayGain",
                            badge: appState.audioEngine.bitPerfectMode ? "Bit-Perfect" : "Standard"
                        )
                    }

                    NavigationLink {
                        EqualizerSettingsView(appState: appState)
                    } label: {
                        SettingsHubRow(
                            icon: "slider.vertical.3",
                            iconColor: .pink,
                            title: "Equalizer & Balance",
                            subtitle: "6-band parametric EQ, preamp & stereo balance",
                            badge: eqSummaryText
                        )
                    }
                } header: {
                    Text("Audio")
                }

                // MARK: - 3. Lyrics
                Section {
                    NavigationLink {
                        LyricsSettingsView(appState: appState)
                    } label: {
                        SettingsHubRow(
                            icon: "quote.bubble.fill",
                            iconColor: .purple,
                            title: "Lyrics",
                            subtitle: "Display mode, font size, alignment & online lookup",
                            badge: appState.lyricsDisplayType.shortLabel
                        )
                    }
                } header: {
                    Text("Lyrics")
                }

                // MARK: - 4. Library & Storage
                Section {
                    NavigationLink {
                        LibraryOrganizationSettingsView(appState: appState)
                    } label: {
                        SettingsHubRow(
                            icon: "books.vertical.fill",
                            iconColor: .indigo,
                            title: "Library",
                            subtitle: "Music folders, import files, categories & sorting",
                            badge: "\(appState.tracks.count) Songs"
                        )
                    }

                    NavigationLink {
                        StorageAndCacheSettingsView(appState: appState)
                    } label: {
                        SettingsHubRow(
                            icon: "internaldrive.fill",
                            iconColor: .blue,
                            title: "Storage & Cache",
                            subtitle: "Disk usage, offline artwork & cache management",
                            badge: nil
                        )
                    }
                } header: {
                    Text("Library & Storage")
                }

                // MARK: - 5. About & Reset
                Section {
                    NavigationLink {
                        AboutSettingsView(appState: appState)
                    } label: {
                        SettingsHubRow(
                            icon: "sparkles",
                            iconColor: AuricTheme.hiResGold,
                            title: "About Auric",
                            subtitle: "Version \(marketingVersion) · Native CoreAudio Engine",
                            badge: nil
                        )
                    }

                    Button(role: .destructive) {
                        showResetSettingsConfirmation = true
                    } label: {
                        Label("Reset All Settings to Defaults", systemImage: "arrow.counterclockwise")
                    }
                }
            }
            .navigationTitle("Settings")
            .toolbar {
                if showsDoneButton {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { dismiss() }
                            .fontWeight(.semibold)
                    }
                }
            }
            .confirmationDialog(
                "Reset All Settings?",
                isPresented: $showResetSettingsConfirmation,
                titleVisibility: .visible
            ) {
                Button("Reset to Defaults", role: .destructive) {
                    Haptics.mediumImpact()
                    appState.resetSettingsToDefault()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Your music library, playlists, and imported audio files will not be affected.")
            }
        }
    }
}

// MARK: - Reusable Settings Hub Row

private struct SettingsHubRow: View {
    let icon: String
    let iconColor: Color
    let title: String
    let subtitle: String
    let badge: String?

    var body: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(iconColor.gradient)
                    .frame(width: 32, height: 32)

                Image(systemName: icon)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)

                    Spacer(minLength: 4)

                    if let badge, !badge.isEmpty {
                        Text(badge)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 3)
    }
}

// MARK: - 1. App Interface & Artwork Settings

struct AppInterfaceSettingsView: View {
    @Bindable var appState: AppState

    var body: some View {
        List {
            Section {
                Picker("Appearance", selection: $appState.appearanceMode) {
                    ForEach(AppAppearanceMode.allCases) { mode in
                        Text(mode.displayName)
                            .tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Toggle(isOn: $appState.hapticsEnabled) {
                    Label("Haptic Feedback", systemImage: "hand.tap")
                }
            } header: {
                Text("Theme & Interaction")
            }

            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Cover Presentation")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)

                    HStack(spacing: 10) {
                        ForEach(NowPlayingCoverStyle.allCases) { style in
                            CoverStylePreviewCard(
                                style: style,
                                isSelected: appState.nowPlayingCoverStyle == style
                            ) {
                                Haptics.selection()
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.84)) {
                                    appState.nowPlayingCoverStyle = style
                                }
                            }
                        }
                    }
                }
                .padding(.vertical, 4)

                Picker("Backdrop Style", selection: $appState.nowPlayingBackdropStyle) {
                    ForEach(NowPlayingBackdropStyle.allCases) { style in
                        Label(style.shortLabel, systemImage: style.systemImage)
                            .tag(style)
                    }
                }
            } header: {
                Text("Now Playing Layout")
            } footer: {
                Text(appState.nowPlayingCoverStyle.subtitle)
            }

            Section {
                Toggle(isOn: $appState.animatedArtworkEnabled) {
                    Label("Animated Artwork", systemImage: "sparkles.tv")
                }

                if appState.animatedArtworkEnabled {
                    Toggle(isOn: $appState.lockScreenAnimatedArtworkEnabled) {
                        Label("Lock Screen Motion Artwork", systemImage: "iphone.badge.play")
                    }
                }

                Toggle(isOn: $appState.onlineArtworkFallbackEnabled) {
                    Label("Fetch Missing Album Covers", systemImage: "photo.badge.arrow.down")
                }

                Toggle(isOn: $appState.onlineArtistInfoEnabled) {
                    Label("Fetch Artist Portraits", systemImage: "person.crop.circle.badge.plus")
                }
            } header: {
                Text("Artwork & Motion")
            } footer: {
                Text("Animated covers automatically match the exact framing of static artwork with seamless transitions.")
            }

            Section {
                NavigationLink {
                    HomeCustomizationSettingsView(appState: appState)
                } label: {
                    HStack {
                        Label("Home Screen Sections", systemImage: "rectangle.grid.1x2")
                        Spacer()
                        Text("\(appState.visibleHomeSections.count) Visible")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Home Screen")
            }
        }
        .navigationTitle("App Interface")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct CoverStylePreviewCard: View {
    let style: NowPlayingCoverStyle
    let isSelected: Bool
    let action: () -> Void

    private var shortTitle: String {
        switch style {
        case .immersiveHero: return "Full-Bleed"
        case .floatingCard: return "Floating"
        case .compactFramed: return "Framed"
        }
    }

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [
                                    Color(red: 0.22, green: 0.14, blue: 0.34),
                                    Color(red: 0.08, green: 0.07, blue: 0.12)
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(height: 98)

                    switch style {
                    case .immersiveHero:
                        VStack(spacing: 0) {
                            LinearGradient(
                                colors: [
                                    AuricTheme.appleMusicRed.opacity(0.92),
                                    Color.purple.opacity(0.75),
                                    Color.clear
                                ],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .frame(height: 66)
                            Spacer(minLength: 0)
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                    case .floatingCard:
                        VStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [AuricTheme.appleMusicRed, .purple],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 46, height: 46)
                                .shadow(color: .black.opacity(0.45), radius: 6, y: 3)
                                .padding(.top, 12)
                            Spacer()
                        }

                    case .compactFramed:
                        VStack {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(
                                    LinearGradient(
                                        colors: [AuricTheme.appleMusicRed.opacity(0.85), .indigo],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .frame(width: 38, height: 38)
                                .overlay {
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.32), lineWidth: 1)
                                }
                                .padding(.top, 16)
                            Spacer()
                        }
                    }

                    // Mini playback lines at bottom of preview
                    VStack(spacing: 4) {
                        Spacer()
                        Capsule()
                            .fill(Color.white.opacity(0.75))
                            .frame(width: 44, height: 3)
                        Capsule()
                            .fill(Color.white.opacity(0.35))
                            .frame(width: 54, height: 2)
                            .padding(.bottom, 10)
                    }
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(
                            isSelected ? AuricTheme.appleMusicRed : Color.primary.opacity(0.12),
                            lineWidth: isSelected ? 2 : 1
                        )
                }

                Text(shortTitle)
                    .font(.caption.weight(isSelected ? .semibold : .medium))
                    .foregroundStyle(isSelected ? AuricTheme.appleMusicRed : .primary)
                    .lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Home Screen Customization View

struct HomeCustomizationSettingsView: View {
    @Bindable var appState: AppState

    var body: some View {
        List {
            Section {
                ForEach(appState.orderedHomeSections) { section in
                    let isVisible = appState.isHomeSectionEnabled(section)
                    Button {
                        Haptics.selection()
                        appState.setHomeSection(section, enabled: !isVisible)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: isVisible ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(isVisible ? AuricTheme.appleMusicRed : .secondary)

                            Image(systemName: section.systemImage)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(.primary)
                                .frame(width: 24)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(section.title)
                                    .font(.body)
                                    .foregroundStyle(.primary)

                                Text(section.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)
                }
                .onMove { source, destination in
                    appState.moveHomeSections(from: source, to: destination)
                }
            } header: {
                Text("Sections & Order")
            } footer: {
                Text("Tap to show or hide sections on Home. Drag the reorder handles to change their order.")
            }

            Section {
                Button {
                    Haptics.lightImpact()
                    appState.resetHomeSectionsToDefault()
                } label: {
                    Label("Restore Default Home Layout", systemImage: "arrow.counterclockwise")
                }
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Home Screen")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Library Categories Customization View (Used by LibraryView "Edit" & Settings)

struct LibraryCategoriesCustomizationView: View {
    @Bindable var appState: AppState

    var body: some View {
        List {
            Section {
                ForEach(appState.orderedLibrarySections) { section in
                    let isVisible = appState.isLibrarySectionEnabled(section)
                    Button {
                        Haptics.selection()
                        appState.setLibrarySection(section, enabled: !isVisible)
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: isVisible ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 20, weight: .semibold))
                                .foregroundStyle(isVisible ? AuricTheme.appleMusicRed : .secondary)

                            Image(systemName: section.systemImage)
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(AuricTheme.appleMusicRed)
                                .frame(width: 24)

                            Text(section.title)
                                .font(.body)
                                .foregroundStyle(.primary)

                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)
                }
                .onMove { source, destination in
                    appState.moveLibrarySections(from: source, to: destination)
                }
            } header: {
                Text("Library Categories")
            } footer: {
                Text("Choose which categories appear in your Library and drag to reorder them.")
            }

            Section {
                Button {
                    Haptics.lightImpact()
                    appState.resetLibrarySectionsToDefault()
                } label: {
                    Label("Restore Default Categories", systemImage: "arrow.counterclockwise")
                }
            }
        }
        .environment(\.editMode, .constant(.active))
        .navigationTitle("Library Categories")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 2. Playback & Audio Settings

struct PlaybackSettingsView: View {
    @Bindable var appState: AppState

    private var engine: AudioPlayerEngine {
        appState.audioEngine
    }

    var body: some View {
        @Bindable var bindableEngine = engine

        List {
            Section {
                Toggle(isOn: $bindableEngine.bitPerfectMode) {
                    VStack(alignment: .leading, spacing: 2) {
                        Label("Lossless Bit-Perfect Output", systemImage: "checkmark.seal.fill")
                        Text("Bypasses EQ, crossfade, and volume normalization for direct hardware sample rate matching")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle(isOn: $bindableEngine.gaplessEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Label("Gapless Playback", systemImage: "infinity")
                        Text("Pre-buffers upcoming tracks for zero-latency album transitions")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle(isOn: $appState.showQualityBadgeInNowPlaying) {
                    Label("Show Audio Quality Badge", systemImage: "waveform.badge.magnifyingglass")
                }
            } header: {
                Text("Lossless Engine")
            }

            Section {
                Toggle(isOn: $bindableEngine.replayGainEnabled) {
                    Label("Sound Check (ReplayGain)", systemImage: "dial.medium")
                }
                .disabled(engine.bitPerfectMode)

                if engine.replayGainEnabled && !engine.bitPerfectMode {
                    Picker("ReplayGain Mode", selection: $bindableEngine.replayGainMode) {
                        ForEach(ReplayGainMode.allCases) { mode in
                            Text(mode.rawValue).tag(mode)
                        }
                    }
                }
            } header: {
                Text("Loudness Normalization")
            } footer: {
                if engine.bitPerfectMode {
                    Text("Sound Check is automatically bypassed while Bit-Perfect Output is enabled.")
                } else {
                    Text("Normalizes loudness differences across tracks or albums using embedded ReplayGain tags.")
                }
            }

            Section {
                Toggle(isOn: $bindableEngine.crossfadeEnabled) {
                    Label("Crossfade Songs", systemImage: "waveform.path.ecg")
                }
                .disabled(engine.bitPerfectMode)

                if engine.crossfadeEnabled && !engine.bitPerfectMode {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Crossfade Duration")
                                .font(.subheadline)
                            Spacer()
                            Text(String(format: "%.1f s", engine.crossfadeSeconds))
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $bindableEngine.crossfadeSeconds, in: 1.0...12.0, step: 0.5)
                    }
                }
            } header: {
                Text("Transitions")
            }

            Section {
                LabeledContent("Output Route", value: engine.signalPath.output.routeName)
                LabeledContent(
                    "Hardware Sample Rate",
                    value: Formatters.formatSampleRate(engine.signalPath.output.hardwareSampleRate)
                )
                LabeledContent("Signal Status", value: engine.signalPath.verification.badgeTitle)
            } header: {
                Text("Active Signal Path")
            }
        }
        .navigationTitle("Playback & Audio")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Equalizer & Stereo Balance Settings

struct EqualizerSettingsView: View {
    @Bindable var appState: AppState

    private var engine: AudioPlayerEngine {
        appState.audioEngine
    }

    var body: some View {
        @Bindable var bindableEngine = engine

        List {
            if engine.bitPerfectMode {
                Section {
                    HStack(spacing: 12) {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(AuricTheme.bitPerfectGreen)
                            .font(.title3)

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Bit-Perfect Output is Active")
                                .font(.subheadline.weight(.semibold))
                            Text("Disable Bit-Perfect Output in Playback & Audio settings to use the 6-band equalizer and stereo balance.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }

            Section {
                Toggle("Enable Equalizer", isOn: $bindableEngine.eqEnabled)
                    .disabled(engine.bitPerfectMode)

                Picker("Preset", selection: $bindableEngine.eqPreset) {
                    ForEach(EQPreset.allCases) { preset in
                        Text(preset.rawValue).tag(preset)
                    }
                }
                .disabled(engine.bitPerfectMode || !engine.eqEnabled)
            } header: {
                Text("6-Band Parametric Equalizer")
            }

            if engine.eqEnabled && !engine.bitPerfectMode {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("Preamp Gain")
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            Text(String(format: "%+.1f dB", engine.preampGainDb))
                                .font(.subheadline.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(
                            value: Binding(
                                get: { Double(engine.preampGainDb) },
                                set: { engine.preampGainDb = Float($0) }
                            ),
                            in: -12.0...12.0,
                            step: 0.5
                        )
                    }

                    let gains = engine.activeEQGainsDb
                    ForEach(Array(EQPreset.bandFrequenciesLabels.enumerated()), id: \.offset) { idx, label in
                        let gain: Float = idx < gains.count ? gains[idx] : 0
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(label)
                                    .font(.subheadline.weight(.medium))
                                Spacer()
                                Text(String(format: "%+.1f dB", gain))
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            Slider(
                                value: Binding(
                                    get: { Double(gain) },
                                    set: { engine.updateEQBand(index: idx, gainDb: Float($0)) }
                                ),
                                in: -12.0...12.0,
                                step: 0.5
                            )
                        }
                    }

                    Button("Flatten All Bands (0 dB)") {
                        Haptics.selection()
                        engine.eqPreset = .flat
                        engine.preampGainDb = 0.0
                    }
                    .font(.subheadline.weight(.medium))
                } header: {
                    Text("Frequency Bands")
                }
            }

            Section {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text("Left / Right Balance")
                            .font(.subheadline)
                        Spacer()
                        Text(balanceDescription(engine.stereoBalance))
                            .font(.subheadline.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }

                    Slider(value: $bindableEngine.stereoBalance, in: -1.0...1.0, step: 0.05)
                        .disabled(engine.bitPerfectMode)

                    if abs(engine.stereoBalance) > 0.01 {
                        Button("Center Balance") {
                            Haptics.selection()
                            engine.stereoBalance = 0.0
                        }
                        .font(.caption.weight(.semibold))
                    }
                }
            } header: {
                Text("Stereo Balance")
            }
        }
        .navigationTitle("Equalizer & Balance")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func balanceDescription(_ value: Float) -> String {
        if abs(value) < 0.02 { return "Center" }
        let pct = Int(round(abs(value) * 100))
        return value < 0 ? "L \(pct)%" : "R \(pct)%"
    }
}

// MARK: - 3. Lyrics Settings

struct LyricsSettingsView: View {
    @Bindable var appState: AppState

    var body: some View {
        List {
            Section {
                ForEach(LyricsDisplayType.allCases) { mode in
                    Button {
                        Haptics.selection()
                        appState.lyricsDisplayType = mode
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: mode.systemImage)
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(AuricTheme.appleMusicRed)
                                .frame(width: 26)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(mode.displayName)
                                    .font(.body.weight(.medium))
                                    .foregroundStyle(.primary)
                                Text(mode.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            if appState.lyricsDisplayType == mode {
                                Image(systemName: "checkmark")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(AuricTheme.appleMusicRed)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("Lyrics Display Mode")
            }

            Section {
                Picker("Font Size", selection: $appState.lyricsFontSizePreset) {
                    ForEach(LyricsFontSizePreset.allCases) { preset in
                        Text(preset.displayName).tag(preset)
                    }
                }

                Picker("Text Alignment", selection: $appState.lyricsTextAlignment) {
                    ForEach(LyricsTextAlignmentOption.allCases) { alignment in
                        Label(alignment.displayName, systemImage: alignment.systemImage)
                            .tag(alignment)
                    }
                }
                .pickerStyle(.segmented)

                Toggle(isOn: $appState.showLyricsTranslations) {
                    Label("Show Translations", systemImage: "character.book.closed")
                }
            } header: {
                Text("Typography & Layout")
            }

            Section {
                Toggle(isOn: $appState.onlineLyricsEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Label("Online Synced Lyrics Lookup", systemImage: "network")
                        Text("Automatically searches LRCLIB when a song has no embedded or sidecar .lrc lyrics")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("Lyrics Sources")
            }
        }
        .navigationTitle("Lyrics")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 4. Library Settings

struct LibraryOrganizationSettingsView: View {
    @Bindable var appState: AppState
    @State private var showFolderPicker = false
    @State private var showAudioFilePicker = false

    var body: some View {
        List {
            Section {
                Button {
                    showFolderPicker = true
                } label: {
                    Label("Add External Music Folder...", systemImage: "folder.badge.plus")
                }

                Button {
                    showAudioFilePicker = true
                } label: {
                    Label("Import Audio Files...", systemImage: "square.and.arrow.down")
                }

                Button {
                    Haptics.lightImpact()
                    appState.rescanAllFolders()
                } label: {
                    HStack {
                        Label("Rescan Music Library", systemImage: "arrow.clockwise")
                        if appState.scanProgress.isScanning {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(appState.scanProgress.isScanning)
            } header: {
                Text("Music Sources")
            }

            if !appState.folders.isEmpty {
                Section {
                    ForEach(appState.folders) { folder in
                        HStack {
                            Image(systemName: folder.isBuiltInDocuments ? "iphone" : "folder.fill")
                                .foregroundStyle(AuricTheme.appleMusicRed)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(folder.displayName)
                                    .font(.body)
                                Text(folder.relativePathHint)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                        }
                        .swipeActions(edge: .trailing) {
                            if !folder.isBuiltInDocuments, let folderId = folder.id {
                                Button(role: .destructive) {
                                    appState.removeFolder(id: folderId)
                                } label: {
                                    Label("Remove", systemImage: "trash")
                                }
                            }
                        }
                    }
                } header: {
                    Text("Watched Folders (\(appState.folders.count))")
                }
            }

            Section {
                NavigationLink {
                    LibraryCategoriesCustomizationView(appState: appState)
                } label: {
                    HStack {
                        Label("Library Categories", systemImage: "list.bullet.indent")
                        Spacer()
                        Text("\(appState.visibleLibrarySections.count) Visible")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }

                Picker("Album Grid Columns", selection: $appState.albumGridColumns) {
                    ForEach(AlbumGridColumnCount.allCases) { col in
                        Text(col.shortLabel).tag(col)
                    }
                }
                .pickerStyle(.segmented)

                Picker("Default Songs Sort", selection: $appState.defaultTrackSortOrder) {
                    ForEach(TrackSortOrder.allCases) { order in
                        Text(order.rawValue).tag(order)
                    }
                }

                Picker("Default Albums Sort", selection: $appState.defaultAlbumSortOrder) {
                    ForEach(AlbumSortOrder.allCases) { order in
                        Text(order.rawValue).tag(order)
                    }
                }

                Picker("Default Artists Sort", selection: $appState.defaultArtistSortOrder) {
                    ForEach(ArtistSortOrder.allCases) { order in
                        Text(order.rawValue).tag(order)
                    }
                }

                Picker("Default Playlists Sort", selection: $appState.defaultPlaylistListSortOrder) {
                    ForEach(PlaylistListSortOrder.allCases) { order in
                        Text(order.rawValue).tag(order)
                    }
                }
            } header: {
                Text("Categories, Grid & Sorting")
            }
        }
        .navigationTitle("Library")
        .navigationBarTitleDisplayMode(.inline)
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

// MARK: - 5. Storage & Cache Settings

struct StorageAndCacheSettingsView: View {
    @Bindable var appState: AppState

    private struct StorageMetrics: Sendable {
        var importedAudioBytes: Int64 = 0
        var artworkCacheBytes: Int64 = 0
        var databaseBytes: Int64 = 0

        var totalBytes: Int64 {
            importedAudioBytes + artworkCacheBytes + databaseBytes
        }
    }

    @State private var metrics = StorageMetrics()
    @State private var isCalculating = true
    @State private var isRefreshingArtwork = false
    @State private var showClearCacheConfirmation = false

    var body: some View {
        List {
            Section {
                LabeledContent("Tracks Indexed", value: "\(appState.tracks.count)")
                LabeledContent("Albums", value: "\(appState.albums.count)")
                LabeledContent("Artists", value: "\(appState.artists.count)")
                LabeledContent("Playlists", value: "\(appState.playlists.count)")
            } header: {
                Text("Library Index")
            }

            Section {
                if isCalculating {
                    HStack {
                        Text("Calculating Storage Usage...")
                            .foregroundStyle(.secondary)
                        Spacer()
                        ProgressView()
                    }
                } else {
                    LabeledContent("Imported Audio Files", value: Formatters.formatFileSize(metrics.importedAudioBytes))
                    LabeledContent("Artwork Cache", value: Formatters.formatFileSize(metrics.artworkCacheBytes))
                    LabeledContent("Library & Lyrics Database", value: Formatters.formatFileSize(metrics.databaseBytes))
                    LabeledContent("Total App Storage", value: Formatters.formatFileSize(metrics.totalBytes))
                        .fontWeight(.semibold)
                }
            } header: {
                Text("Disk Usage")
            }

            Section {
                Button {
                    Haptics.lightImpact()
                    isRefreshingArtwork = true
                    appState.resolveMissingArtworkInBackground(forceAllMissing: true)
                    appState.resolveMissingArtistProfilesInBackground(forceRefresh: true)
                    appState.showToast("Fetching Missing Artwork in Background", systemImage: "photo.badge.arrow.down")
                    Task {
                        try? await Task.sleep(nanoseconds: 1_500_000_000)
                        isRefreshingArtwork = false
                        await refreshStorageMetrics()
                    }
                } label: {
                    HStack {
                        Label("Download Missing Album & Artist Artwork", systemImage: "photo.badge.arrow.down")
                        if isRefreshingArtwork {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(isRefreshingArtwork)

                Button(role: .destructive) {
                    showClearCacheConfirmation = true
                } label: {
                    Label("Clear Artwork & Lyrics Cache...", systemImage: "trash")
                }
            } header: {
                Text("Cache Maintenance")
            } footer: {
                Text("Clearing the cache removes downloaded covers, motion artwork metadata, and cached online lyrics without touching your music files.")
            }
        }
        .navigationTitle("Storage & Cache")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            await refreshStorageMetrics()
        }
        .confirmationDialog(
            "Clear Artwork & Lyrics Cache?",
            isPresented: $showClearCacheConfirmation,
            titleVisibility: .visible
        ) {
            Button("Clear Cached Media", role: .destructive) {
                Haptics.mediumImpact()
                Task {
                    await clearAllCaches()
                    await refreshStorageMetrics()
                }
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func refreshStorageMetrics() async {
        isCalculating = true
        let artBytes = await ArtworkCache.shared.cacheSizeBytes()
        let diskStats = await Task.detached(priority: .utility) { () -> (Int64, Int64) in
            let fm = FileManager.default
            var importedBytes: Int64 = 0
            if let docsURL = try? fm.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: false) {
                let importedDir = docsURL.appendingPathComponent("Imported", isDirectory: true)
                if let enumerator = fm.enumerator(at: importedDir, includingPropertiesForKeys: [.fileSizeKey]) {
                    for case let fileURL as URL in enumerator {
                        if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                            importedBytes += Int64(size)
                        }
                    }
                }
            }
            var dbBytes: Int64 = 0
            if let appSupport = try? fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: false) {
                let dbDir = appSupport.appendingPathComponent("AuricDatabase", isDirectory: true)
                if let enumerator = fm.enumerator(at: dbDir, includingPropertiesForKeys: [.fileSizeKey]) {
                    for case let fileURL as URL in enumerator {
                        if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                            dbBytes += Int64(size)
                        }
                    }
                }
            }
            return (importedBytes, dbBytes)
        }.value

        metrics = StorageMetrics(
            importedAudioBytes: diskStats.0,
            artworkCacheBytes: artBytes,
            databaseBytes: diskStats.1
        )
        isCalculating = false
    }

    private func clearAllCaches() async {
        await ArtworkCache.shared.clearAllDiskAndMemoryCache()
        await DefaultLyricsManager.shared.clearCache()
        await AnimatedArtworkProvider.shared.clearMemoryCache()
        try? appState.database.clearAnimatedArtworkCache()
        try? appState.database.clearArtistProfilesCache()
        _ = try? await appState.database.dbWriter.write { db in
            try LyricsCacheRecord.deleteAll(db)
        }
        appState.reloadFromDatabase()
        appState.showToast("Cleared Artwork & Lyrics Cache", systemImage: "checkmark.circle.fill")
    }
}

// MARK: - 6. About Auric View

struct AboutSettingsView: View {
    let appState: AppState

    private var marketingVersion: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0"
    }

    private var buildNumber: String {
        (Bundle.main.infoDictionary?["CFBundleVersion"] as? String) ?? "1"
    }

    var body: some View {
        List {
            Section {
                VStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(AuricTheme.appleMusicRed.gradient)
                            .frame(width: 76, height: 76)
                            .shadow(color: AuricTheme.appleMusicRed.opacity(0.35), radius: 14, y: 6)

                        Image(systemName: "waveform")
                            .font(.system(size: 34, weight: .bold))
                            .foregroundStyle(.white)
                    }

                    Text("Auric")
                        .font(.title2.weight(.bold))

                    Text("Version \(marketingVersion) (\(buildNumber))")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            }

            Section {
                LabeledContent("Audio Engine", value: "CoreAudio AVAudioEngine")
                LabeledContent("Supported Formats", value: "FLAC, ALAC, WAV, AIFF, AAC, MP3")
                LabeledContent("Lyrics Engine", value: "TTML, Enhanced LRC & LRCLIB")
                LabeledContent("Artwork Pipeline", value: "Unified Static & HLS Motion Stage")
            } header: {
                Text("Architecture")
            }
        }
        .navigationTitle("About Auric")
        .navigationBarTitleDisplayMode(.inline)
    }
}
