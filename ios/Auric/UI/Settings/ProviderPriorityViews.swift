import SwiftUI

// MARK: - Apple iOS Capsule Toggle Switch

struct MornyeCheckmarkSwitch: View {
    var isOn: Bool
    var accentColor: Color
    var isDisabled: Bool = false
    var onToggle: () -> Void

    var body: some View {
        Button {
            guard !isDisabled else { return }
            Haptics.selection()
            onToggle()
        } label: {
            ZStack(alignment: isOn ? .trailing : .leading) {
                Capsule(style: .continuous)
                    .fill(isOn ? accentColor : Color(white: 0.24))
                    .frame(width: 51, height: 31)

                Circle()
                    .fill(Color.white)
                    .frame(width: 27, height: 27)
                    .shadow(color: .black.opacity(0.22), radius: 2, y: 1)
                    .padding(.horizontal, 2)
            }
            .animation(.spring(response: 0.24, dampingFraction: 0.78), value: isOn)
        }
        .buttonStyle(.plain)
        .opacity(isDisabled ? 0.5 : 1.0)
    }
}

// MARK: - 1. Lyrics Provider Priority View

struct LyricsProviderPriorityView: View {
    @Bindable var appState: AppState
    @State private var showWaterfallTester = false
    @State private var minOneAlertVisible = false

    private var enabledProviders: [LyricsProviderConfigItem] {
        appState.lyricsProviders.filter { $0.isEnabled }
    }

    private var disabledProviders: [LyricsProviderConfigItem] {
        appState.lyricsProviders.filter { !$0.isEnabled }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Text("Enable, disable and reorder lyrics sources. Providers are tried top-to-bottom until lyrics are found.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 16)
                    .padding(.top, 4)

                // Local File First Toggle Card
                HStack(spacing: 14) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(appState.accentColor.color)
                        .frame(width: 32)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("Check Local Sidecar (.ttml / .lrc) & Embedded Tags First")
                            .font(.subheadline.weight(.semibold))
                        Text("Instant offline resolution before querying online lyrics providers")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    MornyeCheckmarkSwitch(
                        isOn: appState.preferLocalSidecarLyrics,
                        accentColor: appState.accentColor.color
                    ) {
                        appState.preferLocalSidecarLyrics.toggle()
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                )
                .padding(.horizontal, 16)

                // Enabled Section Header
                HStack {
                    Text("Enabled (\(enabledProviders.count))")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(appState.accentColor.color)

                    Spacer()

                    Button {
                        Haptics.lightImpact()
                        appState.resetLyricsProvidersToDefault()
                    } label: {
                        Text("Reset Order")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)

                // Enabled Priority Cards
                VStack(spacing: 10) {
                    ForEach(Array(enabledProviders.enumerated()), id: \.element.id) { index, provider in
                        lyricsPriorityCard(provider: provider, rank: index + 1, isFirst: index == 0)
                    }
                }
                .padding(.horizontal, 16)

                // Disabled Providers Section (if any)
                if !disabledProviders.isEmpty {
                    Text("Disabled (\(disabledProviders.count))")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 20)
                        .padding(.top, 6)

                    VStack(spacing: 10) {
                        ForEach(disabledProviders) { provider in
                            disabledLyricsCard(provider: provider)
                        }
                    }
                    .padding(.horizontal, 16)
                }

                // Info Banner
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.top, 1)

                    Text("Extension lyrics providers run before built-in lyrics providers. At least one provider must remain enabled.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
        }
        .navigationTitle("Lyrics Provider Priority")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showWaterfallTester = true
                } label: {
                    Label("Test Waterfall", systemImage: "waveform.badge.magnifyingglass")
                }
            }
        }
        .alert("Minimum Provider Required", isPresented: $minOneAlertVisible) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("At least one lyrics provider must remain enabled.")
        }
        .sheet(isPresented: $showWaterfallTester) {
            LyricsWaterfallDiagnosticSheet(appState: appState)
        }
    }

    private func lyricsPriorityCard(
        provider: LyricsProviderConfigItem,
        rank: Int,
        isFirst: Bool
    ) -> some View {
        HStack(spacing: 14) {
            // Rank Circle Badge (#1 highlighted)
            ZStack {
                Circle()
                    .fill(isFirst ? appState.accentColor.color.opacity(0.28) : Color.primary.opacity(0.09))
                    .frame(width: 30, height: 30)
                Text("\(rank)")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(isFirst ? appState.accentColor.color : .secondary)
            }

            Image(systemName: provider.systemIcon)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(appState.accentColor.color)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 3) {
                Text(provider.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(provider.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }

            Spacer(minLength: 4)

            MornyeCheckmarkSwitch(
                isOn: true,
                accentColor: appState.accentColor.color
            ) {
                if enabledProviders.count <= 1 {
                    minOneAlertVisible = true
                } else {
                    appState.toggleLyricsProvider(id: provider.id)
                }
            }

            Menu {
                Button {
                    appState.moveLyricsProviderToTop(id: provider.id)
                } label: {
                    Label("Move to Top (#1)", systemImage: "arrow.up.to.line")
                }
                .disabled(rank == 1)

                Button {
                    appState.moveLyricsProvider(id: provider.id, direction: -1)
                } label: {
                    Label("Move Up", systemImage: "arrow.up")
                }
                .disabled(rank == 1)

                Button {
                    appState.moveLyricsProvider(id: provider.id, direction: 1)
                } label: {
                    Label("Move Down", systemImage: "arrow.down")
                }
                .disabled(rank == enabledProviders.count)
            } label: {
                Image(systemName: "equal")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 36)
                    .contentShape(Rectangle())
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.primary.opacity(0.06))
        )
    }

    private func disabledLyricsCard(provider: LyricsProviderConfigItem) -> some View {
        HStack(spacing: 14) {
            Color.clear
                .frame(width: 30, height: 30)

            Image(systemName: provider.systemIcon)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 3) {
                Text(provider.name)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.secondary)
                Text(provider.subtitle)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .lineLimit(2)
            }

            Spacer(minLength: 4)

            MornyeCheckmarkSwitch(
                isOn: false,
                accentColor: appState.accentColor.color
            ) {
                appState.toggleLyricsProvider(id: provider.id)
            }

            Color.clear
                .frame(width: 28, height: 36)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.primary.opacity(0.03))
        )
        .opacity(0.68)
    }
}

