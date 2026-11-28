import Foundation

/// Parses and exports standard M3U / Extended M3U8 playlists against the local Auric track library.
enum M3UPlaylistCodec {
    static func exportM3U8(playlistName: String, tracks: [EffectiveTrack]) -> String {
        var lines: [String] = [
            "#EXTM3U",
            "#PLAYLIST:\(playlistName)"
        ]
        for track in tracks {
            let durationSec = Int(track.duration.rounded())
            lines.append("#EXTINF:\(durationSec),\(track.artist) - \(track.title)")
            lines.append(track.raw.relativePath)
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func parseM3U(content: String, availableTracks: [EffectiveTrack]) -> (name: String?, matchedTrackIds: [Int64]) {
        var playlistTitle: String?
        var matchedIds: [Int64] = []

        let byRelativePath = Dictionary(
            availableTracks.map { ($0.raw.relativePath.lowercased(), $0.id) },
            uniquingKeysWith: { first, _ in first }
        )
        let byFileName = Dictionary(
            availableTracks.map { ($0.raw.fileName.lowercased(), $0.id) },
            uniquingKeysWith: { first, _ in first }
        )

        let rawLines = content.components(separatedBy: .newlines)
        for rawLine in rawLines {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }

            if trimmed.uppercased().hasPrefix("#PLAYLIST:") {
                let name = String(trimmed.dropFirst("#PLAYLIST:".count)).trimmingCharacters(in: .whitespaces)
                if !name.isEmpty { playlistTitle = name }
                continue
            }
            if trimmed.hasPrefix("#") {
                continue
            }

            let normalized = trimmed.replacingOccurrences(of: "\\", with: "/")
            let lowerRel = normalized.lowercased()
            let lowerFileName = (normalized as NSString).lastPathComponent.lowercased()

            if let exactId = byRelativePath[lowerRel] {
                matchedIds.append(exactId)
            } else if let nameId = byFileName[lowerFileName] {
                matchedIds.append(nameId)
            }
        }

        return (playlistTitle, matchedIds)
    }
}
