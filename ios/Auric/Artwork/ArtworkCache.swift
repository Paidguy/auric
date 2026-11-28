import CryptoKit
import Foundation
import ImageIO
import SwiftUI
import UIKit

struct ArtworkPalette: Sendable, Equatable {
    var primary: Color
    var secondary: Color
    var backgroundTop: Color
    var backgroundBottom: Color

    static let defaultAuric = ArtworkPalette(
        primary: Color(red: 0.98, green: 0.18, blue: 0.33),
        secondary: Color(red: 0.55, green: 0.14, blue: 0.42),
        backgroundTop: Color(red: 0.22, green: 0.06, blue: 0.12),
        backgroundBottom: Color(red: 0.05, green: 0.04, blue: 0.07)
    )
}

actor ArtworkCache {
    static let shared = ArtworkCache()

    private let memoryCache = NSCache<NSString, UIImage>()
    private var paletteCache: [String: ArtworkPalette] = [:]
    private let cacheDirectory: URL

    init() {
        memoryCache.countLimit = 250
        let fm = FileManager.default
        let baseDir = (try? fm.url(
            for: .cachesDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )) ?? fm.temporaryDirectory
        let dir = baseDir.appendingPathComponent("AuricArtworkCache", isDirectory: true)
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        self.cacheDirectory = dir
    }

    /// Stores raw image data using a SHA256 content key, saving both full-size (max 1200px) and thumbnail (320px) JPEGs via ImageIO.
    func storeArtworkData(_ data: Data) -> String? {
        guard !data.isEmpty else { return nil }
        let digest = SHA256.hash(data: data)
        let key = digest.prefix(16).map { String(format: "%02x", $0) }.joined()

        let thumbURL = fileURL(forKey: key, sizeTier: "thumb")
        let fullURL = fileURL(forKey: key, sizeTier: "full")

        if !FileManager.default.fileExists(atPath: thumbURL.path) {
            if let thumbImage = Self.downsampleImage(data: data, maxPixelSize: 320),
               let jpeg = thumbImage.jpegData(compressionQuality: 0.84) {
                try? jpeg.write(to: thumbURL, options: .atomic)
                memoryCache.setObject(thumbImage, forKey: "\(key)_thumb" as NSString)
            }
        }

        if !FileManager.default.fileExists(atPath: fullURL.path) {
            if let fullImage = Self.downsampleImage(data: data, maxPixelSize: 1200),
               let jpeg = fullImage.jpegData(compressionQuality: 0.90) {
                try? jpeg.write(to: fullURL, options: .atomic)
            }
        }

        return key
    }

    func image(forKey key: String?, fullResolution: Bool = false) -> UIImage? {
        guard let key, !key.isEmpty else { return nil }
        let tier = fullResolution ? "full" : "thumb"
        let memKey = "\(key)_\(tier)" as NSString

        if let cached = memoryCache.object(forKey: memKey) {
            return cached
        }

        let url = fileURL(forKey: key, sizeTier: tier)
        guard let data = try? Data(contentsOf: url),
              let image = UIImage(data: data) else {
            return nil
        }

        memoryCache.setObject(image, forKey: memKey)
        return image
    }

    func palette(forKey key: String?) -> ArtworkPalette {
        guard let key, !key.isEmpty else { return .defaultAuric }
        if let existing = paletteCache[key] {
            return existing
        }
        guard let img = image(forKey: key, fullResolution: false) else {
            return .defaultAuric
        }
        let extracted = Self.extractPalette(from: img)
        paletteCache[key] = extracted
        return extracted
    }

    func cacheSizeBytes() -> Int64 {
        let fm = FileManager.default
        guard let enumerator = fm.enumerator(at: cacheDirectory, includingPropertiesForKeys: [.fileSizeKey]) else {
            return 0
        }
        var total: Int64 = 0
        for case let fileURL as URL in enumerator {
            if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                total += Int64(size)
            }
        }
        return total
    }

    func clearMemoryCache() {
        memoryCache.removeAllObjects()
    }

    private func fileURL(forKey key: String, sizeTier: String) -> URL {
        cacheDirectory.appendingPathComponent("\(key)_\(sizeTier).jpg")
    }

    nonisolated static func downsampleImage(data: Data, maxPixelSize: Int) -> UIImage? {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary) else {
            return nil
        }
        let downsampleOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, downsampleOptions as CFDictionary) else {
            return nil
        }
        return UIImage(cgImage: cgImage)
    }

    nonisolated static func extractPalette(from image: UIImage) -> ArtworkPalette {
        guard let cgImage = image.cgImage else { return .defaultAuric }
        let width = 8
        let height = 8
        var rawBytes = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let context = CGContext(
            data: &rawBytes,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else {
            return .defaultAuric
        }
        context.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))

        var rTop: Double = 0, gTop: Double = 0, bTop: Double = 0
        var rBot: Double = 0, gBot: Double = 0, bBot: Double = 0
        let halfPixels = Double(width * (height / 2))

        for y in 0 ..< height {
            for x in 0 ..< width {
                let idx = (y * width + x) * 4
                let r = Double(rawBytes[idx]) / 255.0
                let g = Double(rawBytes[idx + 1]) / 255.0
                let b = Double(rawBytes[idx + 2]) / 255.0
                if y < height / 2 {
                    rTop += r; gTop += g; bTop += b
                } else {
                    rBot += r; gBot += g; bBot += b
                }
            }
        }

        rTop /= halfPixels; gTop /= halfPixels; bTop /= halfPixels
        rBot /= halfPixels; gBot /= halfPixels; bBot /= halfPixels

        let primary = Color(
            red: min(1.0, max(0.30, rTop * 1.25)),
            green: min(1.0, max(0.22, gTop * 1.25)),
            blue: min(1.0, max(0.30, bTop * 1.25))
        )
        let secondary = Color(
            red: min(1.0, max(0.20, rBot * 1.15)),
            green: min(1.0, max(0.18, gBot * 1.15)),
            blue: min(1.0, max(0.25, bBot * 1.15))
        )
        let bgTop = Color(red: rTop * 0.45, green: gTop * 0.45, blue: bTop * 0.45)
        let bgBottom = Color(red: rBot * 0.18, green: gBot * 0.18, blue: bBot * 0.22)

        return ArtworkPalette(
            primary: primary,
            secondary: secondary,
            backgroundTop: bgTop,
            backgroundBottom: bgBottom
        )
    }
}
