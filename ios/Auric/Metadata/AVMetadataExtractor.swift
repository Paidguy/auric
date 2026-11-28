import AVFoundation
import Foundation

enum MetadataExtractor {
    private static let fallbackCoverFileNames = [
        "cover.jpg", "cover.jpeg", "cover.png",
        "folder.jpg", "folder.jpeg", "folder.png",
        "front.jpg", "front.jpeg", "front.png",
        "album.jpg", "album.png"
    ]

    static func extract(from fileURL: URL, fileSize: Int64) async -> ExtractedMetadata? {
        let ext = fileURL.pathExtension.lowercased()
        guard let supportKind = AudioFileSupportKind.classify(fileExtension: ext) else {
            return nil
        }

        let fallbackTitle = fileURL.deletingPathExtension().lastPathComponent
        let parentFolderName = fileURL.deletingLastPathComponent().lastPathComponent

        switch supportKind {
        case .unsupported(let codec, let reason):
            return ExtractedMetadata(
                title: fallbackTitle,
                artist: "Unknown Artist",
                albumArtist: "Unknown Artist",
                album: parentFolderName.isEmpty ? "Unknown Album" : parentFolderName,
                trackNumber: nil,
                trackTotal: nil,
                discNumber: nil,
                discTotal: nil,
                year: nil,
                genre: nil,
                composer: nil,
                comment: nil,
                isCompilation: false,
                replayGainTrackDb: nil,
                replayGainAlbumDb: nil,
                musicBrainzTrackId: nil,
                musicBrainzAlbumId: nil,
                musicBrainzArtistId: nil,
                duration: 0,
                codec: codec,
                bitDepth: nil,
                sampleRate: 0,
                channels: 2,
                bitrateKbps: nil,
                isLossless: false,
                isSupported: false,
                unsupportedReason: reason,
                embeddedArtworkData: findFolderArtwork(in: fileURL.deletingLastPathComponent()),
                embeddedLyrics: nil
            )

        case .supported(let defaultCodec, let defaultLossless):
            if ext == "flac", let flac = FLACParser.parse(fileURL: fileURL) {
                return buildFromFLAC(
                    flac,
                    fileURL: fileURL,
                    fileSize: fileSize,
                    fallbackTitle: fallbackTitle,
                    parentFolderName: parentFolderName
                )
            }

            return await buildFromAVFoundation(
                fileURL: fileURL,
                fileSize: fileSize,
                defaultCodec: defaultCodec,
                defaultLossless: defaultLossless,
                fallbackTitle: fallbackTitle,
                parentFolderName: parentFolderName
            )
        }
    }

