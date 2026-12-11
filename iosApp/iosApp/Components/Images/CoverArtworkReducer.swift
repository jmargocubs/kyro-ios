import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Bounds the disk-compaction bookkeeping across long browsing sessions, including
/// unreducible images. In-flight IDs cannot be evicted or queued twice.
final class CoverArtworkReductionHistory: @unchecked Sendable {
    private let historyLimit: Int
    private let pendingLimit: Int
    private let lock = NSLock()
    private var pending = Set<String>()
    private var completed = Set<String>()
    private var ring: [String] = []
    private var next = 0

    init(historyLimit: Int = 4_096, pendingLimit: Int = 3) {
        precondition(historyLimit > 0 && pendingLimit > 0)
        self.historyLimit = historyLimit
        self.pendingLimit = pendingLimit
    }

    func claim(_ id: String) -> Bool {
        lock.withLock {
            guard pending.count < pendingLimit, !completed.contains(id) else { return false }
            return pending.insert(id).inserted
        }
    }

    func finish(_ id: String) {
        lock.withLock {
            guard pending.remove(id) != nil else { return }
            if ring.count == historyLimit {
                completed.remove(ring[next])
                ring[next] = id
                next = (next + 1 == historyLimit) ? 0 : next + 1
            } else {
                ring.append(id)
            }
            completed.insert(id)
        }
    }

    #if KYRO_ROOMS_PERFORMANCE_HOST_TESTS
    var retainedCount: Int { lock.withLock { completed.count + pending.count } }
    #endif
}

/// Podcast feeds publish cover art at 3000 × 3000 pixels, up to 15 MB per episode, and their hosts
/// ignore requests for a smaller one. Every thumbnail then decodes the whole picture again: about
/// 200 ms for a PNG, against 7 ms from a copy no larger than the app ever draws.
///
/// This makes that copy. It leaves everything else alone: artwork that is not square (backdrops,
/// posters, logos), small files, animations and pictures with transparency.
enum CoverArtworkReducer {
    /// Covers the full-screen player on the largest iPhone and the Lock Screen at full quality.
    static let maxPixelSize = 1_400
    static let minimumBytes = 600_000
    /// Below this the decode is already cheap.
    private static let minimumPixelSize = 1_800
    private static let quality = 0.9

    /// The smaller copy, or nil when `data` should stay as it is.
    static func reduced(_ data: Data) -> Data? {
        guard data.count >= minimumBytes,
              let source = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary),
              CGImageSourceGetCount(source) == 1,
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int,
              isCover(width: width, height: height),
              let image = thumbnail(source, maxPixelSize: maxPixelSize),
              isOpaque(image) else { return nil }
        let output = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(output, UTType.jpeg.identifier as CFString, 1, nil)
        else { return nil }
        CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
        guard CGImageDestinationFinalize(destination), output.length < data.count / 2 else { return nil }
        return output as Data
    }

    static func isCover(width: Int, height: Int) -> Bool {
        min(width, height) >= minimumPixelSize && abs(width - height) * 50 <= max(width, height)
    }

    private static func thumbnail(_ source: CGImageSource, maxPixelSize: Int) -> CGImage? {
        CGImageSourceCreateThumbnailAtIndex(source, 0, [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ] as CFDictionary)
    }

    /// Many covers are saved with an alpha channel they do not use. A JPEG would turn real
    /// transparency black, so the alpha is checked on a small copy.
    private static func isOpaque(_ image: CGImage) -> Bool {
        switch image.alphaInfo {
        case .none, .noneSkipFirst, .noneSkipLast: return true
        default: break
        }
        let side = 64
        var alpha = [UInt8](repeating: 0, count: side * side)
        let drawn = alpha.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8,
                                          bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(),
                                          bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return false }
            context.interpolationQuality = .medium
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        return drawn && alpha.allSatisfy { $0 >= 254 }
    }
}
