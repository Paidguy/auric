import Foundation

/// Pure-Swift bounds-checked FLAC metadata parser reading STREAMINFO, VORBIS_COMMENT, and PICTURE blocks.
enum FLACParser {
    struct FLACParseResult: Sendable {
        var sampleRate: Int = 44_100
        var channels: Int = 2
        var bitDepth: Int = 16
        var totalSamples: UInt64 = 0
        var duration: Double = 0
        var vorbisComments: [String: [String]] = [:]
        var pictureData: Data?
    }

    static func parse(fileURL: URL) -> FLACParseResult? {
        guard let handle = try? FileHandle(forReadingFrom: fileURL) else {
            return nil
        }
        defer {
            try? handle.close()
        }

        // Read the first 4 bytes to verify "fLaC" (or skip an optional leading ID3v2 tag if present)
        guard let initialHeader = try? handle.read(upToCount: 10), initialHeader.count >= 4 else {
            return nil
        }

        var fileOffset: UInt64 = 0
        if initialHeader.prefix(3) == Data([0x49, 0x44, 0x33]) && initialHeader.count >= 10 {
            // Skip leading ID3v2 header if a tool prepended one to a FLAC file
            let s0 = UInt64(initialHeader[6] & 0x7F)
            let s1 = UInt64(initialHeader[7] & 0x7F)
            let s2 = UInt64(initialHeader[8] & 0x7F)
            let s3 = UInt64(initialHeader[9] & 0x7F)
            let id3Size = (s0 << 21) | (s1 << 14) | (s2 << 7) | s3
            fileOffset = 10 + id3Size
            try? handle.seek(toOffset: fileOffset)
            guard let magicData = try? handle.read(upToCount: 4),
                  magicData == Data([0x66, 0x4C, 0x61, 0x43]) else {
                return nil
            }
            fileOffset += 4
        } else if initialHeader.prefix(4) == Data([0x66, 0x4C, 0x61, 0x43]) {
            fileOffset = 4
            try? handle.seek(toOffset: fileOffset)
        } else {
            return nil
        }

        var result = FLACParseResult()
        var isLastBlock = false
        var blocksRead = 0
        var bestPictureType: UInt32 = UInt32.max

        while !isLastBlock && blocksRead < 64 {
            blocksRead += 1
            guard let blockHeader = try? handle.read(upToCount: 4), blockHeader.count == 4 else {
                break
            }
            let firstByte = blockHeader[blockHeader.startIndex]
            isLastBlock = (firstByte & 0x80) != 0
            let blockType = firstByte & 0x7F
            let b1 = UInt32(blockHeader[blockHeader.startIndex + 1])
            let b2 = UInt32(blockHeader[blockHeader.startIndex + 2])
            let b3 = UInt32(blockHeader[blockHeader.startIndex + 3])
            let blockLength = Int((b1 << 16) | (b2 << 8) | b3)

            // Guard against corrupt huge metadata block lengths (> 24 MB)
            guard blockLength >= 0 && blockLength <= 24 * 1024 * 1024 else {
                break
            }

            switch blockType {
            case 0: // STREAMINFO (34 bytes)
                guard let payload = try? handle.read(upToCount: blockLength), payload.count >= 34 else {
                    break
                }
                parseStreamInfo(payload, into: &result)

            case 4: // VORBIS_COMMENT
                guard let payload = try? handle.read(upToCount: blockLength), payload.count == blockLength else {
                    break
                }
                parseVorbisComments(payload, into: &result.vorbisComments)

            case 6: // PICTURE
                guard let payload = try? handle.read(upToCount: blockLength), payload.count == blockLength else {
                    break
                }
                if let (picType, imgData) = parsePictureBlock(payload) {
                    // Prefer type 3 (Front Cover) or take first valid picture
                    if result.pictureData == nil || (picType == 3 && bestPictureType != 3) {
                        result.pictureData = imgData
                        bestPictureType = picType
                    }
                }

            default:
                // Skip other metadata blocks (PADDING, APPLICATION, SEEKTABLE, CUESHEET)
                fileOffset = (try? handle.offset()) ?? fileOffset
                try? handle.seek(toOffset: fileOffset + UInt64(blockLength))
            }
        }

        return result
    }