    private static func buildFromFLAC(
        _ flac: FLACParser.FLACParseResult,
        fileURL: URL,
        fileSize: Int64,
        fallbackTitle: String,
        parentFolderName: String
    ) -> ExtractedMetadata {
        let c = flac.vorbisComments
        let title = FLACParser.firstTag(["TITLE"], in: c) ?? fallbackTitle
        let artist = FLACParser.firstTag(["ARTIST", "PERFORMER"], in: c) ?? "Unknown Artist"
        let albumArtist = FLACParser.firstTag(["ALBUMARTIST", "ALBUM ARTIST"], in: c) ?? artist
        let album = FLACParser.firstTag(["ALBUM"], in: c) ?? (parentFolderName.isEmpty ? "Unknown Album" : parentFolderName)

        let (trackNum, trackTotFromPair) = FLACParser.parsePairInt(FLACParser.firstTag(["TRACKNUMBER"], in: c))
        let trackTotal = trackTotFromPair ?? FLACParser.firstTag(["TRACKTOTAL", "TOTALTRACKS"], in: c).flatMap(Int.init)

        let (discNum, discTotFromPair) = FLACParser.parsePairInt(FLACParser.firstTag(["DISCNUMBER"], in: c))
        let discTotal = discTotFromPair ?? FLACParser.firstTag(["DISCTOTAL", "TOTALDISCS"], in: c).flatMap(Int.init)

        let year = FLACParser.parseYear(FLACParser.firstTag(["DATE", "YEAR", "ORIGINALDATE"], in: c))
        let genre = FLACParser.firstTag(["GENRE"], in: c)
        let composer = FLACParser.firstTag(["COMPOSER"], in: c)
        let comment = FLACParser.firstTag(["COMMENT", "DESCRIPTION"], in: c)
        let compilationRaw = FLACParser.firstTag(["COMPILATION"], in: c)?.lowercased()
        let isCompilation = compilationRaw == "1" || compilationRaw == "true"

        let rgTrack = FLACParser.parseReplayGainDb(FLACParser.firstTag(["REPLAYGAIN_TRACK_GAIN"], in: c))
        let rgAlbum = FLACParser.parseReplayGainDb(FLACParser.firstTag(["REPLAYGAIN_ALBUM_GAIN"], in: c))

        let mbTrack = FLACParser.firstTag(["MUSICBRAINZ_TRACKID", "MUSICBRAINZ_RELEASETRACKID"], in: c)
        let mbAlbum = FLACParser.firstTag(["MUSICBRAINZ_ALBUMID"], in: c)
        let mbArtist = FLACParser.firstTag(["MUSICBRAINZ_ARTISTID"], in: c)

        let lyrics = FLACParser.firstTag(["LYRICS", "UNSYNCEDLYRICS"], in: c)
        let artworkData = flac.pictureData ?? findFolderArtwork(in: fileURL.deletingLastPathComponent())

        let bitrateKbps: Int? = flac.duration > 0 ? Int((Double(fileSize) * 8.0) / flac.duration / 1000.0) : nil

        return ExtractedMetadata(
            title: title,
            artist: artist,
            albumArtist: albumArtist,
            album: album,
            trackNumber: trackNum,
            trackTotal: trackTotal,
            discNumber: discNum ?? 1,
            discTotal: discTotal ?? 1,
            year: year,
            genre: genre,
            composer: composer,
            comment: comment,
            isCompilation: isCompilation,
            replayGainTrackDb: rgTrack,
            replayGainAlbumDb: rgAlbum,
            musicBrainzTrackId: mbTrack,
            musicBrainzAlbumId: mbAlbum,
            musicBrainzArtistId: mbArtist,
            duration: flac.duration,
            codec: "FLAC",
            bitDepth: flac.bitDepth,
            sampleRate: flac.sampleRate,
            channels: flac.channels,
            bitrateKbps: bitrateKbps,
            isLossless: true,
            isSupported: true,
            unsupportedReason: nil,
            embeddedArtworkData: artworkData,
            embeddedLyrics: lyrics
        )
    }

