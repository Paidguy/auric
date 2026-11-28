import SwiftUI
import UIKit

// MARK: - Full-Screen Apple Music & Mornye Style Lyrics View

struct AppleStyleLyricsView: View {
    let document: LyricsDocument
    @Bindable var appState: AppState
    let palette: ArtworkPalette

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isManualScrolling = false
    @State private var manualScrollResetTask: Task<Void, Never>?
    @State private var showShareLyricsSheet = false
    @State private var showOnlineSearchSheet = false

    private var engine: AudioPlayerEngine { appState.audioEngine }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !engine.isPlaying || reduceMotion)) { _ in
            let compensatedTime = max(0, engine.currentTime - engine.outputLatency)
            let activeIdx = document.activeLineIndex(at: compensatedTime)
            let isCentered = (appState.lyricsAlignment == .center)

            VStack(spacing: 0) {
                lyricsHeaderBar
                    .padding(.horizontal, 24)
                    .padding(.bottom, 8)

                ScrollViewReader { proxy in
                    ZStack(alignment: .bottom) {
                        ScrollView(showsIndicators: false) {
                            LazyVStack(alignment: isCentered ? .center : .leading, spacing: 24) {
                                ForEach(document.lines) { line in
                                    let isActive = (activeIdx == line.index)
                                    let distance = abs(line.index - (activeIdx ?? 0))
                                    let cellAlign: HorizontalAlignment = isCentered
                                        ? .center
                                        : (line.isRightAlignedDuet ? .trailing : .leading)

                                    VStack(
                                        alignment: cellAlign,
                                        spacing: 8
                                    ) {
                                        if line.hasPrecedingInstrumentalGap &&
                                            compensatedTime >= line.precedingGapStart &&
                                            compensatedTime < line.startTime {
                                            InstrumentalDotsView(
                                                progress: min(
                                                    1.0,
                                                    max(0.0, (compensatedTime - line.precedingGapStart) / max(0.5, line.startTime - line.precedingGapStart))
                                                ),
                                                reduceMotion: reduceMotion
                                            )
                                            .padding(.vertical, 6)
                                        }

                                        LyricsLineCellView(
                                            line: line,
                                            isActive: isActive,
                                            distanceFromActive: distance,
                                            playbackTime: compensatedTime,
                                            textSize: appState.lyricsTextSize,
                                            wordSyncEnabled: appState.wordSyncedLyricsEnabled && document.isWordSynced && !reduceMotion,
                                            blurInactive: appState.blurInactiveLyrics,
                                            isCentered: isCentered,
                                            reduceMotion: reduceMotion
                                        ) {
                                            isManualScrolling = false
                                            engine.seek(to: line.startTime)
                                            if !engine.isPlaying {
                                                engine.resume()
                                            }
                                        }
                                    }
                                    .frame(
                                        maxWidth: .infinity,
                                        alignment: isCentered ? .center : (line.isRightAlignedDuet ? .trailing : .leading)
                                    )
                                    .id(line.index)
                                }

                                lyricsFooterAttribution
                                    .padding(.top, 24)
                                    .padding(.bottom, 120)
                            }
                            .padding(.horizontal, 28)
                            .padding(.top, 24)
                        }
                        .simultaneousGesture(
                            DragGesture(minimumDistance: 28)
                                .onChanged { _ in
                                    pauseAutoScrollTemporarily()
                                }
                        )
                        .onChange(of: activeIdx) { _, newIdx in
                            guard let newIdx, !isManualScrolling else { return }
                            if reduceMotion {
                                proxy.scrollTo(newIdx, anchor: UnitPoint(x: 0.5, y: 0.28))
                            } else {
                                withAnimation(.spring(response: 0.48, dampingFraction: 0.84)) {
                                    proxy.scrollTo(newIdx, anchor: UnitPoint(x: 0.5, y: 0.28))
                                }
                            }
                        }

                        if isManualScrolling && document.isTimeSynced {
                            Button {
                                isManualScrolling = false
                                if let activeIdx {
                                    withAnimation(.spring(response: 0.42, dampingFraction: 0.82)) {
                                        proxy.scrollTo(activeIdx, anchor: UnitPoint(x: 0.5, y: 0.28))
                                    }
                                }
                            } label: {
                                Label("Resume Sync", systemImage: "arrow.up.and.down.text.horizontal")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(Capsule().fill(appState.accentColor.color))
                                    .shadow(color: .black.opacity(0.35), radius: 10, x: 0, y: 4)
                            }
                            .buttonStyle(.plain)
                            .padding(.bottom, 12)
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showShareLyricsSheet) {
            if let track = engine.currentTrack {
                ShareLyricsCardSheet(
                    track: track,
                    lines: document.lines,
                    palette: palette
                )
            }
        }
        .sheet(isPresented: $showOnlineSearchSheet) {
            if let track = engine.currentTrack {
                OnlineLyricsSearchSheet(track: track, appState: appState)
            }
        }
    }

    private var lyricsHeaderBar: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Text(document.source.rawValue)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))

                if document.isEstimatedTiming {
                    Text("· Estimated Sync")
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.55))
                } else if document.isWordSynced {
                    Text("· Word Sync")
                        .font(.caption2)
                        .foregroundStyle(AuricTheme.hiResGold)
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(.white.opacity(0.12)))

            Spacer()

            Button {
                showOnlineSearchSheet = true
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(.white.opacity(0.12)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Search Online Lyrics")

            Menu {
                Picker("Text Size", selection: $appState.lyricsTextSize) {
                    ForEach(LyricsTextSize.allCases) { size in
                        Text(size.rawValue).tag(size)
                    }
                }
                Picker("Alignment", selection: $appState.lyricsAlignment) {
                    ForEach(LyricsAlignment.allCases) { align in
                        Text(align.displayName).tag(align)
                    }
                }
                Toggle("Blur Inactive Lines", isOn: $appState.blurInactiveLyrics)
                Toggle("Word-by-Word Fill", isOn: $appState.wordSyncedLyricsEnabled)
            } label: {
                Image(systemName: "textformat.size")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(.white.opacity(0.12)))
            }

            Button {
                showShareLyricsSheet = true
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(.white.opacity(0.12)))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Share Lyrics Card")
        }
    }

    private var lyricsFooterAttribution: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Lyrics Source: \(document.source.rawValue)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.5))
            if document.isEstimatedTiming {
                Text("Word timing interpolated proportionally by character count.")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.38))
            }
        }
    }

    private func pauseAutoScrollTemporarily() {
        isManualScrolling = true
        manualScrollResetTask?.cancel()
        manualScrollResetTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 4_500_000_000)
            if !Task.isCancelled {
                isManualScrolling = false
            }
        }
    }
}

