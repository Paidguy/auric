import Foundation

/// Parses standard LRC, multi-timestamp LRC, Enhanced word-synced LRC (<mm:ss.xx>), and plain-text lyrics with character-weighted word interpolation fallback.
enum LRCParser {
    static func parse(
        rawText: String,
        source: LyricsSourceKind,
        totalDuration: TimeInterval
    ) -> LyricsDocument? {
        let normalized = rawText.replacingOccurrences(of: "\r\n", with: "\n")
            .replacingOccurrences(of: "\r", with: "\n")
        let rawLines = normalized.components(separatedBy: "\n")

        var offsetSeconds: TimeInterval = 0
        var parsedEntries: [(startTime: TimeInterval, text: String, inlineWords: [LyricsWordSpan])] = []
        var plainLines: [String] = []
        var foundAnyWordTags = false

        // First pass: detect [offset:+/-ms] anywhere in the file before adjusting timestamps
        for rawLine in rawLines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.lowercased().hasPrefix("[offset:") && trimmed.hasSuffix("]") {
                let inner = trimmed.dropFirst(8).dropLast()
                    .trimmingCharacters(in: .whitespaces)
                if let ms = Double(inner) {
                    offsetSeconds = ms / 1000.0
                }
                break
            }
        }

        for rawLine in rawLines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            if trimmed.lowercased().hasPrefix("[offset:") && trimmed.hasSuffix("]") {
                continue
            }

            // Skip standard LRC header tags like [ar:...], [ti:...], [al:...], [by:...]
            if isHeaderTag(trimmed) {
                continue
            }

