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

    nonisolated(unsafe) private let memoryCache = NSCache<NSString, UIImage>()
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

    nonisolated func cachedImage(forKey key: String?, fullResolution: Bool = false) -> UIImage? {
        guard let key, !key.isEmpty else { return nil }
        let tier = fullResolution ? "full" : "thumb"
        let memKey = "\(key)_\(tier)" as NSString
        return memoryCache.object(forKey: memKey)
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
        while let nextObject = enumerator.nextObject() {
            guard let fileURL = nextObject as? URL else { continue }
            if let size = try? fileURL.resourceValues(forKeys: [.fileSizeKey]).fileSize {
                total += Int64(size)
            }
        }
        return total
    }

    func clearMemoryCache() {
        memoryCache.removeAllObjects()
        paletteCache.removeAll()
    }

    func clearAllDiskAndMemoryCache() {
        memoryCache.removeAllObjects()
        paletteCache.removeAll()
        let fm = FileManager.default
        try? fm.removeItem(at: cacheDirectory)
        try? fm.createDirectory(at: cacheDirectory, withIntermediateDirectories: true)
    }

    private func fileURL(forKey key: String, sizeTier: String) -> URL {
        cacheDirectory.appendingPathComponent("\(key)_\(sizeTier).jpg")
    }

    nonisolated func cachedThumbnailFileURL(forKey key: String?) -> URL? {
        guard let key, !key.isEmpty else { return nil }
        let url = cacheDirectory.appendingPathComponent("\(key)_thumb.jpg")
        return FileManager.default.fileExists(atPath: url.path) ? url : nil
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
        let width = 20
        let height = 20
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

        var topR: Double = 0, topG: Double = 0, topB: Double = 0, topWeight: Double = 0
        var botR: Double = 0, botG: Double = 0, botB: Double = 0, botWeight: Double = 0
        var deepR: Double = 0.16, deepG: Double = 0.22, deepB: Double = 0.28, deepWeight: Double = 0
        var bestR: Double = 0.24, bestG: Double = 0.34, bestB: Double = 0.42, bestScore: Double = -1

        for y in 0 ..< height {
            for x in 0 ..< width {
                let idx = (y * width + x) * 4
                let r = Double(rawBytes[idx]) / 255.0
                let g = Double(rawBytes[idx + 1]) / 255.0
                let b = Double(rawBytes[idx + 2]) / 255.0

                let maxC = max(r, max(g, b))
                let minC = min(r, min(g, b))
                let delta = maxC - minC
                let sat = maxC > 0.001 ? (delta / maxC) : 0
                let lum = 0.2126 * r + 0.7152 * g + 0.0722 * b

                let midToneFactor = max(0.18, 1.0 - abs(lum - 0.44) * 1.4)
                let chromaWeight = 0.20 + (sat * sat * 4.2 + delta * 1.8) * midToneFactor

                if y < height / 2 {
                    topR += r * chromaWeight
                    topG += g * chromaWeight
                    topB += b * chromaWeight
                    topWeight += chromaWeight
                } else {
                    botR += r * chromaWeight
                    botG += g * chromaWeight
                    botB += b * chromaWeight
                    botWeight += chromaWeight
                }

                // Collect rich darker chromatic tones (like the deep twilight blue in Cruel World)
                if lum > 0.05 && lum < 0.58 && sat > 0.12 {
                    let dw = (0.5 + sat * 3.0) * (1.0 - abs(lum - 0.28))
                    deepR += r * dw
                    deepG += g * dw
                    deepB += b * dw
                    deepWeight += dw
                }

                let vibrancyScore = sat * 1.8 * midToneFactor
                if vibrancyScore > bestScore && lum > 0.08 && lum < 0.88 {
                    bestScore = vibrancyScore
                    bestR = r
                    bestG = g
                    bestB = b
                }
            }
        }

        if topWeight > 0 {
            topR /= topWeight; topG /= topWeight; topB /= topWeight
        }
        if botWeight > 0 {
            botR /= botWeight; botG /= botWeight; botB /= botWeight
        }
        if deepWeight > 0 {
            deepR /= deepWeight; deepG /= deepWeight; deepB /= deepWeight
        } else {
            deepR = (topR + botR) * 0.5
            deepG = (topG + botG) * 0.5
            deepB = (topB + botB) * 0.5
        }

        func tuneColor(
            r: Double,
            g: Double,
            b: Double,
            minSat: Double,
            maxSat: Double,
            satBoost: Double,
            minBri: Double,
            maxBri: Double
        ) -> Color {
            var uiR = CGFloat(r), uiG = CGFloat(g), uiB = CGFloat(b)
            var h: CGFloat = 0, s: CGFloat = 0, br: CGFloat = 0, a: CGFloat = 1
            UIColor(red: uiR, green: uiG, blue: uiB, alpha: 1).getHue(&h, saturation: &s, brightness: &br, alpha: &a)
            let targetS: CGFloat
            if s < 0.05 {
                // Truly monochrome/grayscale cover: keep clean charcoal-slate without muddy brown tint
                targetS = s
            } else {
                targetS = min(CGFloat(maxSat), max(CGFloat(minSat), s * CGFloat(satBoost)))
            }
            let targetB = min(CGFloat(maxBri), max(CGFloat(minBri), br))
            let adjusted = UIColor(hue: h, saturation: targetS, brightness: targetB, alpha: 1)
            adjusted.getRed(&uiR, green: &uiG, blue: &uiB, alpha: &a)
            return Color(red: Double(uiR), green: Double(uiG), blue: Double(uiB))
        }

        let primary = tuneColor(
            r: bestScore > 0.14 ? (bestR * 0.55 + topR * 0.45) : topR,
            g: bestScore > 0.14 ? (bestG * 0.55 + topG * 0.45) : topG,
            b: bestScore > 0.14 ? (bestB * 0.55 + topB * 0.45) : topB,
            minSat: 0.26,
            maxSat: 0.86,
            satBoost: 1.25,
            minBri: 0.34,
            maxBri: 0.62
        )
        let secondary = tuneColor(
            r: botR * 0.65 + deepR * 0.35,
            g: botG * 0.65 + deepG * 0.35,
            b: botB * 0.65 + deepB * 0.35,
            minSat: 0.22,
            maxSat: 0.78,
            satBoost: 1.20,
            minBri: 0.26,
            maxBri: 0.48
        )
        let bgTop = tuneColor(
            r: topR * 0.55 + deepR * 0.45,
            g: topG * 0.55 + deepG * 0.45,
            b: topB * 0.55 + deepB * 0.45,
            minSat: 0.24,
            maxSat: 0.76,
            satBoost: 1.22,
            minBri: 0.22,
            maxBri: 0.38
        )
        let bgBottom = tuneColor(
            r: deepR * 0.70 + botR * 0.30,
            g: deepG * 0.70 + botG * 0.30,
            b: deepB * 0.70 + botB * 0.30,
            minSat: 0.24,
            maxSat: 0.72,
            satBoost: 1.22,
            minBri: 0.16,
            maxBri: 0.28
        )

        return ArtworkPalette(
            primary: primary,
            secondary: secondary,
            backgroundTop: bgTop,
            backgroundBottom: bgBottom
        )
    }
}