    private static func buildFromAVFoundation(
        fileURL: URL,
        fileSize: Int64,
        defaultCodec: String,
        defaultLossless: Bool,
        fallbackTitle: String,
        parentFolderName: String
    ) async -> ExtractedMetadata {
        let asset = AVURLAsset(url: fileURL)

        var title = fallbackTitle
        var artist = "Unknown Artist"
        var albumArtist: String?
        var album = parentFolderName.isEmpty ? "Unknown Album" : parentFolderName
        var trackNumber: Int?
        var trackTotal: Int?
        var discNumber: Int?
        var discTotal: Int?
        var year: Int?
        var genre: String?
        var composer: String?
        var comment: String?
        var isCompilation = false
        var embeddedArt: Data?
        var embeddedLyrics: String?
        var rgTrack: Double?
        var rgAlbum: Double?

        // Read audio format via AVAudioFile first for accurate sample rate, channels, bit depth, and duration
        var sampleRate = 44_100
        var channels = 2
        var bitDepth: Int? = defaultLossless ? 16 : nil
        var duration: Double = 0
        var resolvedCodec = defaultCodec
        var resolvedLossless = defaultLossless
        var isSupported = true
        var unsupportedReason: String?

        do {
            let audioFile = try AVAudioFile(forReading: fileURL)
            let fileFormat = audioFile.fileFormat
            let streamDesc = fileFormat.streamDescription.pointee
            sampleRate = Int(fileFormat.sampleRate.rounded())
            channels = Int(fileFormat.channelCount)
            if sampleRate > 0 {
                duration = Double(audioFile.length) / Double(sampleRate)
            }
            if streamDesc.mBitsPerChannel > 0 {
                bitDepth = Int(streamDesc.mBitsPerChannel)
            } else if let settingsDepth = fileFormat.settings[AVLinearPCMBitDepthKey] as? Int {
                bitDepth = settingsDepth
            }

            switch streamDesc.mFormatID {
            case kAudioFormatFLAC:
                resolvedCodec = "FLAC"
                resolvedLossless = true
            case kAudioFormatAppleLossless:
                resolvedCodec = "ALAC"
                resolvedLossless = true
                if bitDepth == nil {
                    switch streamDesc.mFormatFlags {
                    case 1: bitDepth = 16
                    case 2: bitDepth = 20
                    case 3: bitDepth = 24
                    case 4: bitDepth = 32
                    default: bitDepth = 16
                    }
                }
            case kAudioFormatLinearPCM:
                resolvedCodec = fileURL.pathExtension.uppercased()
                resolvedLossless = true
            case kAudioFormatMPEGLayer3:
                resolvedCodec = "MP3"
                resolvedLossless = false
                bitDepth = nil
            case kAudioFormatMPEG4AAC, kAudioFormatMPEG4AAC_HE, kAudioFormatMPEG4AAC_HE_V2:
                resolvedCodec = "AAC"
                resolvedLossless = false
                bitDepth = nil
            default:
                break
            }
        } catch {
            isSupported = false
            unsupportedReason = "Cannot decode audio stream"
        }

        // Parse AVAsset metadata items safely
        if let formats = try? await asset.load(.availableMetadataFormats) {
            for format in formats {
                guard let items = try? await asset.loadMetadata(for: format) else { continue }
                for item in items {
                    let commonKey = item.commonKey?.rawValue
                    let identifier = item.identifier?.rawValue ?? ""
                    let keyString = (item.key as? String)?.uppercased() ?? ""
                    let strVal = try? await item.load(.stringValue)

                    if commonKey == AVMetadataKey.commonKeyTitle.rawValue {
                        if let v = strVal, !v.isEmpty { title = v }
                    } else if commonKey == AVMetadataKey.commonKeyArtist.rawValue {
                        if let v = strVal, !v.isEmpty { artist = v }
                    } else if commonKey == AVMetadataKey.commonKeyAlbumName.rawValue {
                        if let v = strVal, !v.isEmpty { album = v }
                    } else if commonKey == AVMetadataKey.commonKeyType.rawValue {
                        if let v = strVal, !v.isEmpty { genre = v }
                    } else if commonKey == AVMetadataKey.commonKeyCreator.rawValue {
                        if let v = strVal, !v.isEmpty { composer = v }
                    } else if commonKey == AVMetadataKey.commonKeyCreationDate.rawValue {
                        if let y = FLACParser.parseYear(strVal) { year = y }
                    } else if commonKey == AVMetadataKey.commonKeyArtwork.rawValue && embeddedArt == nil {
                        if let dataVal = try? await item.load(.dataValue), !dataVal.isEmpty {
                            embeddedArt = dataVal
                        }
                    }

                    // Format-specific tags (ID3v2 + iTunes M4A)
                    if identifier.contains("TPE2") || identifier.contains("aART") || keyString == "TPE2" || keyString == "AART" {
                        if let v = strVal, !v.isEmpty { albumArtist = v }
                    } else if identifier.contains("TRCK") || keyString == "TRCK" {
                        let (tNum, tTot) = FLACParser.parsePairInt(strVal)
                        if let tNum { trackNumber = tNum }
                        if let tTot { trackTotal = tTot }
                    } else if identifier.contains("trkn") || keyString == "TRKN" {
                        if let dataVal = try? await item.load(.dataValue), dataVal.count >= 6 {
                            let tNum = (Int(dataVal[2]) << 8) | Int(dataVal[3])
                            let tTot = (Int(dataVal[4]) << 8) | Int(dataVal[5])
                            if tNum > 0 { trackNumber = tNum }
                            if tTot > 0 { trackTotal = tTot }
                        } else if let strVal {
                            let (tNum, tTot) = FLACParser.parsePairInt(strVal)
                            if let tNum { trackNumber = tNum }
                            if let tTot { trackTotal = tTot }
                        }
                    } else if identifier.contains("TPOS") || keyString == "TPOS" {
                        let (dNum, dTot) = FLACParser.parsePairInt(strVal)
                        if let dNum { discNumber = dNum }
                        if let dTot { discTotal = dTot }
                    } else if identifier.contains("disk") || keyString == "DISK" {
                        if let dataVal = try? await item.load(.dataValue), dataVal.count >= 6 {
                            let dNum = (Int(dataVal[2]) << 8) | Int(dataVal[3])
                            let dTot = (Int(dataVal[4]) << 8) | Int(dataVal[5])
                            if dNum > 0 { discNumber = dNum }
                            if dTot > 0 { discTotal = dTot }
                        }
                    } else if identifier.contains("USLT") || identifier.contains("SYLT") || identifier.contains("lyr") || keyString == "USLT" {
                        if let v = strVal, !v.isEmpty { embeddedLyrics = v }
                    } else if identifier.contains("COMM") || identifier.contains("cmt") || keyString == "COMM" {
                        if let v = strVal, !v.isEmpty { comment = v }
                    } else if identifier.contains("TCMP") || identifier.contains("cpil") {
                        if let v = strVal {
                            isCompilation = (v == "1" || v.lowercased() == "true")
                        } else if let n = try? await item.load(.numberValue) {
                            isCompilation = n.boolValue
                        }
                    } else if identifier.contains("TXXX") {
                        if let v = strVal {
                            let upper = v.uppercased()
                            if upper.contains("REPLAYGAIN_TRACK_GAIN") {
                                rgTrack = FLACParser.parseReplayGainDb(v.components(separatedBy: "=").last)
                            } else if upper.contains("REPLAYGAIN_ALBUM_GAIN") {
                                rgAlbum = FLACParser.parseReplayGainDb(v.components(separatedBy: "=").last)
                            }
                        }
                    }
                }
            }
        }

        if embeddedLyrics == nil, let assetLyrics = try? await asset.load(.lyrics), !assetLyrics.isEmpty {
            embeddedLyrics = assetLyrics
        }

        if embeddedArt == nil {
            embeddedArt = findFolderArtwork(in: fileURL.deletingLastPathComponent())
        }

        let bitrateKbps: Int? = duration > 0 ? Int((Double(fileSize) * 8.0) / duration / 1000.0) : nil

        return ExtractedMetadata(
            title: title,
            artist: artist,
            albumArtist: albumArtist ?? artist,
            album: album,
            trackNumber: trackNumber,
            trackTotal: trackTotal,
            discNumber: discNumber ?? 1,
            discTotal: discTotal ?? 1,
            year: year,
            genre: genre,
            composer: composer,
            comment: comment,
            isCompilation: isCompilation,
            replayGainTrackDb: rgTrack,
            replayGainAlbumDb: rgAlbum,
            musicBrainzTrackId: nil,
            musicBrainzAlbumId: nil,
            musicBrainzArtistId: nil,
            duration: duration,
            codec: resolvedCodec,
            bitDepth: bitDepth,
            sampleRate: sampleRate,
            channels: channels,
            bitrateKbps: bitrateKbps,
            isLossless: resolvedLossless,
            isSupported: isSupported,
            unsupportedReason: unsupportedReason,
            embeddedArtworkData: embeddedArt,
            embeddedLyrics: embeddedLyrics
        )
    }

    static func findFolderArtwork(in directoryURL: URL) -> Data? {
        let fm = FileManager.default
        for name in fallbackCoverFileNames {
            let candidate = directoryURL.appendingPathComponent(name)
            if fm.fileExists(atPath: candidate.path),
               let data = try? Data(contentsOf: candidate, options: .mappedIfSafe),
               !data.isEmpty {
                return data
            }
        }
        return nil
    }
}