// MARK: - Single Lyric Line Cell with Word-by-Word Fill, Blur & Scale

struct LyricsLineCellView: View {
    let line: LyricsLine
    let isActive: Bool
    let distanceFromActive: Int
    let playbackTime: TimeInterval
    let textSize: LyricsTextSize
    let wordSyncEnabled: Bool
    var blurInactive: Bool = true
    var isCentered: Bool = false
    let reduceMotion: Bool
    let onTapSeek: () -> Void

    private var lineOpacity: Double {
        if isActive { return 1.0 }
        switch distanceFromActive {
        case 1: return 0.52
        case 2: return 0.36
        default: return 0.24
        }
    }

    private var blurRadius: CGFloat {
        guard blurInactive && !reduceMotion && !isActive else { return 0 }
        return min(3.8, CGFloat(distanceFromActive) * 0.85)
    }

    private var textAlign: TextAlignment {
        if isCentered { return .center }
        return line.isRightAlignedDuet ? .trailing : .leading
    }

    var body: some View {
        Button(action: onTapSeek) {
            VStack(
                alignment: isCentered ? .center : (line.isRightAlignedDuet ? .trailing : .leading),
                spacing: 6
            ) {
                if isActive && wordSyncEnabled && !line.words.isEmpty {
                    WordSyncedLineFlowView(
                        words: line.words,
                        playbackTime: playbackTime,
                        fontSize: line.isBackgroundVocal ? textSize.bgVocalFontSize : textSize.lineFontSize,
                        isRightAligned: line.isRightAlignedDuet && !isCentered
                    )
                } else {
                    Text(line.text)
                        .font(.system(
                            size: line.isBackgroundVocal ? textSize.bgVocalFontSize : textSize.lineFontSize,
                            weight: .bold,
                            design: .default
                        ))
                        .foregroundStyle(.white.opacity(lineOpacity))
                        .multilineTextAlignment(textAlign)
                }

                if let bg = line.backgroundVocalText, !bg.isEmpty {
                    Text(bg)
                        .font(.system(size: textSize.bgVocalFontSize, weight: .semibold))
                        .foregroundStyle(.white.opacity(isActive ? 0.72 : 0.32))
                        .multilineTextAlignment(textAlign)
                }

                if let translation = line.translationText, !translation.isEmpty {
                    Text(translation)
                        .font(.system(size: max(14, textSize.bgVocalFontSize - 2), weight: .medium))
                        .foregroundStyle(.white.opacity(isActive ? 0.68 : 0.28))
                        .multilineTextAlignment(textAlign)
                }
            }
            .scaleEffect(isActive && !reduceMotion ? 1.02 : 1.0, anchor: isCentered ? .center : (line.isRightAlignedDuet ? .trailing : .leading))
            .blur(radius: blurRadius)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.28), value: isActive)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Word-by-Word Gradient Sweep Flow View

struct WordSyncedLineFlowView: View {
    let words: [LyricsWordSpan]
    let playbackTime: TimeInterval
    let fontSize: CGFloat
    let isRightAligned: Bool

