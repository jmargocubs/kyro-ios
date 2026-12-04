#if KYRO_ROOMS_PERFORMANCE_HOST_TESTS
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Checks for the final Rooms performance pass. Runs on the Mac without a simulator.
@main
struct KyroRoomsPerformanceHostChecks {
    private static var count = 0

    static func main() {
        covers()
        homeCatchUp()
        print("Kyro Rooms performance: \(count) checks passed")
    }

    private static func check(_ value: Bool, _ name: String) {
        count += 1
        guard value else { print("FAILED: \(name)"); exit(1) }
    }

    // MARK: Cover artwork

    private static func covers() {
        let cover = image(width: 3_000, height: 3_000)
        let smaller = CoverArtworkReducer.reduced(cover)
        check(smaller.map { $0.count * 2 < cover.count } == true, "an oversized cover gets a smaller copy")
        let size = smaller.flatMap(pixelSize)
        check(size?.0 == CoverArtworkReducer.maxPixelSize && size?.1 == CoverArtworkReducer.maxPixelSize,
              "the copy keeps the player's full resolution")
        check(smaller.flatMap(CoverArtworkReducer.reduced) == nil, "a copy is never reduced again")
        check(CoverArtworkReducer.reduced(image(width: 3_000, height: 3_000, unusedAlpha: true)) != nil,
              "an alpha channel that hides nothing does not keep the original")
        check(CoverArtworkReducer.reduced(image(width: 3_000, height: 3_000, hole: true)) == nil,
              "real transparency is kept")
        check(CoverArtworkReducer.reduced(image(width: 3_840, height: 2_160)) == nil, "backdrops are kept")
        check(CoverArtworkReducer.reduced(image(width: 1_400, height: 1_400)) == nil, "covers already small enough are kept")
        check(CoverArtworkReducer.reduced(Data(count: 2_000_000)) == nil, "data that is not a picture is kept")
        check(CoverArtworkReducer.isCover(width: 3_000, height: 2_950) && !CoverArtworkReducer.isCover(width: 2_000, height: 3_000),
              "nearly square counts; a poster does not")
    }

    /// A noisy PNG, so its size is like a real cover's.
    private static func image(width: Int, height: Int, unusedAlpha: Bool = false, hole: Bool = false) -> Data {
        let alpha: CGImageAlphaInfo = unusedAlpha || hole ? .premultipliedLast : .noneSkipLast
        let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: alpha.rawValue)!
        let pixels = context.data!.assumingMemoryBound(to: UInt8.self)
        var noise: UInt32 = 7
        for y in 0..<height {
            for x in 0..<width {
                noise = noise &* 1_664_525 &+ 1_013_904_223
                let at = y * context.bytesPerRow + x * 4
                let clear = hole && x < width / 4 && y < height / 4
                pixels[at] = clear ? 0 : UInt8(truncatingIfNeeded: x * 255 / width) &+ UInt8(noise >> 29)
                pixels[at + 1] = clear ? 0 : UInt8(y * 255 / height)
                pixels[at + 2] = clear ? 0 : 90
                pixels[at + 3] = clear ? 0 : 255
            }
        }
        let data = NSMutableData()
        let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        CGImageDestinationFinalize(destination)
        return data as Data
    }

    private static func pixelSize(_ data: Data) -> (Int, Int)? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else { return nil }
        return (image.width, image.height)
    }

    // MARK: Home

    private static func homeCatchUp() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        func delay(age: TimeInterval?, changed: TimeInterval? = nil, current: Bool = true) -> TimeInterval? {
            HomeCatchUpPolicy.delay(rowsRequestedAt: age.map { now.addingTimeInterval(-$0) },
                                    changedAt: changed.map { now.addingTimeInterval(-$0) } ?? .distantPast,
                                    hasCurrentRows: current, now: now)
        }
        check(delay(age: 10) == 50, "recent rows are checked when they are a minute old")
        check(delay(age: 60) == nil && delay(age: 900) == nil, "older rows are checked at once")
        check(delay(age: nil) == nil, "rows restored from disk are checked at once")
        check(delay(age: 10, changed: 5) == nil, "a change since the rows were loaded is never held back")
        check(delay(age: 10, changed: 15) == 50, "a change the rows already include is not repeated")
        check(delay(age: 10, current: false) == nil, "another profile's or dropped rows are replaced at once")
        check(delay(age: -30) == nil, "a clock that moved back does not hold Home")
    }
}
#endif