// MARK: - 2. Metadata Provider Priority View

struct MetadataProviderPriorityView: View {
    @Bindable var appState: AppState
    @State private var showMetadataTester = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("Drag or tap handle to reorder metadata providers. The app will try providers from top to bottom when searching for tracks and fetching metadata.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    Spacer()
                }
                .padding(.horizontal, 16)
                .padding(.top, 4)

                HStack {
                    Text("Priority Order (\(appState.metadataProviders.filter { $0.isEnabled }.count) Active)")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(appState.accentColor.color)

                    Spacer()

                    Button {
                        Haptics.lightImpact()
                        appState.resetMetadataProvidersToDefault()
                    } label: {
                        Text("Reset Order")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 20)

                VStack(spacing: 10) {
                    ForEach(Array(appState.metadataProviders.enumerated()), id: \.element.id) { index, provider in
                        metadataPriorityCard(
                            provider: provider,
                            rank: index + 1,
                            isFirst: index == 0,
                            totalCount: appState.metadataProviders.count
                        )
                    }
                }
                .padding(.horizontal, 16)

                // Rate-Limit Info Banner
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "info.circle")
                        .font(.system(size: 18, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.top, 1)

                    Text("Deezer has no rate limits and is recommended as primary. Spotify may rate limit after many requests.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.primary.opacity(0.05))
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 28)
            }
        }
        .navigationTitle("Metadata Priority")
        .navigationBarTitleDisplayMode(.large)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showMetadataTester = true
                } label: {
                    Label("Test Waterfall", systemImage: "sparkle.magnifyingglass")
                }
            }
        }
        .sheet(isPresented: $showMetadataTester) {
            MetadataWaterfallDiagnosticSheet(appState: appState)
        }
    }

    private func metadataPriorityCard(
        provider: MetadataProviderConfigItem,
        rank: Int,
        isFirst: Bool,
        totalCount: Int
    ) -> some View {
        HStack(spacing: 14) {
            // Rank Circle Badge (#1 highlighted)
            ZStack {
                Circle()
                    .fill(isFirst ? appState.accentColor.color.opacity(0.28) : Color.primary.opacity(0.09))
                    .frame(width: 30, height: 30)
                Text("\(rank)")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(isFirst ? appState.accentColor.color : .secondary)
            }

            Image(systemName: provider.systemIcon)
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(provider.isEnabled ? appState.accentColor.color.opacity(0.88) : .secondary)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(provider.name)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(provider.isEnabled ? .primary : .secondary)

                    if provider.id == "deezer" && isFirst {
                        Text("PRIMARY")
                            .font(.system(size: 9, weight: .bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(appState.accentColor.color.opacity(0.2)))
                            .foregroundStyle(appState.accentColor.color)
                    }
                }

                Text(provider.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 4)

            Menu {
                Button {
                    appState.moveMetadataProviderToTop(id: provider.id)
                } label: {
                    Label("Move to Primary (#1)", systemImage: "arrow.up.to.line")
                }
                .disabled(rank == 1)

                Button {
                    appState.moveMetadataProvider(id: provider.id, direction: -1)
                } label: {
                    Label("Move Up", systemImage: "arrow.up")
                }
                .disabled(rank == 1)

                Button {
                    appState.moveMetadataProvider(id: provider.id, direction: 1)
                } label: {
                    Label("Move Down", systemImage: "arrow.down")
                }
                .disabled(rank == totalCount)

                Divider()

                Button {
                    appState.toggleMetadataProvider(id: provider.id)
                } label: {
                    Label(provider.isEnabled ? "Disable Provider" : "Enable Provider", systemImage: provider.isEnabled ? "pause.circle" : "checkmark.circle")
                }
            } label: {
                Image(systemName: "equal")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: 28, height: 36)
                    .contentShape(Rectangle())
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.primary.opacity(provider.isEnabled ? 0.06 : 0.03))
        )
        .opacity(provider.isEnabled ? 1.0 : 0.6)
    }
}