    private static func parseStreamInfo(_ data: Data, into result: inout FLACParseResult) {
        // Bytes 10..17 contain sample rate (20 bits), channels-1 (3 bits), bitsPerSample-1 (5 bits), totalSamples (36 bits)
        guard data.count >= 18 else { return }
        let base = data.startIndex
        let b10 = UInt64(data[base + 10])
        let b11 = UInt64(data[base + 11])
        let b12 = UInt64(data[base + 12])
        let b13 = UInt64(data[base + 13])
        let b14 = UInt64(data[base + 14])
        let b15 = UInt64(data[base + 15])
        let b16 = UInt64(data[base + 16])
        let b17 = UInt64(data[base + 17])

        let packed64 = (b10 << 56) | (b11 << 48) | (b12 << 40) | (b13 << 32) |
                       (b14 << 24) | (b15 << 16) | (b16 << 8) | b17

        let sampleRate = Int((packed64 >> 44) & 0xFFFFF)
        let channels = Int(((packed64 >> 41) & 0x07) + 1)
        let bitDepth = Int(((packed64 >> 36) & 0x1F) + 1)
        let totalSamples = packed64 & 0xFFFFFFFFF

        if sampleRate > 0 {
            result.sampleRate = sampleRate
            result.duration = Double(totalSamples) / Double(sampleRate)
        }
        result.channels = max(1, channels)
        result.bitDepth = max(8, bitDepth)
        result.totalSamples = totalSamples
    }

    private static func parseVorbisComments(_ data: Data, into dict: inout [String: [String]]) {
        var reader = SafeBinaryReader(data: data)
        guard let vendorLength = reader.readUInt32LE(),
              vendorLength <= UInt32(reader.remainingBytes),
              reader.skip(Int(vendorLength)),
              let commentCount = reader.readUInt32LE()
        else { return }

        let safeCount = min(Int(commentCount), 512)
        for _ in 0 ..< safeCount {
            guard let len = reader.readUInt32LE(),
                  len <= UInt32(reader.remainingBytes),
                  let entry = reader.readUTF8String(length: Int(len))
            else { break }

            if let eqIndex = entry.firstIndex(of: "=") {
                let rawKey = String(entry[..<eqIndex]).trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                let value = String(entry[entry.index(after: eqIndex)...]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !rawKey.isEmpty && !value.isEmpty {
                    dict[rawKey, default: []].append(value)
                }
            }
        }
    }

    private static func parsePictureBlock(_ data: Data) -> (UInt32, Data)? {
        var reader = SafeBinaryReader(data: data)
        guard let pictureType = reader.readUInt32BE(),
              let mimeLength = reader.readUInt32BE(),
              mimeLength <= UInt32(reader.remainingBytes),
              reader.skip(Int(mimeLength)),
              let descLength = reader.readUInt32BE(),
              descLength <= UInt32(reader.remainingBytes),
              reader.skip(Int(descLength)),
              reader.skip(16), // width, height, color depth, indexed color count
              let dataLength = reader.readUInt32BE(),
              dataLength > 0 && dataLength <= UInt32(reader.remainingBytes),
              let imageData = reader.readBytes(Int(dataLength))
        else {
            return nil
        }
        return (pictureType, imageData)
    }

    // MARK: - Tag Helper

    static func firstTag(_ keys: [String], in comments: [String: [String]]) -> String? {
        for key in keys {
            if let values = comments[key.uppercased()], let first = values.first, !first.isEmpty {
                return first
            }
        }
        return nil
    }

    static func parsePairInt(_ raw: String?) -> (Int?, Int?) {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return (nil, nil)
        }
        let parts = raw.split(separator: "/")
        let first = parts.first.flatMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        let second = parts.count > 1 ? Int(parts[1].trimmingCharacters(in: .whitespaces)) : nil
        return (first, second)
    }

    static func parseYear(_ raw: String?) -> Int? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), raw.count >= 4 else {
            return nil
        }
        let prefix4 = String(raw.prefix(4))
        return Int(prefix4)
    }

    static func parseReplayGainDb(_ raw: String?) -> Double? {
        guard let raw = raw?.lowercased() else { return nil }
        let cleaned = raw
            .replacingOccurrences(of: "db", with: "")
            .replacingOccurrences(of: "+", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return Double(cleaned)
    }
}
