import SwiftUI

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
                    Toggle("Lossless Bit-Perfect Output", isOn: $audioEngine.bitPerfectMode)

                    Toggle("Sound Check", isOn: $audioEngine.replayGainEnabled)
                        .disabled(audioEngine.bitPerfectMode)

                    NavigationLink {
                        EqualizerSettingsView(appState: appState)
                    } label: {
                        LabeledContent("Equalizer", value: (!audioEngine.bitPerfectMode && audioEngine.eqEnabled) ? audioEngine.eqPreset.rawValue : "Off")
                    }

                    Toggle("Crossfade", isOn: $audioEngine.crossfadeEnabled)
                        .disabled(audioEngine.bitPerfectMode)

                    if !audioEngine.bitPerfectMode && audioEngine.crossfadeEnabled {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("Crossfade Duration")
                                Spacer()
                                Text("\(Int(audioEngine.crossfadeSeconds)) s")
                                    .foregroundStyle(.secondary)
                            }
                            Slider(value: $audioEngine.crossfadeSeconds, in: 1 ... 12, step: 1)
                        }
                    }

                    Toggle("Gapless Playback", isOn: $audioEngine.gaplessEnabled)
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
                        LabeledContent("Music Folders", value: "\(appState.folders.count)")
                    }

                    Button {
                        Haptics.lightImpact()
                        appState.rescanAllFolders()
                    } label: {
                        HStack {
                            Text("Rescan Library")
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
                        LabeledContent("Clear Cache", value: Formatters.formatFileSize(cacheSizeBytes))
                    }
                }

                // MARK: - Appearance

                Section("Appearance") {
                    Picker("Appearance", selection: $appState.appearanceMode) {
                        ForEach(AppAppearanceMode.allCases) { mode in
                            Text(mode.displayName).tag(mode)
                        }
                    }
                }

                // MARK: - About

                Section("About") {
                    LabeledContent("Version", value: "1.0.0")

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
                    Text("Turn off Lossless Bit-Perfect Output to enable the Equalizer.")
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
