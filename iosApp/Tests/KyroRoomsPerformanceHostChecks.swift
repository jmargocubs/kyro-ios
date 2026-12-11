#if KYRO_ROOMS_PERFORMANCE_HOST_TESTS
import CoreGraphics
import Darwin
import Foundation
import ImageIO
import UniformTypeIdentifiers
import os

/// Checks for the final Rooms performance pass. Runs on the Mac without a simulator.
@main
struct KyroRoomsPerformanceHostChecks {
    private static var count = 0

    static func main() {
        if CommandLine.arguments.contains("--hydration") {
            let result = try! KyroSnapshotHydrationHostFixture.run()
            report("Fresh snapshot JSON hydration (warm OS cache)", result.cold)
            report("Already hydrated model lookups", result.warm)
            print("\(result.files) snapshots, \(result.cards) synthetic cards, \(result.bytes) encoded bytes")
            return
        }
        if CommandLine.arguments.contains("--resource-baseline") || CommandLine.arguments.contains("--resource-after") {
            artworkResourceSoak(legacyMode: CommandLine.arguments.contains("--resource-baseline"))
            return
        }
        covers()
        artworkHistory()
        homeCatchUp()
        print("Kyro Rooms performance: \(count) checks passed")
    }

    private static func check(_ value: Bool, _ name: String) {
        count += 1
        guard value else { print("FAILED: \(name)"); exit(1) }
    }

    // MARK: Cover artwork

    // Batch 05 baseline: mirrors the original delegate's key-only history under the same lock.
    private final class LegacyArtworkHistory {
        private let lock = NSLock()
        private var seen = Set<String>()
        private var waiting = 0

        func claim(_ id: String) -> Bool {
            lock.withLock {
                guard waiting < 3, seen.insert(id).inserted else { return false }
                waiting += 1
                return true
            }
        }

        func finish() { lock.withLock { waiting -= 1 } }
        var retained: Int { lock.withLock { seen.count } }
    }

    private static func artworkResourceSoak(legacyMode: Bool) {
        let legacy = LegacyArtworkHistory()
        let history = CoverArtworkReductionHistory()
        let claim: (String) -> Bool = legacyMode ? legacy.claim : history.claim
        let finish: (String) -> Void = legacyMode ? { _ in legacy.finish() } : history.finish
        let startRSS = rssMiB()
        var peakRSS = startRSS
        var generation: [Double] = []
        var repeatHits = 0
        for lap in 0..<120 {
            // Mixed stable and re-signed source IDs; no actual URI, credential or network request.
            let keys = (0..<400).map { "fixture-\(lap)-\($0)-" + String(repeating: "a", count: 180) }
            let started = DispatchTime.now().uptimeNanoseconds
            for id in keys {
                if claim(id) { finish(id) }
                if !claim(id) { repeatHits += 1 } else { finish(id) }
            }
            generation.append(Double(DispatchTime.now().uptimeNanoseconds - started) / 1_000_000)
            if lap.isMultiple(of: 10) || lap == 119 { peakRSS = max(peakRSS, rssMiB()) }
        }
        check(repeatHits == 48_000, "recent repeated keys remain deduplicated")
        report("Artwork bookkeeping, lap of 400 distinct + 400 repeats", generation)
        let retained = legacyMode ? legacy.retained : history.retainedCount
        check(retained == (legacyMode ? 48_000 : 4_096), "expected history size after 48,000 distinct entries")
        print("Retained IDs \(retained); process RSS MiB start/peak/end \(startRSS)/\(peakRSS)/\(rssMiB())")

        let source = image(width: 3_000, height: 3_000)
        guard let reduced = CoverArtworkReducer.reduced(source) else { fatalError("image not reduced") }
        func thumbnail(_ data: Data) -> CGImage? {
            guard let input = CGImageSourceCreateWithData(data as CFData, [kCGImageSourceShouldCache: false] as CFDictionary) else { return nil }
            return CGImageSourceCreateThumbnailAtIndex(input, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceShouldCacheImmediately: true,
                kCGImageSourceThumbnailMaxPixelSize: 480
            ] as CFDictionary)
        }
        for (name, bytes) in [("Original", source), ("Already reduced", reduced)] {
            var times: [Double] = []
            for i in 0..<32 {
                let start = DispatchTime.now().uptimeNanoseconds
                autoreleasepool { precondition(thumbnail(bytes)?.width == 480) }
                if i >= 2 { times.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000) }
            }
            report("\(name) → 480 px thumbnail (decode only)", times)
        }
        print("Encoded bytes original/reduced \(source.count)/\(reduced.count); no Nuke cache or view involved")
    }

    private static func artworkHistory() {
        let history = CoverArtworkReductionHistory(historyLimit: 2, pendingLimit: 2)
        check(history.claim("slow") && !history.claim("slow"), "in-flight reduction cannot be duplicated")
        check(history.claim("first") && !history.claim("ready-later"), "waiting bytes remain bounded")
        history.finish("first")
        check(!history.claim("first") && history.claim("ready-later"), "completed ID dedups; a rejected ID can retry")
        history.finish("ready-later")
        check(history.claim("third"), "new ID admitted as a slot frees")
        history.finish("third")
        check(!history.claim("slow") && !history.claim("third") && history.claim("first"),
              "eviction retried only the oldest completed ID, not the in-flight or newest ID")
        history.finish("first")
        history.finish("slow")
        history.finish("unknown")
        check(history.retainedCount == 2, "history wraps without exceeding the bound")

        let parallel = CoverArtworkReductionHistory()
        let counter = OSAllocatedUnfairLock(initialState: 0)
        DispatchQueue.concurrentPerform(iterations: 64) { _ in
            if parallel.claim("same") { counter.withLock { $0 += 1 } }
        }
        check(counter.withLock { $0 } == 1, "concurrent consumers claimed one artwork job")
        parallel.finish("same")
        check(!parallel.claim("same"), "concurrent completion keeps the dedup record")
    }

    private static func report(_ name: String, _ timings: [Double]) {
        let ordered = timings.sorted()
        func p(_ q: Double) -> Double { ordered[Int(ceil(Double(ordered.count) * q)) - 1] }
        print(String(format: "%@ n=%d p50=%.3f p95=%.3f p99=%.3f ms", name, ordered.count, p(0.5), p(0.95), p(0.99)))
    }

    private static func rssMiB() -> Double {
        var info = mach_task_basic_info()
        var size = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(size)) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &size)
            }
        }
        precondition(result == KERN_SUCCESS)
        return Double(info.resident_size) / 1_048_576
    }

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
