import Foundation

/// Timing for one switch between destinations, in either interface, so a device journal can show
/// how long the screen stood still. Times are seconds from one monotonic clock.
struct KyroSwitchTrace: Equatable, Sendable {
    /// Frames this far apart are visible as a hitch.
    static let hitchThreshold = 0.034

    private(set) var startedAt: Double
    private(set) var lastFrameAt: Double
    private(set) var firstFrame: Double?
    private(set) var longestGap = 0.0
    private(set) var hitches = 0
    private(set) var frames = 0

    init(at time: Double) {
        startedAt = time
        lastFrameAt = time
    }

    mutating func frame(at time: Double) {
        let gap = max(0, time - lastFrameAt)
        lastFrameAt = time
        frames += 1
        if firstFrame == nil { firstFrame = gap }
        longestGap = max(longestGap, gap)
        if gap > Self.hitchThreshold { hitches += 1 }
    }

    var journalState: String {
        func ms(_ seconds: Double) -> Int { Int((seconds * 1000).rounded()) }
        return "first_frame_ms=\(ms(firstFrame ?? 0)) max_gap_ms=\(ms(longestGap)) hitches=\(hitches) frames=\(frames)"
    }
}

#if os(iOS)
import QuartzCore

/// Watches the second after a switch and writes one journal line. It runs only then, and stops
/// after a bounded number of lines per launch.
@MainActor
enum KyroSwitchRecorder {
    private static let window = 1.0
    private static var remaining = 80
    private static var clock: KyroSidebarFrameClock?
    private static var trace: KyroSwitchTrace?
    private static var seen: Set<String> = []

    static func began(_ destination: String) {
        guard remaining > 0 else { return }
        remaining -= 1
        clock?.finish()
        let layout = KyroRoomsStore.isActive ? "rooms" : "standard"
        let isFirst = seen.insert(destination).inserted
        let cpu = Self.mainThreadCPU()
        trace = KyroSwitchTrace(at: CACurrentMediaTime())
        clock = KyroSidebarFrameClock { time in
            guard var current = trace else { return }
            current.frame(at: time)
            trace = current
            guard time - current.startedAt >= window else { return }
            clock?.finish()
            clock = nil
            trace = nil
            KyroLifecycleJournal.record("switch", destination, "layout=\(layout) first=\(isFirst) \(current.journalState) "
                + "main_cpu_ms=\(Int((Self.mainThreadCPU() - cpu) * 1000)) memory_mb=\(Self.memoryFootprint() / 1_048_576)")
        }
    }

    /// What iOS counts against the app's memory limit, in bytes.
    private static func memoryFootprint() -> UInt64 {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return result == KERN_SUCCESS ? info.phys_footprint : 0
    }

    /// Processor time the main thread has used, in seconds.
    private static func mainThreadCPU() -> Double {
        var time = timespec()
        clock_gettime(CLOCK_THREAD_CPUTIME_ID, &time)
        return Double(time.tv_sec) + Double(time.tv_nsec) / 1_000_000_000
    }
}
#endif
