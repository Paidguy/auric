import SwiftUI

struct LyricsView: View {
    let document: LyricsDocument?
    let currentTime: TimeInterval
    var isPlaying: Bool = true
    var outputLatency: TimeInterval = 0
    var syncOffset: TimeInterval = 0
    let isLoading: Bool
    let onSeek: (TimeInterval) -> Void
    var onAdjustSyncOffset: ((TimeInterval) -> Void)? = nil
    var onReloadLyrics: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("auric.wordByWordLyricsEnabled") private var wordByWordEnabled: Bool = true
    @AppStorage("auric.lyricsDisplayType") private var lyricsDisplayTypeRaw: String = LyricsDisplayType.wordByWord.rawValue
    @AppStorage("auric.lyricsFontSizePreset") private var lyricsFontSizePresetRaw: String = LyricsFontSizePreset.standard.rawValue
    @AppStorage("auric.lyricsTextAlignment") private var lyricsTextAlignmentRaw: String = LyricsTextAlignmentOption.leading.rawValue
    @AppStorage("auric.showLyricsTranslations") private var showLyricsTranslations: Bool = true
    @AppStorage("auric.showInstrumentalInterludeDots") private var showInstrumentalInterludeDots: Bool = true
    @AppStorage("auric.lyricsAutoScrollAnchor") private var lyricsAutoScrollAnchorRaw: String = LyricsAutoScrollAnchorOption.upperThird.rawValue
    @AppStorage("auric.lyricsInactiveLineStyle") private var lyricsInactiveLineStyleRaw: String = LyricsInactiveLineStyle.progressiveBlur.rawValue

    @State private var userIsScrollingManually = false
    @State private var showSyncControls = false
    @State private var manualScrollResetTask: Task<Void, Never>?

    private var activeDisplayType: LyricsDisplayType {
        LyricsDisplayType(rawValue: lyricsDisplayTypeRaw) ?? (wordByWordEnabled ? .wordByWord : .lineByLine)
    }

    private var activeFontSizePreset: LyricsFontSizePreset {
        LyricsFontSizePreset(rawValue: lyricsFontSizePresetRaw) ?? .standard
    }

    private var activeAlignmentOption: LyricsTextAlignmentOption {
        LyricsTextAlignmentOption(rawValue: lyricsTextAlignmentRaw) ?? .leading
    }

    private var activeAnchorOption: LyricsAutoScrollAnchorOption {
        LyricsAutoScrollAnchorOption(rawValue: lyricsAutoScrollAnchorRaw) ?? .upperThird
    }

    private var activeInactiveLineStyle: LyricsInactiveLineStyle {
        LyricsInactiveLineStyle(rawValue: lyricsInactiveLineStyleRaw) ?? .progressiveBlur
    }

    private func setDisplayType(_ mode: LyricsDisplayType) {
        lyricsDisplayTypeRaw = mode.rawValue
        wordByWordEnabled = (mode == .wordByWord)
    }

