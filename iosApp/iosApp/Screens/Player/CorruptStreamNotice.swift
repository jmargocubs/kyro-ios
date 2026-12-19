import Foundation

/// One-time notice when a VOD file keeps playing through concealed damage.
///
/// Decoders drop bad packets and the clock keeps moving, so the session never
/// reaches an error. This watches the engine's damage rate instead. It does
/// not decide how the notice is shown.
struct CorruptStreamNoticeDetector: Equatable {
    /// At least three damage events in one second. One rejected audio packet
    /// is a normal live-TV glitch and must not qualify; a seek or a single
    /// broken frame can drop one or two packets in a second. Three in the
    /// same second is already a run.
    static let eventsPerSecondThreshold = 3.0
    /// That rate has to hold for three consecutive samples. The telemetry
    /// cadence is about 1 Hz, so this is about three seconds of damage while
    /// the clock is moving. A short burst ends the streak before a notice.
    static let consecutiveSamplesRequired = 3
    /// A sample whose playhead moved less than this is not advancing. It is
    /// about one 24 fps frame, the same scale as a frozen-clock epsilon, so
    /// jitter on a stall does not count and ordinary playback does.
    static let minimumPlayheadAdvanceSeconds = 0.05

    static let title = "This file looks damaged"
    static let message = "Playback may glitch or drift out of sync. Consider requesting a replacement."

    struct Sample: Equatable {
        var damageEventsPerSecond: Double?
        var isPlaying: Bool
        var playheadSeconds: Double
        var isLive: Bool
    }

    private(set) var consecutiveHighSamples = 0
    private(set) var didNotice = false
    private var lastPlayhead: Double?

    mutating func reset() {
        consecutiveHighSamples = 0
        didNotice = false
        lastPlayhead = nil
    }

    /// True once, on the sample that completes a sustained run.
    mutating func observe(_ sample: Sample) -> Bool {
        let advanced = playheadAdvanced(sample.playheadSeconds)
        guard !didNotice else { return false }
        let highRate = sample.damageEventsPerSecond.map { $0 >= Self.eventsPerSecondThreshold } ?? false
        let sustained = !sample.isLive && sample.isPlaying && advanced && highRate
        consecutiveHighSamples = sustained ? consecutiveHighSamples + 1 : 0
        guard consecutiveHighSamples >= Self.consecutiveSamplesRequired else { return false }
        didNotice = true
        return true
    }

    private mutating func playheadAdvanced(_ seconds: Double) -> Bool {
        let previous = lastPlayhead
        if seconds.isFinite { lastPlayhead = seconds }
        guard seconds.isFinite, let previous, previous.isFinite else { return false }
        return seconds > previous + Self.minimumPlayheadAdvanceSeconds
    }
}

/// Resets the detector when the load changes, and ignores samples with no load.
struct CorruptStreamNoticeGate<Epoch: Equatable>: Equatable {
    private(set) var detector = CorruptStreamNoticeDetector()
    private var epoch: Epoch?

    mutating func observe(epoch: Epoch?, sample: CorruptStreamNoticeDetector.Sample) -> Bool {
        if self.epoch != epoch {
            self.epoch = epoch
            detector.reset()
        }
        guard epoch != nil else { return false }
        return detector.observe(sample)
    }
}
