import Foundation

enum Formatters {
    static func formatDuration(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite && seconds >= 0 else { return "0:00" }
        let totalSeconds = Int(seconds.rounded(.down))
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let secs = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, secs)
        } else {
            return String(format: "%d:%02d", minutes, secs)
        }
    }

    static func formatRemainingDuration(_ elapsed: TimeInterval, total: TimeInterval) -> String {
        let remaining = max(0, total - elapsed)
        return "-" + formatDuration(remaining)
    }

    static func formatSampleRate(_ hz: Int) -> String {
        guard hz > 0 else { return "Unknown Rate" }
        let khz = Double(hz) / 1000.0
        if hz % 1000 == 0 {
            return String(format: "%.0f kHz", khz)
        } else {
            return String(format: "%.1f kHz", khz)
        }
    }

    static func formatSampleRateDouble(_ hz: Double) -> String {
        return formatSampleRate(Int(hz.rounded()))
    }

    static func formatBitrate(_ kbps: Int?) -> String {
        guard let kbps, kbps > 0 else { return "" }
        return "\(kbps) kbps"
    }

    static func formatFileSize(_ bytes: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.allowedUnits = [.useKB, .useMB, .useGB]
        formatter.countStyle = .file
        return formatter.string(fromByteCount: bytes)
    }

    static func qualityBadgeText(
        codec: String,
        bitDepth: Int?,
        sampleRate: Int,
        isLossless: Bool
    ) -> String {
        let rateText = formatSampleRate(sampleRate)
        if isLossless {
            let depth = bitDepth ?? 16
            let tier = (depth > 16 || sampleRate > 48_000) ? "Hi-Res Lossless" : "Lossless"
            return "\(tier) \(depth)-bit/\(rateText)"
        } else {
            return "\(codec.uppercased()) \(rateText)"
        }
    }

    static func canonicalSortName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let lower = trimmed.lowercased()
        if lower.hasPrefix("the ") && trimmed.count > 4 {
            let remainder = trimmed.dropFirst(4).trimmingCharacters(in: .whitespaces)
            return "\(remainder), The"
        }
        if lower.hasPrefix("a ") && trimmed.count > 2 {
            let remainder = trimmed.dropFirst(2).trimmingCharacters(in: .whitespaces)
            return "\(remainder), A"
        }
        return trimmed
    }

    static func indexLetter(for sortName: String) -> String {
        let trimmed = sortName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return "#" }
        let upper = String(first).uppercased()
        if upper.rangeOfCharacter(from: CharacterSet.uppercaseLetters) != nil {
            return upper
        }
        return "#"
    }
}