    var body: some View {
        WrappingWordLayout(alignment: isRightAligned ? .trailing : .leading, horizontalSpacing: fontSize * 0.26, verticalSpacing: 4) {
            ForEach(words) { word in
                let progress = wordProgress(for: word)
                ZStack(alignment: .leading) {
                    Text(word.text)
                        .font(.system(size: fontSize, weight: .bold))
                        .foregroundStyle(.white.opacity(0.36))

                    Text(word.text)
                        .font(.system(size: fontSize, weight: .bold))
                        .foregroundStyle(.white)
                        .mask(
                            GeometryReader { geo in
                                Rectangle()
                                    .frame(width: geo.size.width * progress)
                            }
                        )
                }
                .offset(y: (progress > 0.01 && progress < 0.99) ? -1.5 : 0)
            }
        }
    }

    private func wordProgress(for word: LyricsWordSpan) -> CGFloat {
        if playbackTime <= word.startTime { return 0.0 }
        if playbackTime >= word.endTime { return 1.0 }
        let dur = max(0.05, word.endTime - word.startTime)
        return CGFloat(min(1.0, max(0.0, (playbackTime - word.startTime) / dur)))
    }
}

struct WrappingWordLayout: Layout {
    var alignment: HorizontalAlignment = .leading
    var horizontalSpacing: CGFloat = 7
    var verticalSpacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? 320
        let rows = computeRows(maxWidth: maxWidth, subviews: subviews)
        let totalHeight = rows.reduce(CGFloat(0)) { acc, row in
            acc + row.height
        } + CGFloat(max(0, rows.count - 1)) * verticalSpacing
        return CGSize(width: maxWidth, height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = computeRows(maxWidth: bounds.width, subviews: subviews)
        var y = bounds.minY

        for row in rows {
            var x: CGFloat
            if alignment == .trailing {
                x = bounds.maxX - row.width
            } else {
                x = bounds.minX
            }

            for item in row.items {
                item.subview.place(
                    at: CGPoint(x: x, y: y),
                    proposal: ProposedViewSize(item.size)
                )
                x += item.size.width + horizontalSpacing
            }
            y += row.height + verticalSpacing
        }
    }

    private struct RowItem {
        let subview: LayoutSubview
        let size: CGSize
    }

    private struct RowData {
        var items: [RowItem] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func computeRows(maxWidth: CGFloat, subviews: Subviews) -> [RowData] {
        var rows: [RowData] = []
        var currentRow = RowData()

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            let nextWidth = currentRow.items.isEmpty ? size.width : (currentRow.width + horizontalSpacing + size.width)
            if nextWidth > maxWidth && !currentRow.items.isEmpty {
                rows.append(currentRow)
                currentRow = RowData(items: [RowItem(subview: subview, size: size)], width: size.width, height: size.height)
            } else {
                currentRow.items.append(RowItem(subview: subview, size: size))
                currentRow.width = nextWidth
                currentRow.height = max(currentRow.height, size.height)
            }
        }

        if !currentRow.items.isEmpty {
            rows.append(currentRow)
        }
        return rows
    }
}

// MARK: - Three-Dot Instrumental Gap Indicator

struct InstrumentalDotsView: View {
    let progress: Double
    let reduceMotion: Bool

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0 ..< 3, id: \.self) { index in
                let threshold = Double(index) / 3.0
                let isLit = progress >= threshold
                Circle()
                    .fill(Color.white.opacity(isLit ? 0.95 : 0.30))
                    .frame(width: 10, height: 10)
                    .scaleEffect(isLit && !reduceMotion ? 1.18 : 0.92)
                    .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: isLit)
            }
        }
        .padding(.vertical, 4)
        .accessibilityLabel("Instrumental break")
    }
}

