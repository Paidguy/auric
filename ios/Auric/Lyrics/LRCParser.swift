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
                let naturalVocalWindow = estimateNaturalVocalWindow(for: item.text)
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
                isWordSynced: true,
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

    /// Parses Enhanced LRC word tags like `<00:14.20>Hello <00:14.65>world` or mid-line `[00:14.20]Hello [00:14.65]world`
    private static func parseEnhancedWords(
        in line: String,
        offsetSeconds: TimeInterval
    ) -> (String, [LyricsWordSpan]) {
        // Normalize any inline mid-line [mm:ss.xx] tags into <mm:ss.xx> so both formats parse identically
        var workingLine = line
        if workingLine.contains("[") && workingLine.contains("]") {
            let pattern = #"\[(\d{1,2}:\d{2}(?:[.:,]\d{1,3})?)\]"#
            if let regex = try? NSRegularExpression(pattern: pattern) {
                let nsRange = NSRange(workingLine.startIndex..<workingLine.endIndex, in: workingLine)
                workingLine = regex.stringByReplacingMatches(in: workingLine, options: [], range: nsRange, withTemplate: "<$1>")
            }
        }

        guard workingLine.contains("<") && workingLine.contains(">") else {
            return (line, [])
        }

        var words: [LyricsWordSpan] = []
        var plainBuilder = ""
        var scanner = workingLine[...]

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

        // Expand any multi-word tagged chunk (e.g. `<00:12.00>in the <00:12.80>dark`) into individual word spans
        let validChunks = words.filter { !$0.text.isEmpty }
        var expandedWords: [LyricsWordSpan] = []
        for (idx, chunk) in validChunks.enumerated() {
            let nextStart = (idx + 1 < validChunks.count) ? validChunks[idx + 1].startTime : (chunk.startTime + 0.65)
            let subTokens = chunk.text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            if subTokens.count <= 1 {
                expandedWords.append(LyricsWordSpan(
                    text: chunk.text,
                    startTime: chunk.startTime,
                    endTime: max(chunk.startTime + 0.08, nextStart)
                ))
            } else {
                let subSpans = interpolateWordsByCharacterCount(
                    text: chunk.text,
                    startTime: chunk.startTime,
                    endTime: max(chunk.startTime + 0.15, nextStart)
                )
                expandedWords.append(contentsOf: subSpans)
            }
        }

        let cleaned = plainBuilder
            .components(separatedBy: .whitespaces)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
        return (cleaned, expandedWords)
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

    private static let fastFunctionWords: Set<String> = [
        "a", "an", "the", "to", "in", "on", "of", "at", "by", "for", "and", "or",
        "but", "is", "it", "as", "be", "so", "if", "my", "me", "we", "up", "im", "i'm"
    ]

    private static func estimateSyllableCount(for word: String) -> Int {
        let lower = word.lowercased().filter { $0.isLetter }
        guard !lower.isEmpty else { return 1 }
        if lower.count <= 3 { return 1 }

        let vowels: Set<Character> = ["a", "e", "i", "o", "u", "y"]
        var count = 0
        var prevWasVowel = false

        for ch in lower {
            let isVowel = vowels.contains(ch)
            if isVowel && !prevWasVowel {
                count += 1
            }
            prevWasVowel = isVowel
        }

        // Silent trailing 'e'
        if lower.hasSuffix("e") && !lower.hasSuffix("le") && count > 1 {
            count -= 1
        }
        return max(1, count)
    }

    private static func estimateNaturalVocalWindow(for text: String) -> TimeInterval {
        let tokens = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !tokens.isEmpty else { return 2.0 }
        var totalSyllables = 0
        var punctuationPause: TimeInterval = 0
        for token in tokens {
            totalSyllables += estimateSyllableCount(for: token)
            if token.hasSuffix(",") || token.hasSuffix(";") || token.hasSuffix("—") {
                punctuationPause += 0.22
            } else if token.hasSuffix(".") || token.hasSuffix("!") || token.hasSuffix("?") {
                punctuationPause += 0.28
            }
        }
        // Average sung syllable is ~0.27s plus a held final note (~0.55s)
        let estimated = Double(max(2, totalSyllables)) * 0.27 + punctuationPause + 0.58
        return max(1.35, min(7.2, estimated))
    }

    /// Phonetic syllable-, function-word-, and punctuation-aware vocal cadence interpolator.
    static func interpolateWordsByCharacterCount(
        text: String,
        startTime: TimeInterval,
        endTime: TimeInterval
    ) -> [LyricsWordSpan] {
        let tokens = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !tokens.isEmpty else { return [] }

        let availableWindow = max(0.28, endTime - startTime)
        // Reserve a brief tail breath if the line window is roomy so the final word finishes crisply on the vocal phrase
        let activeSingSpan = availableWindow > 2.4 ? min(availableWindow * 0.93, availableWindow - 0.14) : availableWindow

        struct WordMetric {
            let token: String
            let vocalWeight: Double
            let pauseAfter: Double
        }

        var metrics: [WordMetric] = []
        metrics.reserveCapacity(tokens.count)

        for (idx, token) in tokens.enumerated() {
            let cleanedAlpha = token.lowercased().filter { $0.isLetter || $0 == "'" }
            let syllables = Double(estimateSyllableCount(for: cleanedAlpha))
            let charFactor = Double(max(1, min(11, cleanedAlpha.count))) * 0.14

            var weight = syllables * 0.72 + charFactor
            if fastFunctionWords.contains(cleanedAlpha) {
                weight *= 0.62
            }
            // Sustained vowel / melisma hint (e.g., "oooh", "yeahhh", "all", "love", "night")
            if cleanedAlpha.count >= 4 && (cleanedAlpha.contains("oo") || cleanedAlpha.contains("ea") || cleanedAlpha.contains("ai") || cleanedAlpha.contains("ou") || cleanedAlpha.contains("igh")) {
                weight *= 1.14
            }
            // Phrase-final words in vocals are held longer
            if idx + 1 == tokens.count {
                weight *= 1.32
            } else if token.hasSuffix(",") || token.hasSuffix(";") || token.hasSuffix("—") {
                weight *= 1.16
            }

            var pauseWeight = 0.0
            if idx + 1 < tokens.count {
                if token.hasSuffix(",") || token.hasSuffix(";") || token.hasSuffix(":") || token.hasSuffix("—") {
                    pauseWeight = 0.36
                } else if token.hasSuffix(".") || token.hasSuffix("!") || token.hasSuffix("?") {
                    pauseWeight = 0.48
                } else if token.hasSuffix(")") || token.hasSuffix("\"") {
                    pauseWeight = 0.22
                }
            }

            metrics.append(WordMetric(token: token, vocalWeight: max(0.25, weight), pauseAfter: pauseWeight))
        }

        let totalUnits = max(0.1, metrics.reduce(0.0) { $0 + $1.vocalWeight + $1.pauseAfter })
        var cursor = startTime
        var spans: [LyricsWordSpan] = []
        spans.reserveCapacity(tokens.count)

        for (idx, metric) in metrics.enumerated() {
            let wordDur = activeSingSpan * (metric.vocalWeight / totalUnits)
            let pauseDur = activeSingSpan * (metric.pauseAfter / totalUnits)
            let wordEnd = (idx + 1 == metrics.count)
                ? (startTime + activeSingSpan)
                : min(endTime, cursor + wordDur)

            spans.append(LyricsWordSpan(
                text: metric.token,
                startTime: cursor,
                endTime: max(cursor + 0.05, wordEnd)
            ))
            cursor = min(endTime, wordEnd + pauseDur)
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
