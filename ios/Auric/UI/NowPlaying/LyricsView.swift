import SwiftUI

struct LyricsView: View {
    let document: LyricsDocument?
    let currentTime: TimeInterval
    let isLoading: Bool
    let onSeek: (TimeInterval) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var userIsScrollingManually = false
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
                    plainLyricsScroll(lines: doc.lines)
                }
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "quote.bubble")
                        .font(.system(size: 38, weight: .light))
                        .foregroundStyle(.white.opacity(0.45))

                    Text("No Lyrics Available")
                        .font(.headline)
                        .foregroundStyle(.white.opacity(0.86))

                    Text("Embedded lyrics and matching .lrc or .ttml files appear here automatically.")
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.56))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private func syncedLyricsList(document: LyricsDocument) -> some View {
        let lines = document.lines
        let activeIdx = document.activeLineIndex(at: currentTime)

        return ScrollViewReader { proxy in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 24) {
                    Spacer(minLength: 26)

                    ForEach(Array(lines.enumerated()), id: \.element.id) { index, line in
                        let isActive = (index == activeIdx)
                        let distance = activeIdx.map { abs(index - $0) } ?? 99
                        let isPast = activeIdx.map { index < $0 } ?? false
                        let horizontalAlignment: HorizontalAlignment = line.isRightAlignedDuet ? .trailing : .leading
                        let textAlignment: TextAlignment = line.isRightAlignedDuet ? .trailing : .leading
                        let frameAlignment: Alignment = line.isRightAlignedDuet ? .trailing : .leading

                        Button {
                            Haptics.selection()
                            onSeek(line.startTime)
                            userIsScrollingManually = false
                        } label: {
                            VStack(alignment: horizontalAlignment, spacing: 5) {
                                Group {
                                    if !line.words.isEmpty, isActive {
                                        wordHighlightedText(line: line)
                                    } else {
                                        Text(line.text)
                                    }
                                }
                                .font(.system(size: line.isBackgroundVocal ? 20 : 27, weight: .bold))
                                .tracking(-0.3)
                                .lineSpacing(3)
                                .foregroundStyle(
                                    isActive
                                        ? Color.white
                                        : (isPast ? Color.white.opacity(0.28) : Color.white.opacity(0.42))
                                )

                                if let translation = line.translationText, !translation.isEmpty {
                                    Text(translation)
                                        .font(.system(size: 16, weight: .medium))
                                        .foregroundStyle(isActive ? Color.white.opacity(0.76) : Color.white.opacity(0.32))
                                }

                                if let bgVocal = line.backgroundVocalText, !bgVocal.isEmpty {
                                    Text(bgVocal)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(isActive ? Color.white.opacity(0.64) : Color.white.opacity(0.26))
                                }
                            }
                            .blur(radius: reduceMotion ? 0 : (isActive ? 0 : (distance == 1 ? 0.5 : 1.5)))
                            .scaleEffect(isActive ? 1.0 : 0.96, anchor: line.isRightAlignedDuet ? .trailing : .leading)
                            .multilineTextAlignment(textAlignment)
                            .frame(maxWidth: .infinity, alignment: frameAlignment)
                            .animation(
                                reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.84),
                                value: activeIdx
                            )
                        }
                        .buttonStyle(.plain)
                        .id(line.id)
                    }

                    Spacer(minLength: 140)
                }
                .padding(.horizontal, 2)
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 12)
                    .onChanged { _ in
                        userIsScrollingManually = true
                        manualScrollResetTask?.cancel()
                        manualScrollResetTask = Task {
                            try? await Task.sleep(nanoseconds: 4_500_000_000)
                            if !Task.isCancelled {
                                await MainActor.run {
                                    userIsScrollingManually = false
                                }
                            }
                        }
                    }
            )
            .onChange(of: activeIdx) { _, newIndex in
                guard !userIsScrollingManually,
                      let idx = newIndex,
                      idx < lines.count else { return }
                if reduceMotion {
                    proxy.scrollTo(lines[idx].id, anchor: UnitPoint(x: 0.5, y: 0.28))
                } else {
                    withAnimation(.spring(response: 0.44, dampingFraction: 0.86)) {
                        proxy.scrollTo(lines[idx].id, anchor: UnitPoint(x: 0.5, y: 0.28))
                    }
                }
            }
        }
    }

    private func wordHighlightedText(line: LyricsLine) -> Text {
        var combined = Text("")
        for (idx, word) in line.words.enumerated() {
            let isSung = currentTime >= word.startTime
            let piece = Text(word.text + (idx + 1 < line.words.count ? " " : ""))
                .foregroundStyle(isSung ? Color.white : Color.white.opacity(0.42))
            combined = combined + piece
        }
        return combined
    }

    private func plainLyricsScroll(lines: [LyricsLine]) -> some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                Spacer(minLength: 18)

                ForEach(lines) { line in
                    Text(line.text)
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.90))
                        .lineSpacing(6)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Spacer(minLength: 90)
            }
            .padding(.horizontal, 2)
        }
    }
}
