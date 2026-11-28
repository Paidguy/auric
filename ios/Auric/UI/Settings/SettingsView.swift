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

struct SettingsView: View {
    @Bindable var appState: AppState
    @State private var showFolderPicker = false
    @State private var showResetConfirmation = false
    @State private var cacheSizeBytes: Int64 = 0

    var body: some View {
        @Bindable var audioEngine = appState.audioEngine

        NavigationStack {
            Form {
                // MARK: - Audio & Playback

                Section {
                    Toggle(isOn: $audioEngine.bitPerfectMode) {
                        Label {
                            Text("Lossless Bit-Perfect")
                        } icon: {
                            AuricSettingsIconBadge(systemName: "waveform", color: AuricTheme.appleMusicRed)
                        }
                    }

                    Toggle(isOn: $audioEngine.replayGainEnabled) {
                        Label {
                            Text("Sound Check")
                        } icon: {
                            AuricSettingsIconBadge(systemName: "speaker.wave.2.fill", color: .orange)
                        }
                    }
                    .disabled(audioEngine.bitPerfectMode)

                    NavigationLink {
                        EqualizerSettingsView(appState: appState)
                    } label: {
                        LabeledContent {
                            Text((!audioEngine.bitPerfectMode && audioEngine.eqEnabled) ? audioEngine.eqPreset.rawValue : "Off")
                                .foregroundStyle(.secondary)
                        } label: {
                            Label {
                                Text("Equalizer")
                            } icon: {
                                AuricSettingsIconBadge(systemName: "slider.vertical.3", color: .blue)
                            }
                        }
                    }

                    Toggle(isOn: $audioEngine.crossfadeEnabled) {
                        Label {
                            Text("Crossfade")
                        } icon: {
                            AuricSettingsIconBadge(systemName: "shuffle", color: .purple)
                        }
                    }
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

                    Toggle(isOn: $audioEngine.gaplessEnabled) {
                        Label {
                            Text("Gapless Playback")
                        } icon: {
                            AuricSettingsIconBadge(systemName: "infinity", color: .teal)
                        }
                    }
                } header: {
                    Text("Audio")
                } footer: {
                    Text("Bit-Perfect Output bypasses Equalizer, Sound Check, and Crossfade to preserve the original lossless signal.")
                }

                // MARK: - Library & Storage

                Section("Library") {
                    NavigationLink {
                        MusicFoldersSettingsView(appState: appState, showFolderPicker: $showFolderPicker)
                    } label: {
                        LabeledContent {
                            Text("\(appState.folders.count)")
                                .foregroundStyle(.secondary)
                        } label: {
                            Label {
                                Text("Music Folders")
                            } icon: {
                                AuricSettingsIconBadge(systemName: "folder.fill", color: .green)
                            }
                        }
                    }

                    Button {
                        Haptics.lightImpact()
                        appState.rescanAllFolders()
                    } label: {
                        HStack {
                            Label {
                                Text("Rescan Library")
                                    .foregroundStyle(.primary)
                            } icon: {
                                AuricSettingsIconBadge(systemName: "arrow.clockwise", color: .indigo)
                            }
                            Spacer()
                            if appState.scanProgress.isScanning {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(appState.scanProgress.isScanning)

                    Button {
                        Task {
                            await ArtworkCache.shared.clearMemoryCache()
                            await DefaultLyricsManager.shared.clearCache()
                            cacheSizeBytes = await ArtworkCache.shared.cacheSizeBytes()
                            Haptics.success()
                        }
                    } label: {
                        LabeledContent {
                            Text(Formatters.formatFileSize(cacheSizeBytes))
                                .foregroundStyle(.secondary)
                        } label: {
                            Label {
                                Text("Clear Cache")
                                    .foregroundStyle(.primary)
                            } icon: {
                                AuricSettingsIconBadge(systemName: "internaldrive.fill", color: .gray)
                            }
                        }
                    }
                }

                // MARK: - Appearance

                Section("Appearance") {
                    Picker(selection: $appState.appearanceMode) {
                        ForEach(AppAppearanceMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    } label: {
                        Label {
                            Text("Appearance")
                        } icon: {
                            AuricSettingsIconBadge(systemName: "circle.lefthalf.filled", color: .pink)
                        }
                    }
                }

                // MARK: - About

                Section("About") {
                    LabeledContent {
                        Text("1.0.0")
                            .foregroundStyle(.secondary)
                    } label: {
                        Label {
                            Text("Version")
                        } icon: {
                            AuricSettingsIconBadge(systemName: "music.note", color: AuricTheme.appleMusicRed)
                        }
                    }

                    Button("Reset Settings", role: .destructive) {
                        showResetConfirmation = true
                    }
                }
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $showFolderPicker) {
                FolderDocumentPicker { url in
                    appState.addExternalFolderAndScan(url: url)
                }
            }
            .alert("Reset Settings?", isPresented: $showResetConfirmation) {
                Button("Cancel", role: .cancel) {}
                Button("Reset", role: .destructive) {
                    appState.resetSettingsToDefault()
                }
            } message: {
                Text("This restores audio and appearance preferences to their default values.")
            }
            .task {
                cacheSizeBytes = await ArtworkCache.shared.cacheSizeBytes()
            }
        }
    }
}

// MARK: - Equalizer Settings Subview

struct EqualizerSettingsView: View {
    @Bindable var appState: AppState

    var body: some View {
        @Bindable var engine = appState.audioEngine

        Form {
            if engine.bitPerfectMode {
                Section {
                    Text("Turn off Lossless Bit-Perfect to enable the Equalizer.")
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
    }
}

struct VerticalBandSlider: View {
    @Binding var value: Float
    let accentColor: Color
    let isEnabled: Bool

    private let minDb: Float = -12.0
    private let maxDb: Float = 12.0

    var body: some View {
        GeometryReader { geo in
            let height = max(20, geo.size.height)
            let normalized = CGFloat((value - minDb) / (maxDb - minDb))
            let clamped = min(1.0, max(0.0, normalized))
            let yPos = height * (1.0 - clamped)
            let centerY = height * 0.5

            ZStack {
                Capsule()
                    .fill(Color.primary.opacity(0.12))
                    .frame(width: 6, height: height)

                Rectangle()
                    .fill(Color.primary.opacity(0.24))
                    .frame(width: 14, height: 1)
                    .position(x: geo.size.width / 2, y: centerY)

                let barHeight = abs(centerY - yPos)
                let barCenterY = (centerY + yPos) / 2
                Capsule()
                    .fill(isEnabled ? accentColor : Color.secondary.opacity(0.4))
                    .frame(width: 6, height: max(4, barHeight))
                    .position(x: geo.size.width / 2, y: barCenterY)

                Circle()
                    .fill(Color.white)
                    .frame(width: 18, height: 18)
                    .shadow(color: Color.black.opacity(0.20), radius: 3, x: 0, y: 1)
                    .overlay(
                        Circle()
                            .strokeBorder(isEnabled ? accentColor : Color.secondary.opacity(0.4), lineWidth: 2)
                    )
                    .position(x: geo.size.width / 2, y: yPos)
            }
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { gesture in
                        guard isEnabled else { return }
                        let ratio = Float(1.0 - min(1.0, max(0.0, gesture.location.y / height)))
                        let rawDb = minDb + ratio * (maxDb - minDb)
                        let stepped = (rawDb * 2).rounded() / 2
                        if abs(stepped - value) >= 0.5 {
                            value = stepped
                        }
                    }
            )
            .opacity(isEnabled ? 1.0 : 0.45)
        }
    }
}

// MARK: - Music Folders Subview

struct MusicFoldersSettingsView: View {
    @Bindable var appState: AppState
    @Binding var showFolderPicker: Bool

    var body: some View {
        Form {
            Section {
                ForEach(appState.folders) { folder in
                    HStack(spacing: 12) {
                        Image(systemName: folder.isBuiltInDocuments ? "iphone" : (folder.isAvailable ? "folder.fill" : "externaldrive.badge.exclamationmark"))
                            .foregroundStyle(folder.isAvailable ? AuricTheme.appleMusicRed : .orange)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(folder.displayName)
                                .font(.body)
                            Text(folder.isBuiltInDocuments ? "On My iPhone › Auric" : (folder.isAvailable ? folder.relativePathHint : "Disconnected"))
                                .font(.caption)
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
                    Label("Add Music Folder...", systemImage: "folder.badge.plus")
                }
            } footer: {
                Text("Add folders from the Files app or external drives, or copy songs directly into On My iPhone › Auric.")
            }
        }
        .navigationTitle("Music Folders")
        .navigationBarTitleDisplayMode(.inline)
    }
}
