import SwiftUI

struct LyricsView: View {
    let document: LyricsDocument?
    let currentTime: TimeInterval
    var outputLatency: TimeInterval = 0
    var syncOffset: TimeInterval = 0
    let isLoading: Bool
    let onSeek: (TimeInterval) -> Void
    var onAdjustSyncOffset: ((TimeInterval) -> Void)? = nil
    var onReloadLyrics: (() -> Void)? = nil

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var userIsScrollingManually = false
    @State private var showSyncControls = false
    @State private var manualScrollResetTask: Task<Void, Never>?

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
            } else if let doc = document, !doc.lines.isEmpty {
                if doc.isTimeSynced {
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
        let effectiveWordsTime = currentTime - min(0.45, max(0, outputLatency)) + syncOffset + 0.04

        return ScrollViewReader { proxy in
            ZStack(alignment: .bottom) {
                ScrollView(.vertical, showsIndicators: false) {
                    LazyVStack(alignment: .leading, spacing: 22) {
                        // Top metadata & timing sync bar
                        lyricsToolbarRow(document: document)
                            .padding(.top, 8)

                        ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                            let isActive = (index == activeIdx)
                            let distance = activeIdx.map { min(3, abs(index - $0)) } ?? 3
                            let isPast = activeIdx.map { index < $0 } ?? false

                            // Apple Music 3-dot instrumental interlude indicator before lines with long instrumental breaks
                            if line.hasPrecedingInstrumentalGap,
                               let gap = activeGap,
                               gap.targetLineIndex == index {
                                InstrumentalInterludeDotsView(progress: gap.progress)
                                    .id("gap_\(line.id)")
                                    .transition(.opacity.combined(with: .scale(scale: 0.88)))
                            }

                            SyncedLyricLineRow(
                                line: line,
                                isActive: isActive,
                                isPast: isPast,
                                distanceBand: distance,
                                isWordSyncedDocument: document.isWordSynced,
                                activeWordTime: (isActive && document.isWordSynced) ? effectiveWordsTime : -1,
                                reduceMotion: reduceMotion,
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

                // Floating "Resume Auto-Scroll" button when user manually scrolls away
                if userIsScrollingManually, let idx = activeIdx {
                    Button {
                        Haptics.selection()
                        manualScrollResetTask?.cancel()
                        userIsScrollingManually = false
                        scrollToLine(index: idx, lines: lines, proxy: proxy, animated: true)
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
            }
            .animation(.spring(response: 0.30, dampingFraction: 0.84), value: userIsScrollingManually)
        }
    }

    private func scrollToLine(
        index: Int,
        lines: [LyricsLine],
        proxy: ScrollViewProxy,
        animated: Bool
    ) {
        guard index >= 0 && index < lines.count else { return }
        let targetId = lines[index].id
        let anchor = UnitPoint(x: 0.5, y: 0.27)
        if !animated || reduceMotion {
            proxy.scrollTo(targetId, anchor: anchor)
        } else {
            withAnimation(.spring(response: 0.38, dampingFraction: 0.86)) {
                proxy.scrollTo(targetId, anchor: anchor)
            }
        }
    }

    @ViewBuilder
    private func lyricsToolbarRow(document: LyricsDocument) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                HStack(spacing: 5) {
                    Image(systemName: document.isWordSynced ? "waveform.badge.mic" : "clock.badge.checkmark")
                        .font(.system(size: 10, weight: .bold))
                    Text(document.isWordSynced ? "Word-Synced · \(document.source.rawValue)" : "Time-Synced · \(document.source.rawValue)")
                        .font(.system(size: 11, weight: .semibold))
                }
                .foregroundStyle(.white.opacity(0.56))

                Spacer()

                if onAdjustSyncOffset != nil {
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
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Unsynced Lyrics · \(document.source.rawValue)")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.54))
                    Spacer()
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
                    Text(line.text)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.90))
                        .lineSpacing(6)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Spacer(minLength: 90)
            }
            .padding(.horizontal, 4)
        }
    }
}

// MARK: - Equatable Lyric Line Row (Eliminates 30Hz Re-Renders on Inactive Lines)

private struct SyncedLyricLineRow: View, Equatable {
    let line: LyricsLine
    let isActive: Bool
    let isPast: Bool
    let distanceBand: Int
    let isWordSyncedDocument: Bool
    let activeWordTime: TimeInterval
    let reduceMotion: Bool
    let onTapLine: () -> Void

    static func == (lhs: SyncedLyricLineRow, rhs: SyncedLyricLineRow) -> Bool {
        guard lhs.line.id == rhs.line.id,
              lhs.isActive == rhs.isActive,
              lhs.isPast == rhs.isPast,
              lhs.distanceBand == rhs.distanceBand,
              lhs.isWordSyncedDocument == rhs.isWordSyncedDocument,
              lhs.reduceMotion == rhs.reduceMotion else {
            return false
        }
        // Only re-render at 30Hz if this specific line is currently active AND word-synced
        if lhs.isActive && lhs.isWordSyncedDocument && !lhs.line.words.isEmpty {
            return abs(lhs.activeWordTime - rhs.activeWordTime) < 0.025
        }
        return true
    }

    private var inactiveOpacity: Double {
        if isPast {
            return distanceBand == 1 ? 0.36 : 0.24
        } else {
            return distanceBand == 1 ? 0.54 : 0.38
        }
    }

    var body: some View {
        let horizontalAlignment: HorizontalAlignment = line.isRightAlignedDuet ? .trailing : .leading
        let textAlignment: TextAlignment = line.isRightAlignedDuet ? .trailing : .leading
        let frameAlignment: Alignment = line.isRightAlignedDuet ? .trailing : .leading

        Button(action: onTapLine) {
            VStack(alignment: horizontalAlignment, spacing: 5) {
                Group {
                    if isActive && isWordSyncedDocument && !line.words.isEmpty {
                        wordHighlightedText(line: line, time: activeWordTime)
                    } else {
                        Text(line.text)
                            .foregroundStyle(isActive ? Color.white : Color.white.opacity(inactiveOpacity))
                    }
                }
                .font(.system(size: line.isBackgroundVocal ? 20 : 27, weight: .bold))
                .tracking(-0.3)
                .lineSpacing(3)

                if let translation = line.translationText, !translation.isEmpty {
                    Text(translation)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(isActive ? Color.white.opacity(0.78) : Color.white.opacity(0.28))
                }

                if let bgVocal = line.backgroundVocalText, !bgVocal.isEmpty {
                    Text(bgVocal)
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(isActive ? Color.white.opacity(0.66) : Color.white.opacity(0.24))
                }
            }
            .scaleEffect(isActive ? 1.0 : 0.96, anchor: line.isRightAlignedDuet ? .trailing : .leading)
            .blur(radius: (!reduceMotion && !isActive && distanceBand >= 2) ? 0.8 : 0)
            .multilineTextAlignment(textAlignment)
            .frame(maxWidth: .infinity, alignment: frameAlignment)
            .padding(.vertical, 2)
            .contentShape(Rectangle())
            .animation(
                reduceMotion ? nil : .spring(response: 0.34, dampingFraction: 0.84),
                value: isActive
            )
        }
        .buttonStyle(.plain)
    }

    private func wordHighlightedText(line: LyricsLine, time: TimeInterval) -> Text {
        var combined = Text("")
        for (idx, word) in line.words.enumerated() {
            let isSung = time >= word.startTime
            let isCurrentWord = time >= word.startTime && time <= word.endTime + 0.08
            let opacity: Double = isCurrentWord ? 1.0 : (isSung ? 0.92 : 0.42)
            let piece = Text(word.text + (idx + 1 < line.words.count ? " " : ""))
                .foregroundStyle(Color.white.opacity(opacity))
            combined = combined + piece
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
