import Foundation

/// Bounds-checked binary reader that never traps on truncated or malformed files.
struct SafeBinaryReader {
    let data: Data
    private(set) var offset: Int = 0

    init(data: Data) {
        self.data = data
    }

    var remainingBytes: Int {
        max(0, data.count - offset)
    }

    var isAtEnd: Bool {
        offset >= data.count
    }

    mutating func seek(to newOffset: Int) -> Bool {
        guard newOffset >= 0 && newOffset <= data.count else { return false }
        offset = newOffset
        return true
    }

    mutating func skip(_ count: Int) -> Bool {
        guard count >= 0 && offset + count <= data.count else { return false }
        offset += count
        return true
    }

    mutating func readBytes(_ count: Int) -> Data? {
        guard count >= 0 && offset + count <= data.count else { return nil }
        let start = data.startIndex + offset
        let slice = data[start ..< (start + count)]
        offset += count
        return Data(slice)
    }

    mutating func readUInt8() -> UInt8? {
        guard offset + 1 <= data.count else { return nil }
        let byte = data[data.startIndex + offset]
        offset += 1
        return byte
    }

    mutating func readUInt16BE() -> UInt16? {
        guard let b0 = readUInt8(), let b1 = readUInt8() else { return nil }
        return (UInt16(b0) << 8) | UInt16(b1)
    }

    mutating func readUInt24BE() -> UInt32? {
        guard let b0 = readUInt8(), let b1 = readUInt8(), let b2 = readUInt8() else { return nil }
        return (UInt32(b0) << 16) | (UInt32(b1) << 8) | UInt32(b2)
    }

    mutating func readUInt32BE() -> UInt32? {
        guard
            let b0 = readUInt8(),
            let b1 = readUInt8(),
            let b2 = readUInt8(),
            let b3 = readUInt8()
        else { return nil }
        return (UInt32(b0) << 24) | (UInt32(b1) << 16) | (UInt32(b2) << 8) | UInt32(b3)
    }

    mutating func readUInt32LE() -> UInt32? {
        guard
            let b0 = readUInt8(),
            let b1 = readUInt8(),
            let b2 = readUInt8(),
            let b3 = readUInt8()
        else { return nil }
        return UInt32(b0) | (UInt32(b1) << 8) | (UInt32(b2) << 16) | (UInt32(b3) << 24)
    }

    mutating func readUTF8String(length: Int) -> String? {
        guard let raw = readBytes(length) else { return nil }
        return String(data: raw, encoding: .utf8) ?? String(data: raw, encoding: .isoLatin1)
    }
}