    var body: some View {
        Group {
            if isLoading {
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(.white)
                    Text("Loading lyrics...")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.62))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let doc = document, doc.isInstrumental {
                VStack(spacing: 14) {
                    Image(systemName: "waveform")
                        .font(.system(size: 38, weight: .light))
                        .foregroundStyle(.white.opacity(0.55))

                    Text("Instrumental Track")
                        .font(.headline)
                        .foregroundStyle(.white.opacity(0.90))

                    Text("No vocals or lyrics are associated with this instrumental recording.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.56))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 28)

                    if let onReloadLyrics {
                        Button {
                            Haptics.selection()
                            onReloadLyrics()
                        } label: {
                            Label("Recheck Lyrics", systemImage: "arrow.clockwise")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.88))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Color.white.opacity(0.14), in: Capsule())
                        }
                        .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.94))
                        .padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let doc = document, !doc.lines.isEmpty {
                if doc.isTimeSynced && activeDisplayType != .plainText {
                    syncedLyricsList(document: doc)
                } else {
                    plainLyricsScroll(document: doc)
                }
            } else {
                VStack(spacing: 14) {
                    Image(systemName: "quote.bubble")
                        .font(.system(size: 38, weight: .light))
                        .foregroundStyle(.white.opacity(0.45))

                    Text("No Lyrics Available")
                        .font(.headline)
                        .foregroundStyle(.white.opacity(0.86))

                    Text("Embedded lyrics, sidecar .lrc / .ttml files, and synced online lyrics appear here automatically.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.56))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)

                    if let onReloadLyrics {
                        Button {
                            Haptics.selection()
                            onReloadLyrics()
                        } label: {
                            Label("Retry Lyrics Lookup", systemImage: "arrow.clockwise")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white.opacity(0.88))
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .background(Color.white.opacity(0.14), in: Capsule())
                        }
                        .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.94))
                        .padding(.top, 4)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func syncedLyricsList(document: LyricsDocument) -> some View {
        let lines = document.lines
        let activeIdx = document.activeLineIndex(
            at: currentTime,
            syncOffset: syncOffset,
            outputLatency: outputLatency
        )
        let activeGap = document.activeInstrumentalGap(
            at: currentTime,
            syncOffset: syncOffset,
            outputLatency: outputLatency
        )
        let effectiveWordsTime = currentTime - min(0.45, max(0, outputLatency)) + syncOffset + 0.045
        let useWordSync = document.isWordSynced && (activeDisplayType == .wordByWord)

        return ScrollViewReader { proxy in
            ZStack(alignment: .bottom) {
                syncedLyricsScrollView(
                    document: document,
                    lines: lines,
                    activeIdx: activeIdx,
                    activeGap: activeGap,
                    effectiveWordsTime: effectiveWordsTime,
                    useWordSync: useWordSync,
                    proxy: proxy
                )

                if userIsScrollingManually, let idx = activeIdx {
                    resumeAutoScrollButton(index: idx, lines: lines, proxy: proxy)
                }
            }
            .animation(.spring(response: 0.30, dampingFraction: 0.84), value: userIsScrollingManually)
        }
    }

    private func syncedLyricsScrollView(
        document: LyricsDocument,
        lines: [LyricsLine],
        activeIdx: Int?,
        activeGap: (targetLineIndex: Int, progress: Double)?,
        effectiveWordsTime: TimeInterval,
        useWordSync: Bool,
        proxy: ScrollViewProxy
    ) -> some View {
        let fontPreset = activeFontSizePreset
        let isCentered = (activeAlignmentOption == .center)
        let showTrans = showLyricsTranslations
        let showDots = showInstrumentalInterludeDots
        let inactiveStyle = activeInactiveLineStyle

        return ScrollView(.vertical, showsIndicators: false) {
            LazyVStack(alignment: isCentered ? .center : .leading, spacing: fontPreset.lineSpacing) {
                lyricsToolbarRow(document: document)
                    .padding(.top, 8)

                ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                    let isActive = (index == activeIdx)
                    let distance = activeIdx.map { min(3, abs(index - $0)) } ?? 3
                    let isPast = activeIdx.map { index < $0 } ?? false

                    if showDots,
                       line.hasPrecedingInstrumentalGap,
                       let gap = activeGap,
                       gap.targetLineIndex == index {
                        InstrumentalInterludeDotsView(progress: gap.progress)
                            .id("gap_\(line.id)")
                    }

                    SyncedLyricLineRow(
                        line: line,
                        isActive: isActive,
                        isPast: isPast,
                        distanceBand: distance,
                        isWordSyncedDocument: useWordSync,
                        isPlaying: isPlaying,
                        activeWordTime: (isActive && useWordSync) ? effectiveWordsTime : -1,
                        reduceMotion: reduceMotion,
                        primaryFontSize: fontPreset.primaryFontSize,
                        secondaryFontSize: fontPreset.secondaryFontSize,
                        centerAligned: isCentered,
                        showTranslations: showTrans,
                        inactiveLineStyle: inactiveStyle,
                        onTapLine: {
                            Haptics.selection()
                            let targetSeek = max(0, line.startTime - syncOffset)
                            onSeek(targetSeek)
                            userIsScrollingManually = false
                            scrollToLine(index: index, lines: lines, proxy: proxy, animated: true)
                        }
                    )
                    .equatable()
                    .id(line.id)
                }

                Spacer(minLength: 136)
            }
            .padding(.horizontal, 4)
        }
        .simultaneousGesture(
            DragGesture(minimumDistance: 10)
                .onChanged { _ in
                    handleManualLyricsScroll(activeIdx: activeIdx, lines: lines, proxy: proxy)
                }
        )
        .onAppear {
            if let idx = activeIdx {
                DispatchQueue.main.async {
                    scrollToLine(index: idx, lines: lines, proxy: proxy, animated: false)
                }
            }
        }
        .onChange(of: document.lines.first?.id) { _, _ in
            userIsScrollingManually = false
            if let idx = activeIdx {
                scrollToLine(index: idx, lines: lines, proxy: proxy, animated: false)
            }
        }
        .onChange(of: activeIdx) { _, newIndex in
            guard !userIsScrollingManually,
                  let idx = newIndex,
                  idx < lines.count else { return }
            scrollToLine(index: idx, lines: lines, proxy: proxy, animated: true)
        }
    }

