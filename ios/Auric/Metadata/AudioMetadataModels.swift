import Foundation

enum AudioFileSupportKind: Sendable {
    case supported(codec: String, isLossless: Bool)
    case unsupported(codec: String, reason: String)

    static func classify(fileExtension ext: String) -> AudioFileSupportKind? {
        switch ext.lowercased() {
        case "flac":
            return .supported(codec: "FLAC", isLossless: true)
        case "m4a", "alac":
            return .supported(codec: "ALAC/AAC", isLossless: true)
        case "wav", "wave":
            return .supported(codec: "WAV", isLossless: true)
        case "aif", "aiff", "aifc":
            return .supported(codec: "AIFF", isLossless: true)
        case "mp3":
            return .supported(codec: "MP3", isLossless: false)
        case "aac":
            return .supported(codec: "AAC", isLossless: false)
        case "caf":
            return .supported(codec: "CAF", isLossless: true)
        case "dsf", "dff":
            return .unsupported(codec: "DSD", reason: "Unsupported format (DSD requires external decoder)")
        case "ape":
            return .unsupported(codec: "APE", reason: "Unsupported format (Monkey's Audio)")
        case "wv":
            return .unsupported(codec: "WavPack", reason: "Unsupported format (WavPack)")
        case "ogg", "oga":
            return .unsupported(codec: "Ogg Vorbis", reason: "Unsupported format (Ogg Vorbis)")
        case "opus":
            return .unsupported(codec: "Opus", reason: "Unsupported format (Opus)")
        default:
            return nil
        }
    }
}

struct ExtractedMetadata: Sendable {
    var title: String
    var artist: String
    var albumArtist: String
    var album: String
    var trackNumber: Int?
    var trackTotal: Int?
    var discNumber: Int?
    var discTotal: Int?
    var year: Int?
    var genre: String?
    var composer: String?
    var comment: String?
    var isCompilation: Bool

    var replayGainTrackDb: Double?
    var replayGainAlbumDb: Double?
    var musicBrainzTrackId: String?
    var musicBrainzAlbumId: String?
    var musicBrainzArtistId: String?

    var duration: Double
    var codec: String
    var bitDepth: Int?
    var sampleRate: Int
    var channels: Int
    var bitrateKbps: Int?
    var isLossless: Bool
    var isSupported: Bool
    var unsupportedReason: String?

    var embeddedArtworkData: Data?
    var embeddedLyrics: String?

    var isHiRes: Bool {
        isLossless && ((bitDepth ?? 16) > 16 || sampleRate > 48_000)
    }
}