// MARK: - 3. Auric Extension Registry & Health Browser View

struct ExtensionRegistryBrowserView: View {
    @Bindable var appState: AppState

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(appState.accentColor.color.opacity(0.18))
                            .frame(width: 44, height: 44)
                        Image(systemName: "puzzlepiece.extension.fill")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(appState.accentColor.color)
                    }

                    VStack(alignment: .leading, spacing: 3) {
                        Text("Auric Extension Registry v1")
                            .font(.headline)
                        Text("\(appState.installedExtensions.filter { $0.isInstalled }.count) of \(appState.installedExtensions.count) packages active · Guarded track matching")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            } footer: {
                Text("Extensions provide modular catalog search, high-resolution cover art, release metadata, ISRC/barcode matching, and synced lyrics resolution.")
            }

            Section("Installed & Available Extensions") {
                ForEach(appState.installedExtensions) { ext in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Image(systemName: "puzzlepiece.extension.fill")
                                .foregroundStyle(ext.isInstalled ? appState.accentColor.color : .secondary)

                            Text(ext.displayName)
                                .font(.body.weight(.semibold))

                            Text("v\(ext.version)")
                                .font(.caption2.monospaced())
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Capsule().fill(Color.primary.opacity(0.08)))
                                .foregroundStyle(.secondary)

                            Spacer()

                            Text(ext.healthStatus)
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(AuricTheme.bitPerfectGreen)
                        }

                        Text(ext.description)
                            .font(.caption)
                            .foregroundStyle(.secondary)

                        HStack(spacing: 6) {
                            ForEach(ext.tags, id: \.self) { tag in
                                Text(tag)
                                    .font(.system(size: 10, weight: .medium, design: .monospaced))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(
                                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                                            .fill(Color.primary.opacity(0.06))
                                    )
                                    .foregroundStyle(.secondary)
                            }

                            Spacer()

                            Text("SHA \(ext.sha256Prefix.prefix(8))")
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
        }
        .navigationTitle("Extension Registry")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Live Waterfall Diagnostic Sheets

struct LyricsWaterfallDiagnosticSheet: View {
    @Bindable var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var isRunning = false
    @State private var steps: [ProviderWaterfallStep] = []
    @State private var resolvedLineCount: Int = 0
    @State private var winningSource: String?

