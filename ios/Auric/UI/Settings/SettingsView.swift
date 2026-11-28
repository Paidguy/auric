import SwiftUI

struct SettingsView: View {
    @Bindable var appState: AppState
    @State private var showFolderPicker = false
    @State private var showEqualizerSheet = false
    @State private var showBackupImportPicker = false
    @State private var cacheSizeBytes: Int64 = 0
    @State private var searchText: String = ""
    @State private var profileName: String = "Set up your profile"
    @State private var supportProgress: Double = 0.18

    var body: some View {
        @Bindable var audioEngine = appState.audioEngine
        NavigationStack {
            List {
                // Group 1: Appearance, Layouts, Playback & Lyrics
                Section("Personalisation & Audio Engine") {
                    NavigationLink {
                        CustomisationStudioView(appState: appState)
                    } label: {
                        settingsCategoryRow(
                            icon: "paintpalette.fill",
                            tint: AuricTheme.appleMusicRed,
                            title: "Appearance & Layout Studio",
                            subtitle: "Live theme preview, dynamic palette, player styles & gestures",
                            badge: appState.appearanceMode.displayName
                        )
                    }

                    NavigationLink {
                        AudioEngineSettingsSubView(appState: appState, showEqualizerSheet: $showEqualizerSheet)
                    } label: {
                        settingsCategoryRow(
                            icon: "hifispeaker.fill",
                            tint: AuricTheme.appleMusicRed,
                            title: "Audio Output, DSP & Playback",
                            subtitle: "6-Band Parametric EQ, AutoEq, ReplayGain & Crossfade",
                            badge: audioEngine.bitPerfectMode ? "Bit-Perfect" : nil
                        )
                    }

                    NavigationLink {
                        LyricsMetadataSettingsSubView(appState: appState)
                    } label: {
                        settingsCategoryRow(
                            icon: "quote.bubble.fill",
                            tint: AuricTheme.appleMusicRed,
                            title: "Synced Lyrics & Stage",
                            subtitle: "Translation, romanization, LRC offset & display options",
                            badge: appState.lyricsTextSize.rawValue
                        )
                    }
                }

                // Group 2: Priority Waterfall Engines
                Section("Online Priority Waterfalls") {
                    NavigationLink {
                        LyricsProviderPriorityView(appState: appState)
                    } label: {
                        settingsCategoryRow(
                            icon: "music.note.list",
                            tint: AuricTheme.appleMusicRed,
                            title: "Lyrics Provider Priority",
                            subtitle: "Reorder & test synced lyrics waterfall sources",
                            badge: "\(appState.lyricsProviders.filter { $0.isEnabled }.count) enabled"
                        )
                    }

                    NavigationLink {
                        MetadataProviderPriorityView(appState: appState)
                    } label: {
                        settingsCategoryRow(
                            icon: "tag.fill",
                            tint: AuricTheme.appleMusicRed,
                            title: "Metadata & Artwork Priority",
                            subtitle: "1400px cover art, ID3/Vorbis tags & ReplayGain waterfall",
                            badge: appState.metadataProviders.first(where: { $0.isEnabled })?.name ?? "Deezer"
                        )
                    }
                }

                // Group 3: Local Library & Watched Folders
                Section("Music Sources & Library") {
                    NavigationLink {
                        LibraryFoldersSettingsSubView(appState: appState, showFolderPicker: $showFolderPicker)
                    } label: {
                        settingsCategoryRow(
                            icon: "folder.fill",
                            tint: AuricTheme.appleMusicRed,
                            title: "Local Library & Watched Folders",
                            subtitle: "Scan lossless directories & detect duplicates",
                            badge: "\(appState.folders.count) folders"
                        )
                    }
                }

                // Group 4: Storage & Cache, Backup & Restore, About & Legal
                Section("System, Backup & Legal") {
                    NavigationLink {
                        StorageBackupSettingsSubView(
                            appState: appState,
                            showBackupImportPicker: $showBackupImportPicker,
                            cacheSizeBytes: $cacheSizeBytes
                        )
                    } label: {
                        settingsCategoryRow(
                            icon: "externaldrive.fill",
                            tint: AuricTheme.appleMusicRed,
                            title: "Storage, Cache & JSON Backup",
                            subtitle: "Manage cached artwork, lyrics index & configuration snapshots",
                            badge: Formatters.formatFileSize(cacheSizeBytes)
                        )
                    }

                    NavigationLink {
                        AboutAuricSubView()
                    } label: {
                        settingsCategoryRow(
                            icon: "info.circle.fill",
                            tint: AuricTheme.appleMusicRed,
                            title: "About Auric & Licensing",
                            subtitle: "Version 1.0.0 • com.paidguy.auric • Non-Commercial",
                            badge: "v1.0.0"
                        )
                    }
                }
            }
            .navigationTitle("Settings")
            .searchable(text: $searchText, prompt: "Search settings")
            .sheet(isPresented: $showFolderPicker) {
                FolderDocumentPicker { url in
                    appState.addExternalFolderAndScan(url: url)
                }
            }
            .sheet(isPresented: $showEqualizerSheet) {
                EqualizerSheetView(appState: appState)
            }
            .sheet(isPresented: $showBackupImportPicker) {
                JSONBackupDocumentPicker { url in
                    appState.importBackupJSON(from: url)
                }
            }
            .task {
                cacheSizeBytes = await ArtworkCache.shared.cacheSizeBytes()
            }
        }
    }