    private func handleManualLyricsScroll(activeIdx: Int?, lines: [LyricsLine], proxy: ScrollViewProxy) {
        if !userIsScrollingManually {
            userIsScrollingManually = true
        }
        manualScrollResetTask?.cancel()
        manualScrollResetTask = Task {
            try? await Task.sleep(nanoseconds: 3_800_000_000)
            if !Task.isCancelled {
                await MainActor.run {
                    userIsScrollingManually = false
                    if let idx = activeIdx {
                        scrollToLine(index: idx, lines: lines, proxy: proxy, animated: true)
                    }
                }
            }
        }
    }

    private func resumeAutoScrollButton(index: Int, lines: [LyricsLine], proxy: ScrollViewProxy) -> some View {
        Button {
            Haptics.selection()
            manualScrollResetTask?.cancel()
            userIsScrollingManually = false
            scrollToLine(index: index, lines: lines, proxy: proxy, animated: true)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "arrow.up.and.down.text.horizontal")
                    .font(.system(size: 12, weight: .bold))
                Text("Resume Sync")
                    .font(.system(size: 13, weight: .semibold))
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(Color.white.opacity(0.22), lineWidth: 0.6)
            )
            .shadow(color: .black.opacity(0.32), radius: 12, x: 0, y: 5)
        }
        .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.92))
        .padding(.bottom, 18)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func scrollToLine(
        index: Int,
        lines: [LyricsLine],
        proxy: ScrollViewProxy,
        animated: Bool
    ) {
        guard index >= 0 && index < lines.count else { return }
        let targetId = lines[index].id
        let anchorY: CGFloat = (activeAnchorOption == .centered) ? 0.46 : 0.27
        let anchor = UnitPoint(x: 0.5, y: anchorY)
        if !animated || reduceMotion {
            proxy.scrollTo(targetId, anchor: anchor)
        } else {
            withAnimation(.spring(response: 0.36, dampingFraction: 0.86)) {
                proxy.scrollTo(targetId, anchor: anchor)
            }
        }
    }

    @ViewBuilder
    private func lyricsAppearanceMenu(document: LyricsDocument) -> some View {
        Menu {
            Section("Lyrics Mode") {
                ForEach(LyricsDisplayType.allCases) { mode in
                    Button {
                        Haptics.selection()
                        withAnimation(.snappy(duration: 0.22)) {
                            setDisplayType(mode)
                        }
                    } label: {
                        HStack {
                            Label(mode.displayName, systemImage: mode.systemImage)
                            if activeDisplayType == mode {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }

            Section("Text Size") {
                ForEach(LyricsFontSizePreset.allCases) { preset in
                    Button {
                        Haptics.selection()
                        withAnimation(.snappy(duration: 0.22)) {
                            lyricsFontSizePresetRaw = preset.rawValue
                        }
                    } label: {
                        HStack {
                            Text(preset.displayName)
                            if activeFontSizePreset == preset {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }
            }

            Section("Alignment & Details") {
                ForEach(LyricsTextAlignmentOption.allCases) { align in
                    Button {
                        Haptics.selection()
                        withAnimation(.snappy(duration: 0.22)) {
                            lyricsTextAlignmentRaw = align.rawValue
                        }
                    } label: {
                        HStack {
                            Label(align.displayName, systemImage: align.systemImage)
                            if activeAlignmentOption == align {
                                Image(systemName: "checkmark")
                            }
                        }
                    }
                }

                Button {
                    Haptics.selection()
                    showLyricsTranslations.toggle()
                } label: {
                    Label(
                        showLyricsTranslations ? "Hide Translations" : "Show Translations",
                        systemImage: "character.book.closed"
                    )
                }

                if document.isTimeSynced {
                    Button {
                        Haptics.selection()
                        showInstrumentalInterludeDots.toggle()
                    } label: {
                        Label(
                            showInstrumentalInterludeDots ? "Hide Instrumental Dots" : "Show Instrumental Dots",
                            systemImage: "ellipsis"
                        )
                    }
                }
            }

            if document.isTimeSynced {
                Section("Inactive Lines & Scroll Focus") {
                    ForEach(LyricsInactiveLineStyle.allCases) { style in
                        Button {
                            Haptics.selection()
                            withAnimation(.snappy(duration: 0.22)) {
                                lyricsInactiveLineStyleRaw = style.rawValue
                            }
                        } label: {
                            HStack {
                                Text(style.displayName)
                                if activeInactiveLineStyle == style {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }

                    ForEach(LyricsAutoScrollAnchorOption.allCases) { anchorOpt in
                        Button {
                            Haptics.selection()
                            lyricsAutoScrollAnchorRaw = anchorOpt.rawValue
                        } label: {
                            HStack {
                                Text("Focus: \(anchorOpt.shortLabel)")
                                if activeAnchorOption == anchorOpt {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                Image(systemName: "textformat.size")
                    .font(.system(size: 10, weight: .semibold))
                Text(activeDisplayType.shortBadge)
                    .font(.system(size: 11, weight: .bold))
            }
            .foregroundStyle(.white.opacity(0.88))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.white.opacity(0.16), in: Capsule())
        }
        .accessibilityLabel("Lyrics Display Options")
    }

    @ViewBuilder
    private func lyricsToolbarRow(document: LyricsDocument) -> some View {
        let modeBadgeLabel: String = {
            switch activeDisplayType {
            case .plainText:
                return "Plain Lyrics · \(document.source.rawValue)"
            case .lineByLine:
                return "Line Sync · \(document.source.rawValue)"
            case .wordByWord:
                if document.isEstimatedTiming {
                    return "Word Sync (Cadence) · \(document.source.rawValue)"
                }
                return "Word-Synced · \(document.source.rawValue)"
            }
        }()

        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                HStack(spacing: 5) {
                    Image(systemName: activeDisplayType.systemImage)
                        .font(.system(size: 10, weight: .bold))
                    Text(modeBadgeLabel)
                        .font(.system(size: 11, weight: .semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(.white.opacity(0.58))

                Spacer(minLength: 4)

                lyricsAppearanceMenu(document: document)

                if onAdjustSyncOffset != nil && activeDisplayType != .plainText {
                    Button {
                        Haptics.selection()
                        withAnimation(.snappy(duration: 0.22)) {
                            showSyncControls.toggle()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "timer")
                                .font(.system(size: 11, weight: .semibold))
                            Text(abs(syncOffset) < 0.01 ? "Sync" : String(format: "%+.2fs", syncOffset))
                                .font(.system(size: 11, weight: .bold).monospacedDigit())
                        }
                        .foregroundStyle(abs(syncOffset) < 0.01 ? .white.opacity(0.76) : AuricTheme.hiResGold)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(Color.white.opacity(showSyncControls ? 0.22 : 0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }

                if let onReloadLyrics {
                    Button {
                        Haptics.selection()
                        onReloadLyrics()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white.opacity(0.72))
                            .frame(width: 28, height: 26)
                            .background(Color.white.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Reload Lyrics")
                }
            }

            if showSyncControls, let onAdjustSyncOffset {
                HStack(spacing: 8) {
                    Button {
                        Haptics.selection()
                        onAdjustSyncOffset(syncOffset - 0.25)
                    } label: {
                        Text("−0.25s")
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.16), in: Capsule())
                    }
                    .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.92))

                    Text(abs(syncOffset) < 0.01 ? "On Beat (0.00s)" : String(format: "Offset %+.2fs", syncOffset))
                        .font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.86))
                        .frame(maxWidth: .infinity)

                    if abs(syncOffset) >= 0.01 {
                        Button {
                            Haptics.selection()
                            onAdjustSyncOffset(0)
                        } label: {
                            Text("Reset")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(AuricTheme.hiResGold)
                                .padding(.horizontal, 9)
                                .padding(.vertical, 6)
                                .background(Color.white.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        Haptics.selection()
                        onAdjustSyncOffset(syncOffset + 0.25)
                    } label: {
                        Text("+0.25s")
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 11)
                            .padding(.vertical, 6)
                            .background(Color.white.opacity(0.16), in: Capsule())
                    }
                    .buttonStyle(ScaleTouchButtonStyle(scaleAmount: 0.92))
                }
                .padding(8)
                .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }

    private func plainLyricsScroll(document: LyricsDocument) -> some View {
        let fontPreset = activeFontSizePreset
        let isCentered = (activeAlignmentOption == .center)

        return ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: isCentered ? .center : .leading, spacing: 14) {
                HStack {
                    Text("\(document.isTimeSynced ? "Plain View" : "Unsynced Lyrics") · \(document.source.rawValue)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.54))
                    Spacer()

                    lyricsAppearanceMenu(document: document)

                    if let onReloadLyrics {
                        Button {
                            Haptics.selection()
                            onReloadLyrics()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white.opacity(0.72))
                                .frame(width: 28, height: 26)
                                .background(Color.white.opacity(0.12), in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 8)

                ForEach(document.lines) { line in
                    VStack(alignment: isCentered ? .center : .leading, spacing: 4) {
                        Text(line.text)
                            .font(.system(size: fontPreset.plainTextFontSize, weight: .semibold))
                            .foregroundStyle(.white.opacity(0.90))
                            .lineSpacing(6)
                            .multilineTextAlignment(isCentered ? .center : .leading)
                            .frame(maxWidth: .infinity, alignment: isCentered ? .center : .leading)

                        if showLyricsTranslations, let translation = line.translationText, !translation.isEmpty {
                            Text(translation)
                                .font(.system(size: fontPreset.secondaryFontSize, weight: .medium))
                                .foregroundStyle(.white.opacity(0.58))
                                .multilineTextAlignment(isCentered ? .center : .leading)
                                .frame(maxWidth: .infinity, alignment: isCentered ? .center : .leading)
                        }
                    }
                }

                Spacer(minLength: 90)
            }
            .padding(.horizontal, 4)
        }
    }
}

// MARK: - Equatable Lyric Line Row (Eliminates Re-Renders on Inactive Lines & Runs 60fps Sweep on Active Line)

private struct SyncedLyricLineRow: View, Equatable {
    let line: LyricsLine
    let isActive: Bool
    let isPast: Bool
    let distanceBand: Int
    let isWordSyncedDocument: Bool
    let isPlaying: Bool
    let activeWordTime: TimeInterval
    let reduceMotion: Bool
    let primaryFontSize: CGFloat
    let secondaryFontSize: CGFloat
    let centerAligned: Bool
    let showTranslations: Bool
    let inactiveLineStyle: LyricsInactiveLineStyle
    let onTapLine: () -> Void

    static func == (lhs: SyncedLyricLineRow, rhs: SyncedLyricLineRow) -> Bool {
        guard lhs.line.id == rhs.line.id,
              lhs.isActive == rhs.isActive,
              lhs.isPast == rhs.isPast,
              lhs.distanceBand == rhs.distanceBand,
              lhs.isWordSyncedDocument == rhs.isWordSyncedDocument,
              lhs.isPlaying == rhs.isPlaying,
              lhs.reduceMotion == rhs.reduceMotion,
              lhs.primaryFontSize == rhs.primaryFontSize,
              lhs.centerAligned == rhs.centerAligned,
              lhs.showTranslations == rhs.showTranslations,
              lhs.inactiveLineStyle == rhs.inactiveLineStyle else {
            return false
        }
        // Only update the single active word-synced row when playback time progresses
        if lhs.isActive && lhs.isWordSyncedDocument && !lhs.line.words.isEmpty {
            return abs(lhs.activeWordTime - rhs.activeWordTime) < 0.015
        }
        return true
    }

    private var inactiveOpacity: Double {
        switch inactiveLineStyle {
        case .highContrast:
            if isPast {
                return distanceBand == 1 ? 0.56 : 0.42
            } else {
                return distanceBand == 1 ? 0.74 : 0.58
            }
        case .progressiveBlur, .dimmedOnly:
            if isPast {
                return distanceBand == 1 ? 0.35 : 0.22
            } else {
                return distanceBand == 1 ? 0.52 : 0.36
            }
        }
    }

    private var inactiveBlurRadius: CGFloat {
        guard !isActive, inactiveLineStyle == .progressiveBlur, !reduceMotion else { return 0 }
        switch distanceBand {
        case 1: return 0.7
        case 2: return 1.5
        default: return 2.2
        }
    }

    var body: some View {
        let horizontalAlignment: HorizontalAlignment = centerAligned ? .center : (line.isRightAlignedDuet ? .trailing : .leading)
        let textAlignment: TextAlignment = centerAligned ? .center : (line.isRightAlignedDuet ? .trailing : .leading)
        let frameAlignment: Alignment = centerAligned ? .center : (line.isRightAlignedDuet ? .trailing : .leading)
        let scaleAnchor: UnitPoint = centerAligned ? .center : (line.isRightAlignedDuet ? .trailing : .leading)

        Button(action: onTapLine) {
            VStack(alignment: horizontalAlignment, spacing: 5) {
                Group {
                    if isActive && isWordSyncedDocument && !line.words.isEmpty {
                        ActiveWordSyncedLineTextView(
                            line: line,
                            anchorWordTime: activeWordTime,
                            isPlaying: isPlaying,
                            reduceMotion: reduceMotion
                        )
                    } else {
                        Text(line.text)
                            .foregroundStyle(isActive ? Color.white : Color.white.opacity(inactiveOpacity))
                    }
                }
                .font(.system(size: line.isBackgroundVocal ? max(17, primaryFontSize - 6) : primaryFontSize, weight: .bold))
                .tracking(-0.3)
                .lineSpacing(4)

                if showTranslations, let translation = line.translationText, !translation.isEmpty {
                    Text(translation)
                        .font(.system(size: secondaryFontSize, weight: .medium))
                        .foregroundStyle(isActive ? Color.white.opacity(0.78) : Color.white.opacity(0.28))
                }

                if let bgVocal = line.backgroundVocalText, !bgVocal.isEmpty {
                    Text(bgVocal)
                        .font(.system(size: max(13, secondaryFontSize - 1), weight: .semibold))
                        .foregroundStyle(isActive ? Color.white.opacity(0.66) : Color.white.opacity(0.24))
                }
            }
            .blur(radius: inactiveBlurRadius)
            .scaleEffect(isActive ? 1.0 : 0.96, anchor: scaleAnchor)
            .multilineTextAlignment(textAlignment)
            .frame(maxWidth: .infinity, alignment: frameAlignment)
            .padding(.vertical, 2)
            .contentShape(Rectangle())
            .animation(
                reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.85),
                value: isActive
            )
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 60fps Sub-Word Progressive Karaoke Line Renderer (Isolated to Single Active Row)

private struct ActiveWordSyncedLineTextView: View {
    let line: LyricsLine
    let anchorWordTime: TimeInterval
    let isPlaying: Bool
    let reduceMotion: Bool

    @State private var anchorHostDate: Date = Date()
    @State private var baseWordTime: TimeInterval = 0

    var body: some View {
        Group {
            if isPlaying && !reduceMotion {
                TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !isPlaying)) { context in
                    let elapsed = max(0, min(0.12, context.date.timeIntervalSince(anchorHostDate)))
                    let smoothTime = baseWordTime + elapsed
                    progressiveWordHighlightedText(line: line, time: smoothTime)
                        .shadow(color: Color.white.opacity(0.22), radius: 8, x: 0, y: 0)
                }
            } else {
                progressiveWordHighlightedText(line: line, time: anchorWordTime)
            }
        }
        .onAppear {
            baseWordTime = anchorWordTime
            anchorHostDate = Date()
        }
        .onChange(of: anchorWordTime) { _, newValue in
            baseWordTime = newValue
            anchorHostDate = Date()
        }
    }

    /// Renders progressive character-level / sub-word fill across each word in the active line.
    private func progressiveWordHighlightedText(line: LyricsLine, time: TimeInterval) -> Text {
        var combined = Text("")
        let wordCount = line.words.count

        for (idx, word) in line.words.enumerated() {
            let suffix = (idx + 1 < wordCount) ? " " : ""
            let span = max(0.05, word.endTime - word.startTime)

            if time <= word.startTime {
                // Unsung word ahead of the current vocal position
                let preGlow = time >= word.startTime - 0.07 ? 0.50 : 0.36
                combined = combined + Text(word.text + suffix)
                    .foregroundStyle(Color.white.opacity(preGlow))
            } else if time >= word.endTime {
                // Already sung word
                let postGlow = time <= word.endTime + 0.14 ? 0.99 : 0.92
                combined = combined + Text(word.text + suffix)
                    .foregroundStyle(Color.white.opacity(postGlow))
            } else {
                // Currently sung word: progressive character-by-character luminance sweep
                let rawProgress = min(1.0, max(0.0, (time - word.startTime) / span))
                // Smooth ease-out curve so the vocal attack pops immediately
                let progress = 1.0 - pow(1.0 - rawProgress, 1.45)
                let chars = Array(word.text)
                let count = chars.count

                if count <= 1 {
                    let opacity = 0.55 + 0.45 * progress
                    combined = combined + Text(word.text + suffix)
                        .foregroundStyle(Color.white.opacity(opacity))
                } else {
                    let exactCharPos = progress * Double(count)
                    let fullLitCount = min(count, max(0, Int(floor(exactCharPos))))
                    let partialFraction = exactCharPos - Double(fullLitCount)

                    if fullLitCount > 0 {
                        let litPart = String(chars[0 ..< fullLitCount])
                        combined = combined + Text(litPart)
                            .foregroundStyle(Color.white)
                    }
                    if fullLitCount < count {
                        let currentGlyph = String(chars[fullLitCount])
                        let glyphOpacity = 0.46 + 0.54 * partialFraction
                        combined = combined + Text(currentGlyph)
                            .foregroundStyle(Color.white.opacity(glyphOpacity))

                        if fullLitCount + 1 < count {
                            let remainingPart = String(chars[(fullLitCount + 1) ..< count])
                            combined = combined + Text(remainingPart)
                                .foregroundStyle(Color.white.opacity(0.42))
                        }
                    }
                    if !suffix.isEmpty {
                        let spaceOpacity = progress > 0.85 ? 0.92 : 0.42
                        combined = combined + Text(suffix)
                            .foregroundStyle(Color.white.opacity(spaceOpacity))
                    }
                }
            }
        }
        return combined
    }
}

// MARK: - Apple Music 3-Dot Instrumental Interlude Indicator

private struct InstrumentalInterludeDotsView: View {
    let progress: Double

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0 ..< 3, id: \.self) { index in
                let thresholdStart = Double(index) / 3.0
                let thresholdEnd = Double(index + 1) / 3.0
                let localProgress = min(1.0, max(0.0, (progress - thresholdStart) / max(0.01, thresholdEnd - thresholdStart)))
                Circle()
                    .fill(Color.white.opacity(0.28 + 0.72 * localProgress))
                    .frame(width: 9 + 2.5 * localProgress, height: 9 + 2.5 * localProgress)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Color.white.opacity(0.11), in: Capsule())
        .accessibilityLabel("Instrumental break")
    }
}
