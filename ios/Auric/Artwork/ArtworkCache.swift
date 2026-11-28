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
        let width = 16
        let height = 16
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
        var bestR: Double = 0.85, bestG: Double = 0.18, bestB: Double = 0.32, bestScore: Double = -1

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

                // Prefer rich mid-tone chromatic pixels over near-black or near-white borders
                let midToneFactor = max(0.15, 1.0 - abs(lum - 0.48) * 1.45)
                let weight = 0.25 + (sat * sat * 3.8 + delta * 1.5) * midToneFactor

                if y < height / 2 {
                    topR += r * weight
                    topG += g * weight
                    topB += b * weight
                    topWeight += weight
                } else {
                    botR += r * weight
                    botG += g * weight
                    botB += b * weight
                    botWeight += weight
                }

                let vibrancyScore = sat * 1.6 * midToneFactor
                if vibrancyScore > bestScore && lum > 0.10 && lum < 0.90 {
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

        func normalizeColor(r: Double, g: Double, b: Double, targetLumMin: Double, targetLumMax: Double, satBoost: Double) -> (Double, Double, Double) {
            var uiR = CGFloat(r), uiG = CGFloat(g), uiB = CGFloat(b)
            var h: CGFloat = 0, s: CGFloat = 0, br: CGFloat = 0, a: CGFloat = 1
            UIColor(red: uiR, green: uiG, blue: uiB, alpha: 1).getHue(&h, saturation: &s, brightness: &br, alpha: &a)
            let boostedS = min(0.92, s * CGFloat(satBoost))
            let clampedB = min(CGFloat(targetLumMax), max(CGFloat(targetLumMin), br))
            let adjusted = UIColor(hue: h, saturation: boostedS, brightness: clampedB, alpha: 1)
            adjusted.getRed(&uiR, green: &uiG, blue: &uiB, alpha: &a)
            return (Double(uiR), Double(uiG), Double(uiB))
        }

        let p = normalizeColor(
            r: bestScore > 0.18 ? (bestR * 0.6 + topR * 0.4) : topR,
            g: bestScore > 0.18 ? (bestG * 0.6 + topG * 0.4) : topG,
            b: bestScore > 0.18 ? (bestB * 0.6 + topB * 0.4) : topB,
            targetLumMin: 0.34,
            targetLumMax: 0.68,
            satBoost: 1.24
        )
        let s = normalizeColor(
            r: botR,
            g: botG,
            b: botB,
            targetLumMin: 0.24,
            targetLumMax: 0.54,
            satBoost: 1.18
        )
        let bgT = normalizeColor(
            r: topR,
            g: topG,
            b: topB,
            targetLumMin: 0.20,
            targetLumMax: 0.44,
            satBoost: 1.15
        )
        let bgB = normalizeColor(
            r: botR,
            g: botG,
            b: botB,
            targetLumMin: 0.10,
            targetLumMax: 0.26,
            satBoost: 1.12
        )

        return ArtworkPalette(
            primary: Color(red: p.0, green: p.1, blue: p.2),
            secondary: Color(red: s.0, green: s.1, blue: s.2),
            backgroundTop: Color(red: bgT.0, green: bgT.1, blue: bgT.2),
            backgroundBottom: Color(red: bgB.0, green: bgB.1, blue: bgB.2)
        )
    }
}