    var body: some View {
        NavigationStack {
            List {
                Section("Target Track") {
                    if let current = appState.audioEngine.currentTrack ?? appState.tracks.first {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(current.title)
                                .font(.headline)
                            Text("\(current.artist) · \(current.album)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Button {
                            runWaterfallTest(for: current)
                        } label: {
                            Label(isRunning ? "Running Top-to-Bottom Waterfall..." : "Run Lyrics Priority Waterfall Now", systemImage: "play.fill")
                        }
                        .disabled(isRunning)
                    } else {
                        Text("Import or select a track in your library to test live waterfall execution.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if let winningSource {
                    Section("Resolution Summary") {
                        LabeledContent("Winning Provider", value: winningSource)
                        LabeledContent("Parsed Lines", value: "\(resolvedLineCount)")
                    }
                }

                if !steps.isEmpty {
                    Section("Waterfall Execution Trace") {
                        ForEach(steps) { step in
                            HStack(spacing: 12) {
                                Text("#\(step.rank)")
                                    .font(.caption.monospaced().bold())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 24)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(step.providerName)
                                        .font(.subheadline.weight(.semibold))
                                    Text(step.detailNote)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(step.status.rawValue)
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(step.status == .matched ? AuricTheme.bitPerfectGreen : .secondary)
                                    Text("\(step.latencyMs) ms")
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("Lyrics Waterfall Test")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func runWaterfallTest(for track: EffectiveTrack) {
        isRunning = true
        Task {
            await DefaultLyricsManager.shared.clearCache()
            let url = appState.bookmarkManager.resolveTrackURL(for: track.raw)
            let result = await DefaultLyricsManager.shared.resolveLyricsWithWaterfall(
                for: track,
                fileURL: url,
                allowOnline: true,
                orderedProviders: appState.lyricsProviders,
                preferLocalSidecarFirst: appState.preferLocalSidecarLyrics
            )
            await MainActor.run {
                self.steps = result.trace
                self.resolvedLineCount = result.document?.lines.count ?? 0
                self.winningSource = result.document?.source.rawValue
                self.appState.lastLyricsWaterfallTrace = result.trace
                self.isRunning = false
            }
        }
    }
}

struct MetadataWaterfallDiagnosticSheet: View {
    @Bindable var appState: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var isRunning = false
    @State private var steps: [ProviderWaterfallStep] = []
    @State private var candidates: [MusicBrainzLookupCandidate] = []

    var body: some View {
        NavigationStack {
            List {
                Section("Target Track") {
                    if let current = appState.audioEngine.currentTrack ?? appState.tracks.first {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(current.title)
                                .font(.headline)
                            Text("\(current.artist) · \(current.album)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Button {
                            runMetadataTest(for: current)
                        } label: {
                            Label(isRunning ? "Querying Providers..." : "Run Metadata Priority Waterfall Now", systemImage: "sparkle.magnifyingglass")
                        }
                        .disabled(isRunning)
                    } else {
                        Text("Import or select a track in your library to test metadata waterfall lookup.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if !steps.isEmpty {
                    Section("Provider Waterfall Trace") {
                        ForEach(steps) { step in
                            HStack(spacing: 12) {
                                Text("#\(step.rank)")
                                    .font(.caption.monospaced().bold())
                                    .foregroundStyle(.secondary)
                                    .frame(width: 24)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(step.providerName)
                                        .font(.subheadline.weight(.semibold))
                                    Text(step.detailNote)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }

                                Spacer()

                                VStack(alignment: .trailing, spacing: 2) {
                                    Text(step.status.rawValue)
                                        .font(.caption.weight(.bold))
                                        .foregroundStyle(step.status == .matched ? AuricTheme.bitPerfectGreen : .secondary)
                                    Text("\(step.latencyMs) ms")
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }

                if !candidates.isEmpty {
                    Section("Top Guarded Matches (\(candidates.count))") {
                        ForEach(candidates.prefix(5)) { cand in
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(cand.title)
                                        .font(.subheadline.weight(.semibold))
                                    Text("\(cand.artist) · \(cand.album)")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text("\(cand.source) · \(cand.confidenceScore)%")
                                    .font(.caption2.monospaced().bold())
                                    .foregroundStyle(appState.accentColor.color)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Metadata Waterfall Test")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func runMetadataTest(for track: EffectiveTrack) {
        isRunning = true
        Task {
            let result = await MusicBrainzService.shared.searchWithProviderWaterfall(
                title: track.title,
                artist: track.artist,
                album: track.album,
                expectedDuration: track.duration,
                orderedProviders: appState.metadataProviders
            )
            await MainActor.run {
                self.candidates = result.candidates
                self.steps = result.trace
                self.appState.lastMetadataWaterfallTrace = result.trace
                self.isRunning = false
            }
        }
    }
}
