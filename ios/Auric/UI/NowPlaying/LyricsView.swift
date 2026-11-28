import SwiftUI

// MARK: - Apple Music Style Full-Screen Synced Lyrics View

struct AppleStyleLyricsView: View {
    let document: LyricsDocument
    @Bindable var appState: AppState

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var isManualScrolling = false
    @State private var manualScrollResetTask: Task<Void, Never>?

    private var engine: AudioPlayerEngine { appState.audioEngine }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !engine.isPlaying || reduceMotion)) { _ in
            let compensatedTime = max(0, engine.currentTime - engine.outputLatency)
            let activeIdx = document.activeLineIndex(at: compensatedTime)

            ScrollViewReader { proxy in
                ZStack(alignment: .bottom) {
                    ScrollView(showsIndicators: false) {
                        LazyVStack(alignment: .leading, spacing: 26) {
                            ForEach(document.lines) { line in
                                let isActive = (activeIdx == line.index)
                                let distance = abs(line.index - (activeIdx ?? 0))
                                let cellAlign: HorizontalAlignment = line.isRightAlignedDuet ? .trailing : .leading

                                VStack(alignment: cellAlign, spacing: 8) {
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
                                        wordSyncEnabled: document.isWordSynced && !reduceMotion,
                                        reduceMotion: reduceMotion
                                    ) {
                                        Haptics.selection()
                                        isManualScrolling = false
                                        engine.seek(to: line.startTime)
                                        if !engine.isPlaying {
                                            engine.resume()
                                        }
                                    }
                                }
                                .frame(
                                    maxWidth: .infinity,
                                    alignment: line.isRightAlignedDuet ? .trailing : .leading
                                )
                                .id(line.index)
                            }

                            Spacer(minLength: 96)
                        }
                        .padding(.horizontal, 28)
                        .padding(.top, 20)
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
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 8)
                                .auricGlassCapsule(clear: true, interactive: true)
                        }
                        .buttonStyle(.plain)
                        .padding(.bottom, 12)
                    }
                }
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

// MARK: - Single Lyric Line Cell

struct LyricsLineCellView: View {
    let line: LyricsLine
    let isActive: Bool
    let distanceFromActive: Int
    let playbackTime: TimeInterval
    let wordSyncEnabled: Bool
    let reduceMotion: Bool
    let onTapSeek: () -> Void

    private let baseFontSize: CGFloat = 26
    private let bgFontSize: CGFloat = 19

    private var lineOpacity: Double {
        if isActive { return 1.0 }
        switch distanceFromActive {
        case 1: return 0.48
        case 2: return 0.34
        default: return 0.22
        }
    }

    private var blurRadius: CGFloat {
        guard !reduceMotion && !isActive else { return 0 }
        return min(3.2, CGFloat(distanceFromActive) * 0.75)
    }

    private var textAlign: TextAlignment {
        line.isRightAlignedDuet ? .trailing : .leading
    }

    var body: some View {
        Button(action: onTapSeek) {
            VStack(
                alignment: line.isRightAlignedDuet ? .trailing : .leading,
                spacing: 6
            ) {
                if isActive && wordSyncEnabled && !line.words.isEmpty {
                    WordSyncedLineFlowView(
                        words: line.words,
                        playbackTime: playbackTime,
                        fontSize: line.isBackgroundVocal ? bgFontSize : baseFontSize,
                        isRightAligned: line.isRightAlignedDuet
                    )
                } else {
                    Text(line.text)
                        .font(.system(
                            size: line.isBackgroundVocal ? bgFontSize : baseFontSize,
                            weight: .bold
                        ))
                        .foregroundStyle(.white.opacity(lineOpacity))
                        .multilineTextAlignment(textAlign)
                }

                if let bg = line.backgroundVocalText, !bg.isEmpty {
                    Text(bg)
                        .font(.system(size: bgFontSize, weight: .semibold))
                        .foregroundStyle(.white.opacity(isActive ? 0.72 : 0.30))
                        .multilineTextAlignment(textAlign)
                }

                if let translation = line.translationText, !translation.isEmpty {
                    Text(translation)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.white.opacity(isActive ? 0.68 : 0.28))
                        .multilineTextAlignment(textAlign)
                }
            }
            .scaleEffect(isActive && !reduceMotion ? 1.02 : 1.0, anchor: line.isRightAlignedDuet ? .trailing : .leading)
            .blur(radius: blurRadius)
            .animation(reduceMotion ? nil : .easeOut(duration: 0.26), value: isActive)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Word-by-Word Sweep Flow View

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
            var x: CGFloat = (alignment == .trailing) ? (bounds.maxX - row.width) : bounds.minX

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