    private func settingsCategoryRow(
        icon: String,
        tint: Color,
        title: String,
        subtitle: String,
        badge: String?
    ) -> some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(tint.opacity(0.16))
                    .frame(width: 34, height: 34)
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(tint)
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            if let badge {
                Text(badge)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - 1. Visual Customisation Studio with Live Preview

struct CustomisationStudioView: View {
    @Bindable var appState: AppState
    @State private var showResetConfirmation = false
    @State private var previewMode: Int = 0

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Live Interactive Player & Theme Preview Card
                livePreviewCard

                // Theme Mode Visual Selector Cards
                VStack(alignment: .leading, spacing: 10) {
                    sectionHeader(title: "Surface Theme", subtitle: "Choose the chassis background and contrast profile")

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(AppAppearanceMode.allCases) { mode in
                            let isSelected = appState.appearanceMode == mode
                            Button {
                                Haptics.selection()
                                appState.appearanceMode = mode
                            } label: {
                                HStack(spacing: 10) {
                                    Circle()
                                        .fill(mode == .light ? Color.white : (mode == .oledBlack ? Color.black : Color(red: 0.12, green: 0.13, blue: 0.18)))
                                        .frame(width: 22, height: 22)
                                        .overlay(Circle().strokeBorder(Color.primary.opacity(0.2), lineWidth: 1))

                                    Text(mode.displayName)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Spacer()
                                    if isSelected {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(appState.accentColor.color)
                                    }
                                }
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(isSelected ? appState.accentColor.color.opacity(0.14) : Color.primary.opacity(0.05))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(isSelected ? appState.accentColor.color : Color.primary.opacity(0.08), lineWidth: isSelected ? 1.5 : 0.75)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Accent Palette Visual Grid
                VStack(alignment: .leading, spacing: 10) {
                    sectionHeader(title: "Accent Finish", subtitle: "Applied to active controls, scrubbers, and badges")

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        ForEach(AppAccentColor.allCases) { accent in
                            let isSelected = appState.accentColor == accent
                            Button {
                                Haptics.selection()
                                appState.accentColor = accent
                            } label: {
                                HStack(spacing: 10) {
                                    Circle()
                                        .fill(accent.color)
                                        .frame(width: 20, height: 20)
                                    Text(accent.displayName)
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(.primary)
                                        .lineLimit(1)
                                    Spacer()
                                    if isSelected {
                                        Image(systemName: "checkmark")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(accent.color)
                                    }
                                }
                                .padding(12)
                                .background(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .fill(isSelected ? accent.color.opacity(0.15) : Color.primary.opacity(0.05))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(isSelected ? accent.color : Color.primary.opacity(0.08), lineWidth: isSelected ? 1.5 : 0.75)
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                // Now Playing Layout Visual Cards
                VStack(alignment: .leading, spacing: 10) {
                    sectionHeader(title: "Now Playing Architecture", subtitle: "Select the control deck and telemetry arrangement")

                    ForEach(NowPlayingLayoutStyle.allCases) { layout in
                        let isSelected = appState.nowPlayingLayout == layout
                        Button {
                            Haptics.selection()
                            appState.nowPlayingLayout = layout
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: layout == .classicStudio ? "rectangle.portrait.split.2x1" : (layout == .audiophileConsole ? "waveform.path.ecg.rectangle" : "square.inset.filled"))
                                    .font(.title3)
                                    .foregroundStyle(isSelected ? appState.accentColor.color : .secondary)
                                    .frame(width: 32)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(layout.displayName)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(layout.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(appState.accentColor.color)
                                }
                            }
                            .padding(14)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(isSelected ? appState.accentColor.color.opacity(0.14) : Color.primary.opacity(0.05))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(isSelected ? appState.accentColor.color : Color.primary.opacity(0.08), lineWidth: isSelected ? 1.5 : 0.75)
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Animated Cover Motion & Corner Style
                VStack(alignment: .leading, spacing: 12) {
                    sectionHeader(title: "Living Cover Art & Geometry", subtitle: "Configure animated album sleeves and corner radius")

                    ForEach(ArtworkMotionStyle.allCases) { style in
                        let isSelected = appState.artworkMotionStyle == style
                        Button {
                            Haptics.selection()
                            appState.artworkMotionStyle = style
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: style == .livingVinyl ? "opticaldisc.fill" : (style == .turntablePlatter ? "record.circle.fill" : (style == .breathingShimmer ? "sparkles" : "photo")))
                                    .foregroundStyle(isSelected ? appState.accentColor.color : .secondary)
                                    .frame(width: 26)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(style.displayName)
                                        .font(.subheadline.weight(.semibold))
                                        .foregroundStyle(.primary)
                                    Text(style.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if isSelected {
                                    Image(systemName: "checkmark.circle.fill")
                                        .foregroundStyle(appState.accentColor.color)
                                }
                            }
                            .padding(12)
                            .background(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(isSelected ? appState.accentColor.color.opacity(0.14) : Color.primary.opacity(0.05))
                            )
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(isSelected ? appState.accentColor.color : Color.primary.opacity(0.08), lineWidth: isSelected ? 1.5 : 0.75)
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    Picker("Cover Corner Shape", selection: $appState.artworkCornerStyle) {
                        ForEach(ArtworkCornerStyle.allCases) { corner in
                            Text(corner.displayName).tag(corner)
                        }
                    }
                    .pickerStyle(.segmented)
                }

                // Scrubber, Visualizer & List Density Controls
                VStack(alignment: .leading, spacing: 14) {
                    sectionHeader(title: "Scrubber, Visualizer & Library Layout", subtitle: "Fine-tune timeline controls and browsing density")

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Seek Scrubber Style")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Picker("Seek Scrubber Style", selection: $appState.scrubberStyle) {
                            ForEach(ScrubberStyle.allCases) { s in
                                Text(s.displayName).tag(s)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Real-Time Spectrum Visualizer")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Picker("Spectrum Visualizer", selection: $appState.visualizerStyle) {
                            ForEach(VisualizerStyle.allCases) { v in
                                Text(v.displayName).tag(v)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Library Track Row Density")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Picker("Row Density", selection: $appState.libraryDensity) {
                            ForEach(LibraryDensity.allCases) { d in
                                Text(d.displayName).tag(d)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text("Album Grid Columns")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                        Picker("Album Grid Columns", selection: $appState.albumGridColumns) {
                            ForEach(AlbumGridColumns.allCases) { c in
                                Text(c.displayName).tag(c)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    Toggle("Show Lossless / Sample Rate Badges in Lists", isOn: $appState.showQualityBadgesInLists)
                    Toggle("Show Track Numbers in Lists", isOn: $appState.showTrackNumbersInLists)
                    Toggle("3D Touch-Tilt Specular Effect on Artwork", isOn: $appState.enable3DTouchTilt)
                }
                .padding(16)
                .auricGlassCard(cornerRadius: 18)
            }
            .padding(20)
            .padding(.bottom, 90)
        }
        .navigationTitle("Customisation Studio")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Reset") {
                    Haptics.lightImpact()
                    showResetConfirmation = true
                }
            }
        }
        .alert("Restore Default Appearance?", isPresented: $showResetConfirmation) {
            Button("Cancel", role: .cancel) {}
            Button("Restore Defaults", role: .destructive) {
                appState.resetAllCustomisationsToDefault()
            }
        } message: {
            Text("This will reset all theme, layout, and player customisations back to Auric's factory defaults.")
        }
    }

    private var livePreviewCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label("LIVE INTERACTIVE PREVIEW", systemImage: "sparkles")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(appState.accentColor.color)
                Spacer()
                Text(appState.nowPlayingLayout.displayName)
                    .font(.caption2.monospaced())
                    .foregroundStyle(.secondary)
            }

            Picker("Preview Screen", selection: $previewMode) {
                Text("Now Playing").tag(0)
                Text("Listen Now").tag(1)
                Text("Library").tag(2)
            }
            .pickerStyle(.segmented)

            HStack(spacing: 16) {
                ZStack {
                    RoundedRectangle(cornerRadius: min(28, appState.artworkCornerStyle.cornerRadius * 0.55), style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [appState.accentColor.color, Color.black.opacity(0.85)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 76, height: 76)

                    Image(systemName: appState.artworkMotionStyle == .livingVinyl ? "opticaldisc.fill" : "waveform.circle.fill")
                        .font(.system(size: 32))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(appState.audioEngine.currentTrack?.title ?? "Nocturne in Obsidian")
                        .font(.headline)
                        .lineLimit(1)
                    Text(appState.audioEngine.currentTrack?.artist ?? "Nils Frahm · 24-Bit / 192 kHz")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)

                    HStack(spacing: 6) {
                        Text("FLAC 24/192")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(appState.accentColor.color.opacity(0.2)))
                            .foregroundStyle(appState.accentColor.color)

                        Text(appState.artworkMotionStyle.displayName)
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }

            // Simulated Scrubber Preview matching selected ScrubberStyle
            CustomInteractiveScrubber(
                currentTime: 84,
                duration: 214,
                accentColor: appState.accentColor.color,
                style: appState.scrubberStyle,
                trackSeed: 7,
                onSeek: { _ in }
            )
        }
        .padding(16)
        .auricGlassCard(cornerRadius: 20)
    }

    private func sectionHeader(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.headline)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - 2. Audio Engine & Playback Subpage

struct AudioEngineSettingsSubView: View {
    @Bindable var appState: AppState
    @Binding var showEqualizerSheet: Bool

    var body: some View {
        @Bindable var audioEngine = appState.audioEngine
        Form {
            Section {
                Toggle("Bit-Perfect Hardware Mode", isOn: $audioEngine.bitPerfectMode)
                Toggle("Gapless Playback", isOn: $audioEngine.gaplessEnabled)
            } header: {
                Text("Hardware Output")
            } footer: {
                Text("When Bit-Perfect Mode is ON, Auric locks hardware gain to 0 dBFS, bypasses software DSP, and matches AVAudioSession to the track's native sample rate.")
            }

            Section("DSP & Parametric Equalizer") {
                Button {
                    showEqualizerSheet = true
                } label: {
                    HStack {
                        Label("Open 6-Band Parametric EQ Studio", systemImage: "slider.vertical.3")
                        Spacer()
                        Text(audioEngine.eqEnabled ? audioEngine.eqPreset.rawValue : "Bypassed")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                }

                Toggle("Enable Equalizer DSP", isOn: $audioEngine.eqEnabled)
                    .disabled(audioEngine.bitPerfectMode)

                if !audioEngine.bitPerfectMode && audioEngine.eqEnabled {
                    Picker("EQ Preset", selection: $audioEngine.eqPreset) {
                        ForEach(EQPreset.allCases) { preset in
                            Text(preset.rawValue).tag(preset)
                        }
                    }
                }

                Toggle("ReplayGain Loudness Normalization", isOn: $audioEngine.replayGainEnabled)
                    .disabled(audioEngine.bitPerfectMode)
            }

            Section("Transitions & Buffer") {
                Toggle("AutoMix Crossfade", isOn: $audioEngine.crossfadeEnabled)
                    .disabled(audioEngine.bitPerfectMode)

                if !audioEngine.bitPerfectMode && audioEngine.crossfadeEnabled {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Crossfade Duration")
                            Spacer()
                            Text(String(format: "%.0f s", audioEngine.crossfadeSeconds))
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $audioEngine.crossfadeSeconds, in: 1 ... 12, step: 1)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Hardware IO Buffer")
                        Spacer()
                        Text(String(format: "%.0f ms", audioEngine.preferredBufferMilliseconds))
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $audioEngine.preferredBufferMilliseconds, in: 10 ... 100, step: 5)
                }

                Picker("Haptic Feedback", selection: $appState.hapticIntensity) {
                    ForEach(HapticIntensity.allCases) { intensity in
                        Text(intensity.displayName).tag(intensity)
                    }
                }
            }
        }
        .navigationTitle("Audio & Playback")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 3. Library & Folders Subpage

struct LibraryFoldersSettingsSubView: View {
    @Bindable var appState: AppState
    @Binding var showFolderPicker: Bool

    var body: some View {
        Form {
            Section {
                ForEach(appState.folders) { folder in
                    HStack {
                        Image(systemName: folder.isBuiltInDocuments ? "iphone" : (folder.isAvailable ? "folder.fill" : "externaldrive.badge.exclamationmark"))
                            .foregroundStyle(folder.isAvailable ? appState.accentColor.color : .orange)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(folder.displayName)
                                .font(.body.weight(.medium))
                            Text(folder.isBuiltInDocuments ? "Files app → On My iPhone → Auric" : (folder.isAvailable ? folder.relativePathHint : "External drive or folder disconnected"))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }

                        Spacer()

                        if !folder.isBuiltInDocuments, let fid = folder.id {
                            Button(role: .destructive) {
                                appState.removeFolder(id: fid)
                            } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(.red)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Button {
                    showFolderPicker = true
                } label: {
                    Label("Add Music Folder from Files...", systemImage: "folder.badge.plus")
                }

                Button {
                    appState.rescanAllFolders()
                } label: {
                    Label("Rescan All Folders Now", systemImage: "arrow.clockwise")
                }
                .disabled(appState.scanProgress.isScanning)
            } header: {
                Text("Monitored Music Folders")
            } footer: {
                Text("Security-scoped bookmarks persist across app launches so external USB-C drives and Files folders stay linked.")
            }

            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Label("On My iPhone / Auric Subfolders", systemImage: "folder.badge.gearshape")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(appState.accentColor.color)

                    VStack(alignment: .leading, spacing: 5) {
                        Label("Auric/Music (Primary drop folder)", systemImage: "music.note")
                        Label("Auric/Music/Hi-Res (24-bit 96/192kHz masters)", systemImage: "waveform")
                        Label("Auric/Music/Albums (Artist & Album folders)", systemImage: "square.stack")
                        Label("Auric/Playlists (.m3u & .m3u8 playlists)", systemImage: "music.note.list")
                        Label("Auric/Lyrics (.lrc & .ttml synced lyrics)", systemImage: "quote.bubble")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)

                    Button {
                        appState.recreateFilesAppHierarchy()
                    } label: {
                        Label("Re-verify / Repair Default Subfolders", systemImage: "wrench.and.screwdriver")
                    }
                    .font(.footnote)
                    .padding(.top, 4)
                }
                .padding(.vertical, 4)
            } header: {
                Text("Apple Files App Integration")
            }
        }
        .navigationTitle("Folders & Files")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 4. Lyrics & Online Metadata Subpage

struct LyricsMetadataSettingsSubView: View {
    @Bindable var appState: AppState

    var body: some View {
        Form {
            Section("Synced Lyrics Presentation") {
                Toggle("Word-by-Word Synced Fill", isOn: $appState.wordSyncedLyricsEnabled)
                Toggle("Depth-of-Field Blur on Inactive Lines", isOn: $appState.blurInactiveLyrics)

                Picker("Lyrics Text Size", selection: $appState.lyricsTextSize) {
                    ForEach(LyricsTextSize.allCases) { size in
                        Text(size.rawValue).tag(size)
                    }
                }

                Picker("Lyrics Alignment", selection: $appState.lyricsAlignment) {
                    ForEach(LyricsAlignment.allCases) { align in
                        Text(align.displayName).tag(align)
                    }
                }
            }

            Section {
                Toggle("Online Synced Lyrics Waterfall", isOn: $appState.onlineLookupsOptIn)
                Toggle("Online Artwork & Tag Waterfall", isOn: $appState.musicBrainzOptIn)
                Toggle("Prefer Local Sidecar (.ttml / .lrc) First", isOn: $appState.preferLocalSidecarLyrics)

                NavigationLink {
                    LyricsProviderPriorityView(appState: appState)
                } label: {
                    LabeledContent("Lyrics Provider Priority", value: "\(appState.lyricsProviders.filter { $0.isEnabled }.count) Enabled")
                }

                NavigationLink {
                    MetadataProviderPriorityView(appState: appState)
                } label: {
                    LabeledContent("Metadata Priority", value: appState.metadataProviders.first(where: { $0.isEnabled })?.name ?? "Deezer")
                }

                NavigationLink {
                    ExtensionRegistryBrowserView(appState: appState)
                } label: {
                    LabeledContent("Extension Registry", value: "\(appState.installedExtensions.count) Installed")
                }
            } header: {
                Text("Auric Provider Waterfall & Extensions")
            } footer: {
                Text("Providers are tried top-to-bottom until a verified recording match is found. Extension lyrics providers run before built-in providers.")
            }
        }
        .navigationTitle("Lyrics & Metadata")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 5. Storage, Cache & Backup Subpage

struct StorageBackupSettingsSubView: View {
    @Bindable var appState: AppState
    @Binding var showBackupImportPicker: Bool
    @Binding var cacheSizeBytes: Int64

    var body: some View {
        Form {
            Section("Library Index & Cache") {
                LabeledContent("Indexed Tracks", value: "\(appState.tracks.count)")
                LabeledContent("Albums", value: "\(appState.albums.count)")
                LabeledContent("Artists", value: "\(appState.artists.count)")
                LabeledContent("Duplicate Groups", value: "\(appState.duplicateTrackGroups.count)")
                LabeledContent("Artwork Thumbnail Cache", value: Formatters.formatFileSize(cacheSizeBytes))

                Button {
                    Task {
                        await ArtworkCache.shared.clearMemoryCache()
                        await DefaultLyricsManager.shared.clearCache()
                        cacheSizeBytes = await ArtworkCache.shared.cacheSizeBytes()
                    }
                } label: {
                    Label("Purge Artwork & Lyrics Cache", systemImage: "memorychip")
                }

                Button {
                    appState.rebuildAlbumArtistIndexes()
                } label: {
                    Label("Rebuild Album & Artist Index", systemImage: "hammer")
                }
            }

            Section("Portable Configuration Backup") {
                ShareLink(
                    item: appState.exportBackupJSON(),
                    preview: SharePreview("auric_settings_backup.json")
                ) {
                    Label("Export Settings & EQ Profile (.JSON)", systemImage: "square.and.arrow.up")
                }

                Button {
                    showBackupImportPicker = true
                } label: {
                    Label("Import Settings & EQ Profile (.JSON)...", systemImage: "square.and.arrow.down")
                }

                Button(role: .destructive) {
                    Haptics.lightImpact()
                    appState.resetAllCustomisationsToDefault()
                } label: {
                    Label("Reset All Customisations to Default", systemImage: "arrow.counterclockwise")
                }
            }
        }
        .navigationTitle("Storage & Backup")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - 6. About Auric, Identity & Non-Commercial Licensing Subpage

struct AboutAuricSubView: View {
    var body: some View {
        Form {
            Section("Application Identity") {
                LabeledContent("Application", value: "Auric")
                LabeledContent("Bundle Identifier", value: Bundle.main.bundleIdentifier ?? "com.paidguy.auric")
                LabeledContent("Version", value: "1.0.0 (Build 1)")
                LabeledContent("Author & Maintainer", value: "paidguy")
                LabeledContent("Audio Engine", value: "64-Bit CoreAudio & AVAudioEngine")
                LabeledContent("Database Engine", value: "GRDB.swift SQLite WAL + FTS5")
            }

            Section {
                LabeledContent("License", value: "PolyForm Noncommercial 1.0.0")
                LabeledContent("Commercial Usage", value: "Strictly Prohibited")
                Text("Auric is a source-available project distributed under the PolyForm Noncommercial License 1.0.0. You may use, study, modify, and redistribute Auric solely for non-commercial personal, educational, research, or charitable purposes. Any commercial use, redistribution for profit, or corporate deployment is strictly prohibited without separate written permission from paidguy.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("Licensing & Non-Commercial Restriction")
            }

            Section("Third-Party Open-Source Notices") {
                VStack(alignment: .leading, spacing: 4) {
                    Text("GRDB.swift (v6.29.3)")
                        .font(.subheadline.weight(.semibold))
                    Text("Copyright © 2015–2024 Gwendal Roué • MIT License")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Apple System Frameworks")
                        .font(.subheadline.weight(.semibold))
                    Text("AVFoundation, AudioToolbox, Accelerate, MediaPlayer, SwiftUI, UniformTypeIdentifiers")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Opt-In Public Metadata & Lyrics APIs")
                        .font(.subheadline.weight(.semibold))
                    Text("LRCLIB, MusicBrainz, Cover Art Archive & Apple iTunes Search API (Queried only when explicitly enabled)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
            }
        }
        .navigationTitle("About Auric")
        .navigationBarTitleDisplayMode(.inline)
    }
}