// MARK: - Compact Lyrics Preview Card on Now Playing

struct CompactLyricsPreviewCard: View {
    let document: LyricsDocument
    let playbackTime: TimeInterval
    let onExpandLyrics: () -> Void

    var body: some View {
        let activeIdx = document.activeLineIndex(at: playbackTime) ?? 0
        let currentLine = document.lines.indices.contains(activeIdx) ? document.lines[activeIdx] : nil
        let nextLine = document.lines.indices.contains(activeIdx + 1) ? document.lines[activeIdx + 1] : nil

        Button(action: onExpandLyrics) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Image(systemName: "quote.bubble.fill")
                            .font(.caption2)
                            .foregroundStyle(AuricTheme.defaultPinkRed)
                        Text("LYRICS")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(.white.opacity(0.6))
                    }

                    if let currentLine {
                        Text(currentLine.text)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }

                    if let nextLine {
                        Text(nextLine.text)
                            .font(.caption.weight(.medium))
                            .foregroundStyle(.white.opacity(0.55))
                            .lineLimit(1)
                    }
                }

                Spacer()

                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.5))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(.white.opacity(0.11))
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Mornye-Style Interactive Online Lyrics Search Sheet (LRCLIB)

struct OnlineLyricsSearchSheet: View {
    let track: EffectiveTrack
    @Bindable var appState: AppState
    @Environment(\.dismiss) private var dismiss

    @State private var queryTitle: String
    @State private var queryArtist: String
    @State private var isSearching = false
    @State private var candidates: [OnlineLyricsCandidate] = []
    @State private var statusMessage: String?

    init(track: EffectiveTrack, appState: AppState) {
        self.track = track
        self.appState = appState
        _queryTitle = State(initialValue: track.title)
        _queryArtist = State(initialValue: track.artist == "Unknown Artist" ? "" : track.artist)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Search Parameters (LRCLIB)") {
                    LabeledContent("Title") {
                        TextField("Song Title", text: $queryTitle)
                            .multilineTextAlignment(.trailing)
                    }
                    LabeledContent("Artist") {
                        TextField("Artist", text: $queryArtist)
                            .multilineTextAlignment(.trailing)
                    }
                    Button {
                        performSearch()
                    } label: {
                        HStack {
                            Label("Search Online Lyrics", systemImage: "magnifyingglass")
                            Spacer()
                            if isSearching {
                                ProgressView()
                            }
                        }
                    }
                    .disabled(isSearching || queryTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }

                if let msg = statusMessage {
                    Section {
                        Text(msg)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if !candidates.isEmpty {
                    Section("Matching Lyrics (\(candidates.count))") {
                        ForEach(candidates) { item in
                            Button {
                                applyCandidate(item)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(item.trackName)
                                            .font(.subheadline.weight(.semibold))
                                            .foregroundStyle(.primary)
                                            .lineLimit(1)
                                        Spacer()
                                        Text(item.isSynced ? "SYNCED LRC" : "PLAIN")
                                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                                            .foregroundStyle(item.isSynced ? AuricTheme.bitPerfectGreen : .secondary)
                                    }

                                    Text("\(item.artistName) · \(item.albumName.isEmpty ? "Single" : item.albumName) · \(Formatters.formatDuration(item.duration))")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)

                                    Text(item.rawLyrics.components(separatedBy: .newlines).prefix(2).joined(separator: " / "))
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.secondary.opacity(0.8))
                                        .lineLimit(2)
                                }
                                .padding(.vertical, 4)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Online Lyrics Search")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
            }
            .task {
                performSearch()
            }
        }
    }

    private func performSearch() {
        isSearching = true
        statusMessage = nil
        let t = queryTitle
        let a = queryArtist
        let alb = track.album

        Task {
            let results = await DefaultLyricsManager.shared.searchOnlineCandidates(
                title: t,
                artist: a,
                album: alb
            )
            await MainActor.run {
                self.candidates = results
                self.isSearching = false
                if results.isEmpty {
                    self.statusMessage = "No matching lyrics found on LRCLIB. Try simplifying the song title."
                }
            }
        }
    }

    private func applyCandidate(_ candidate: OnlineLyricsCandidate) {
        Task {
            if let doc = await DefaultLyricsManager.shared.applyOnlineLyricsCandidate(candidate, for: track) {
                await MainActor.run {
                    appState.currentLyrics = doc
                    Haptics.success()
                    dismiss()
                }
            }
        }
    }
}

// MARK: - Mornye-Style Share Lyrics Card Studio Sheet