            let (lineTimestamps, remainder) = extractLeadingTimestamps(from: trimmed)
            if lineTimestamps.isEmpty {
                plainLines.append(trimmed)
            } else {
                let (cleanedText, wordSpans) = parseEnhancedWords(in: remainder, offsetSeconds: offsetSeconds)
                if !wordSpans.isEmpty {
                    foundAnyWordTags = true
                }
                let baseLineTimestamp = lineTimestamps.first ?? 0
                for ts in lineTimestamps {
                    let adjusted = max(0, ts - offsetSeconds)
                    let repetitionDelta = ts - baseLineTimestamp
                    let shiftedWords: [LyricsWordSpan] = wordSpans.map { span in
                        guard abs(repetitionDelta) > 0.001 else { return span }
                        return LyricsWordSpan(
                            text: span.text,
                            startTime: max(0, span.startTime + repetitionDelta),
                            endTime: max(0.05, span.endTime + repetitionDelta)
                        )
                    }
                    parsedEntries.append((startTime: adjusted, text: cleanedText, inlineWords: shiftedWords))
                }
            }
        }

        // Case 1: Time-synced LRC (Standard or Enhanced)
        if !parsedEntries.isEmpty {
            parsedEntries.sort { $0.startTime < $1.startTime }

            // Merge consecutive entries with identical timestamps as main line + translationText
            var merged: [(startTime: TimeInterval, text: String, translation: String?, inlineWords: [LyricsWordSpan])] = []
            for entry in parsedEntries {
                // Skip completely empty lyric lines (often used as end markers in LRC)
                if entry.text.isEmpty { continue }
                if let last = merged.last, abs(last.startTime - entry.startTime) < 0.02 {
                    var updated = last
                    if updated.translation == nil && updated.text != entry.text {
                        updated.translation = entry.text
                    }
                    merged[merged.count - 1] = updated
                } else {
                    merged.append((
                        startTime: entry.startTime,
                        text: entry.text,
                        translation: nil,
                        inlineWords: entry.inlineWords
                    ))
                }
            }

            var finalLines: [LyricsLine] = []
            var previousEndTime: TimeInterval = 0

            for (idx, item) in merged.enumerated() {
                let nextStart = (idx + 1 < merged.count)
                    ? merged[idx + 1].startTime
                    : max(item.startTime + 4.0, totalDuration)
                let naturalVocalWindow = max(1.4, min(7.5, Double(max(6, item.text.count)) * 0.072))
                let lineEnd = max(item.startTime + 0.4, min(nextStart, item.startTime + naturalVocalWindow))

                let (mainText, bgText, isRightDuet) = extractBackgroundAndDuetHints(from: item.text)

                let words: [LyricsWordSpan]
                if !item.inlineWords.isEmpty {
                    words = finalizeWordEndTimes(item.inlineWords, lineEndTime: min(nextStart, max(lineEnd, item.inlineWords.last?.endTime ?? lineEnd)))
                } else {
                    words = interpolateWordsByCharacterCount(
                        text: mainText,
                        startTime: item.startTime,
                        endTime: lineEnd
                    )
                }

                let gapBefore = item.startTime - previousEndTime
                let hasGap = (idx == 0 && item.startTime >= 4.5) || (idx > 0 && gapBefore >= 5.0)

                finalLines.append(LyricsLine(
                    index: idx,
                    startTime: item.startTime,
                    endTime: lineEnd,
                    text: mainText,
                    translationText: item.translation,
                    backgroundVocalText: bgText,
                    words: words,
                    isBackgroundVocal: false,
                    isRightAlignedDuet: isRightDuet,
                    hasPrecedingInstrumentalGap: hasGap,
                    precedingGapStart: previousEndTime
                ))
                previousEndTime = lineEnd
            }

            return LyricsDocument(
                source: source,
                isTimeSynced: true,
                isWordSynced: foundAnyWordTags,
                isEstimatedTiming: !foundAnyWordTags,
                lines: finalLines
            )
        }

        // Case 2: Unsynced Plain Text Lyrics — build clean lines with character-weighted estimated timing if duration > 0
        guard !plainLines.isEmpty else { return nil }
        let totalChars = max(1, plainLines.reduce(0) { $0 + max(4, $1.count) })
        let usableDuration = max(30.0, totalDuration * 0.92)
        var cursorTime: TimeInterval = min(2.0, totalDuration * 0.03)
        var builtPlain: [LyricsLine] = []

        for (idx, lineText) in plainLines.enumerated() {
            let weight = Double(max(4, lineText.count)) / Double(totalChars)
            let lineDuration = max(1.5, usableDuration * weight)
            let start = cursorTime
            let end = start + lineDuration
            cursorTime = end

            let words = interpolateWordsByCharacterCount(text: lineText, startTime: start, endTime: end)
            builtPlain.append(LyricsLine(
                index: idx,
                startTime: start,
                endTime: end,
                text: lineText,
                translationText: nil,
                backgroundVocalText: nil,
                words: words,
                isBackgroundVocal: false,
                isRightAlignedDuet: false,
                hasPrecedingInstrumentalGap: false,
                precedingGapStart: 0
            ))
        }

        return LyricsDocument(
            source: source,
            isTimeSynced: false,
            isWordSynced: false,
            isEstimatedTiming: true,
            lines: builtPlain
        )
    }

    // MARK: - Helpers

    private static func isHeaderTag(_ line: String) -> Bool {
        let lower = line.lowercased()
        let prefixes = ["[ar:", "[ti:", "[al:", "[au:", "[by:", "[length:", "[re:", "[ve:", "[tool:"]
        return prefixes.contains { lower.hasPrefix($0) }
    }

    private static func extractLeadingTimestamps(from line: String) -> ([TimeInterval], String) {
        var timestamps: [TimeInterval] = []
        var remainder = line[...]

        while remainder.first == "[" {
            guard let closeIdx = remainder.firstIndex(of: "]") else { break }
            let inside = String(remainder[remainder.index(after: remainder.startIndex) ..< closeIdx])
            if let parsed = parseTimestampTag(inside) {
                timestamps.append(parsed)
                remainder = remainder[remainder.index(after: closeIdx)...]
            } else {
                break
            }
        }

        return (timestamps, String(remainder).trimmingCharacters(in: .whitespaces))
    }

    static func parseTimestampTag(_ raw: String) -> TimeInterval? {
        // Supports mm:ss.xx, mm:ss.xxx, mm:ss:xx, hh:mm:ss.xx, or ss.xx
        let normalized = raw.trimmingCharacters(in: .whitespaces)
        let parts = normalized.split(separator: ":")
        if parts.count == 2 {
            guard let mins = Double(parts[0]),
                  let secs = Double(parts[1].replacingOccurrences(of: ",", with: ".")) else {
                return nil
            }
            return mins * 60.0 + secs
        } else if parts.count == 3 {
            guard let first = Double(parts[0]),
                  let second = Double(parts[1]),
                  let third = Double(parts[2]) else {
                return nil
            }
            // Could be hh:mm:ss.xx or mm:ss:xx (centiseconds)
            if parts[2].contains(".") {
                return first * 3600.0 + second * 60.0 + third
            } else {
                return first * 60.0 + second + (third / 100.0)
            }
        } else if parts.count == 1 {
            if let secs = Double(normalized.replacingOccurrences(of: "s", with: "")) {
                return secs
            }
        }
        return nil
    }

    /// Parses Enhanced LRC word tags like `<00:14.20>Hello <00:14.65>world`
    private static func parseEnhancedWords(
        in line: String,
        offsetSeconds: TimeInterval
    ) -> (String, [LyricsWordSpan]) {
        guard line.contains("<") && line.contains(">") else {
            return (line, [])
        }

        var words: [LyricsWordSpan] = []
        var plainBuilder = ""
        var scanner = line[...]

        while let openIdx = scanner.firstIndex(of: "<") {
            let prefixText = String(scanner[..<openIdx])
            if !prefixText.isEmpty {
                plainBuilder += prefixText
                if !words.isEmpty {
                    let trimmedWord = prefixText.trimmingCharacters(in: .whitespaces)
                    if !trimmedWord.isEmpty {
                        words[words.count - 1].text = trimmedWord
                    }
                }
            }

            let afterOpen = scanner[scanner.index(after: openIdx)...]
            guard let closeIdx = afterOpen.firstIndex(of: ">") else {
                plainBuilder += String(scanner[openIdx...])
                break
            }

            let tagContent = String(afterOpen[..<closeIdx])
            scanner = afterOpen[afterOpen.index(after: closeIdx)...]

            if let ts = parseTimestampTag(tagContent) {
                let adjusted = max(0, ts - offsetSeconds)
                words.append(LyricsWordSpan(text: "", startTime: adjusted, endTime: adjusted + 0.25))
            }
        }

        let trailing = String(scanner)
        if !trailing.isEmpty {
            plainBuilder += trailing
            if !words.isEmpty {
                let trimmedWord = trailing.trimmingCharacters(in: .whitespaces)
                if !trimmedWord.isEmpty {
                    words[words.count - 1].text = trimmedWord
                }
            }
        }

        let validWords = words.filter { !$0.text.isEmpty }
        let cleaned = plainBuilder
            .components(separatedBy: .whitespaces)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return (cleaned, validWords)
    }

    private static func finalizeWordEndTimes(
        _ spans: [LyricsWordSpan],
        lineEndTime: TimeInterval
    ) -> [LyricsWordSpan] {
        guard !spans.isEmpty else { return [] }
        var result = spans
        for i in 0 ..< result.count {
            if i + 1 < result.count {
                result[i].endTime = max(result[i].startTime + 0.08, result[i + 1].startTime)
            } else {
                result[i].endTime = max(result[i].startTime + 0.15, lineEndTime)
            }
        }
        return result
    }

    static func interpolateWordsByCharacterCount(
        text: String,
        startTime: TimeInterval,
        endTime: TimeInterval
    ) -> [LyricsWordSpan] {
        let tokens = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !tokens.isEmpty else { return [] }

        let totalDuration = max(0.25, endTime - startTime)
        let totalWeight = max(1, tokens.reduce(0) { $0 + max(1, $1.count) })
        var cursor = startTime
        var spans: [LyricsWordSpan] = []

        for (idx, token) in tokens.enumerated() {
            let weight = Double(max(1, token.count)) / Double(totalWeight)
            let wordDur = totalDuration * weight
            let wordEnd = (idx + 1 == tokens.count) ? endTime : (cursor + wordDur)
            spans.append(LyricsWordSpan(
                text: token,
                startTime: cursor,
                endTime: max(cursor + 0.05, wordEnd)
            ))
            cursor = wordEnd
        }

        return spans
    }

    private static func extractBackgroundAndDuetHints(
        from rawLine: String
    ) -> (mainText: String, bgVocal: String?, isRightDuet: Bool) {
        var working = rawLine.trimmingCharacters(in: .whitespaces)
        var isRightDuet = false

        if working.hasPrefix("v2:") || working.hasPrefix("V2:") || working.hasPrefix("[v2]") {
            isRightDuet = true
            working = working
                .replacingOccurrences(of: "v2:", with: "")
                .replacingOccurrences(of: "V2:", with: "")
                .replacingOccurrences(of: "[v2]", with: "")
                .trimmingCharacters(in: .whitespaces)
        } else if working.hasPrefix("v1:") || working.hasPrefix("V1:") {
            working = String(working.dropFirst(3)).trimmingCharacters(in: .whitespaces)
        }

        // Extract trailing parenthesized background vocal if line has main lyrics before it
        if working.hasSuffix(")"),
           let openParen = working.lastIndex(of: "("),
           openParen > working.startIndex {
            let mainPart = String(working[..<openParen]).trimmingCharacters(in: .whitespaces)
            let bgPart = String(working[openParen...]).trimmingCharacters(in: .whitespaces)
            if !mainPart.isEmpty && bgPart.count >= 3 {
                return (mainPart, bgPart, isRightDuet)
            }
        }

        return (working, nil, isRightDuet)
    }
}
