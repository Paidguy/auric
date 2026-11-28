import Foundation

/// Pure-Swift Apple Music-style TTML XML parser supporting `<p begin end ttm:agent>` and `<span begin end ttm:role="x-bg" | "x-translation">`.
final class TTMLParser: NSObject, XMLParserDelegate {
    private var lines: [LyricsLine] = []
    private var primaryAgentId: String?
    private var foundWordSpans = false

    // Current <p> state
    private var insideP = false
    private var currentPBegin: TimeInterval = 0
    private var currentPEnd: TimeInterval = 0
    private var currentPAgent: String?
    private var currentPTextBuffer = ""
    private var currentTranslationBuffer = ""
    private var currentBgVocalBuffer = ""
    private var currentWords: [LyricsWordSpan] = []

    // Current <span> state
    private struct SpanContext {
        var begin: TimeInterval?
        var end: TimeInterval?
        var role: String?
        var textBuffer: String = ""
    }
    private var spanStack: [SpanContext] = []

    static func parse(
        data: Data,
        source: LyricsSourceKind,
        totalDuration: TimeInterval
    ) -> LyricsDocument? {
        let delegate = TTMLParser()
        let xmlParser = XMLParser(data: data)
        xmlParser.delegate = delegate
        xmlParser.shouldProcessNamespaces = false
        xmlParser.shouldReportNamespacePrefixes = false

        guard xmlParser.parse(), !delegate.lines.isEmpty else {
            return nil
        }

        var sortedLines = delegate.lines.sorted { $0.startTime < $1.startTime }
        var previousEnd: TimeInterval = 0

        for idx in 0 ..< sortedLines.count {
            sortedLines[idx].index = idx
            if sortedLines[idx].endTime <= sortedLines[idx].startTime {
                let nextStart = (idx + 1 < sortedLines.count)
                    ? sortedLines[idx + 1].startTime
                    : max(sortedLines[idx].startTime + 4.0, totalDuration)
                sortedLines[idx].endTime = max(sortedLines[idx].startTime + 0.5, min(nextStart, sortedLines[idx].startTime + 10.0))
            }

            if sortedLines[idx].words.isEmpty {
                sortedLines[idx].words = LRCParser.interpolateWordsByCharacterCount(
                    text: sortedLines[idx].text,
                    startTime: sortedLines[idx].startTime,
                    endTime: sortedLines[idx].endTime
                )
            }

            let gap = sortedLines[idx].startTime - previousEnd
            sortedLines[idx].hasPrecedingInstrumentalGap = (idx == 0 && sortedLines[idx].startTime >= 5.0) || (idx > 0 && gap >= 5.5)
            sortedLines[idx].precedingGapStart = previousEnd
            previousEnd = sortedLines[idx].endTime
        }

        return LyricsDocument(
            source: source,
            isTimeSynced: true,
            isWordSynced: true,
            isEstimatedTiming: !delegate.foundWordSpans,
            lines: sortedLines
        )
    }

    // MARK: - XMLParserDelegate

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let localName = elementName.components(separatedBy: ":").last?.lowercased() ?? elementName.lowercased()

        if localName == "p" {
            insideP = true
            currentPBegin = Self.parseTimeAttribute(attributeDict["begin"]) ?? 0
            currentPEnd = Self.parseTimeAttribute(attributeDict["end"]) ?? 0
            currentPAgent = attributeDict["ttm:agent"] ?? attributeDict["agent"]
            if let agent = currentPAgent, primaryAgentId == nil {
                primaryAgentId = agent
            }
            currentPTextBuffer = ""
            currentTranslationBuffer = ""
            currentBgVocalBuffer = ""
            currentWords = []
            spanStack.removeAll()
        } else if localName == "span" && insideP {
            let begin = Self.parseTimeAttribute(attributeDict["begin"])
            let end = Self.parseTimeAttribute(attributeDict["end"])
            let role = attributeDict["ttm:role"] ?? attributeDict["role"]
            spanStack.append(SpanContext(begin: begin, end: end, role: role, textBuffer: ""))
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        guard insideP else { return }
        if !spanStack.isEmpty {
            spanStack[spanStack.count - 1].textBuffer += string
        } else {
            currentPTextBuffer += string
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let localName = elementName.components(separatedBy: ":").last?.lowercased() ?? elementName.lowercased()

        if localName == "span" && insideP, let finishedSpan = spanStack.popLast() {
            let activeRole = finishedSpan.role ?? spanStack.last?.role
            let cleanedText = finishedSpan.textBuffer.trimmingCharacters(in: .whitespacesAndNewlines)

            if activeRole == "x-bg" {
                if !cleanedText.isEmpty {
                    if !currentBgVocalBuffer.isEmpty { currentBgVocalBuffer += " " }
                    currentBgVocalBuffer += cleanedText
                }
            } else if activeRole == "x-translation" || activeRole == "x-roman" {
                if !cleanedText.isEmpty {
                    if !currentTranslationBuffer.isEmpty { currentTranslationBuffer += " " }
                    currentTranslationBuffer += cleanedText
                }
            } else {
                // Primary vocal span
                if !spanStack.isEmpty {
                    spanStack[spanStack.count - 1].textBuffer += finishedSpan.textBuffer
                } else {
                    currentPTextBuffer += finishedSpan.textBuffer
                    if !currentPTextBuffer.hasSuffix(" ") {
                        currentPTextBuffer += " "
                    }
                }

                if let b = finishedSpan.begin, !cleanedText.isEmpty {
                    foundWordSpans = true
                    let e = finishedSpan.end ?? (b + 0.28)
                    currentWords.append(LyricsWordSpan(
                        text: cleanedText,
                        startTime: b,
                        endTime: max(b + 0.05, e)
                    ))
                }
            }
        } else if localName == "p" && insideP {
            insideP = false
            let mainText = currentPTextBuffer
                .components(separatedBy: .whitespacesAndNewlines)
                .filter { !$0.isEmpty }
                .joined(separator: " ")
            let bgText = currentBgVocalBuffer.trimmingCharacters(in: .whitespacesAndNewlines)
            let transText = currentTranslationBuffer.trimmingCharacters(in: .whitespacesAndNewlines)

            guard !mainText.isEmpty || !bgText.isEmpty else { return }

            let isRightDuet: Bool
            if let agent = currentPAgent, let primary = primaryAgentId {
                isRightDuet = (agent != primary)
            } else {
                isRightDuet = false
            }

            let resolvedMain = mainText.isEmpty ? bgText : mainText
            let resolvedBg = mainText.isEmpty ? nil : (bgText.isEmpty ? nil : bgText)

            lines.append(LyricsLine(
                index: lines.count,
                startTime: currentPBegin,
                endTime: currentPEnd,
                text: resolvedMain,
                translationText: transText.isEmpty ? nil : transText,
                backgroundVocalText: resolvedBg,
                words: currentWords,
                isBackgroundVocal: mainText.isEmpty && !bgText.isEmpty,
                isRightAlignedDuet: isRightDuet
            ))
        }
    }

    private static func parseTimeAttribute(_ raw: String?) -> TimeInterval? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        if raw.hasSuffix("ms"), let ms = Double(raw.dropLast(2)) {
            return ms / 1000.0
        }
        if raw.hasSuffix("s"), let s = Double(raw.dropLast(1)) {
            return s
        }
        return LRCParser.parseTimestampTag(raw)
    }
}