enum LyricCardTheme: String, CaseIterable, Identifiable {
    case albumPalette = "Album Palette"
    case darkObsidian = "Obsidian Studio"
    case crimsonRose = "Crimson Velvet"
    case referenceGold = "Reference Gold"

    var id: String { rawValue }
}

struct ShareLyricsCardSheet: View {
    let track: EffectiveTrack
    let lines: [LyricsLine]
    let palette: ArtworkPalette
    @Environment(\.dismiss) private var dismiss

    @State private var selectedIndices: Set<Int> = []
    @State private var cardTheme: LyricCardTheme = .albumPalette
    @State private var artworkImage: UIImage?
    @State private var renderedShareImage: Image?

    private var selectedLines: [LyricsLine] {
        lines.filter { selectedIndices.contains($0.index) }
            .sorted { $0.index < $1.index }
    }

    private var cardGradientColors: [Color] {
        switch cardTheme {
        case .albumPalette:
            return [palette.primary, palette.backgroundTop, palette.backgroundBottom]
        case .darkObsidian:
            return [Color(red: 0.12, green: 0.12, blue: 0.16), Color(red: 0.05, green: 0.05, blue: 0.08), .black]
        case .crimsonRose:
            return [Color(red: 0.85, green: 0.14, blue: 0.30), Color(red: 0.35, green: 0.06, blue: 0.16), Color(red: 0.08, green: 0.03, blue: 0.06)]
        case .referenceGold:
            return [Color(red: 0.68, green: 0.48, blue: 0.12), Color(red: 0.26, green: 0.18, blue: 0.06), Color(red: 0.07, green: 0.05, blue: 0.03)]
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                lyricCardPreview
                    .padding(.horizontal, 24)
                    .padding(.top, 10)

                Picker("Card Style", selection: $cardTheme) {
                    ForEach(LyricCardTheme.allCases) { theme in
                        Text(theme.rawValue).tag(theme)
                    }
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 24)
                .onChange(of: cardTheme) { _, _ in
                    renderCardSnapshot()
                }

                Text("Select up to 5 lyric lines to include on the card")
                    .font(.caption)
                    .foregroundStyle(.secondary)

                List(lines) { line in
                    let isSelected = selectedIndices.contains(line.index)
                    Button {
                        if isSelected {
                            selectedIndices.remove(line.index)
                        } else if selectedIndices.count < 5 {
                            selectedIndices.insert(line.index)
                        }
                        renderCardSnapshot()
                    } label: {
                        HStack {
                            Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(isSelected ? AuricTheme.defaultPinkRed : .secondary)
                            Text(line.text)
                                .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                .foregroundStyle(.primary)
                        }
                    }
                    .buttonStyle(.plain)
                }
                .listStyle(.plain)
            }
            .navigationTitle("Lyric Card Studio")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if let renderedShareImage {
                        ShareLink(
                            item: renderedShareImage,
                            preview: SharePreview("\(track.title) — \(track.artist)", image: renderedShareImage)
                        ) {
                            Label("Share", systemImage: "square.and.arrow.up")
                                .fontWeight(.semibold)
                        }
                    }
                }
            }
            .task {
                if let first = lines.first {
                    selectedIndices = [first.index]
                }
                artworkImage = await ArtworkCache.shared.image(forKey: track.artworkKey, fullResolution: true)
                renderCardSnapshot()
            }
        }
    }

    private var lyricCardPreview: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                if let artworkImage {
                    Image(uiImage: artworkImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 48, height: 48)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                } else {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(.white.opacity(0.2))
                        .frame(width: 48, height: 48)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(track.title)
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Text(track.artist)
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1)
                }
                Spacer()
            }

            VStack(alignment: .leading, spacing: 8) {
                ForEach(selectedLines.isEmpty ? Array(lines.prefix(2)) : selectedLines) { line in
                    Text(line.text)
                        .font(.title3.bold())
                        .foregroundStyle(.white)
                }
            }
            .padding(.vertical, 6)

            HStack {
                Image(systemName: "waveform")
                    .font(.caption2)
                Text("AURIC · \(track.qualityBadge.uppercased())")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
            }
            .foregroundStyle(.white.opacity(0.65))
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: cardGradientColors,
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
        )
    }

    @MainActor
    private func renderCardSnapshot() {
        let renderer = ImageRenderer(content: lyricCardPreview.frame(width: 360))
        renderer.scale = 3.0
        if let uiImage = renderer.uiImage {
            renderedShareImage = Image(uiImage: uiImage)
        }
    }
}
