#if KYRO_CORRUPT_STREAM_HOST_TESTS
@main
enum CorruptStreamNoticeHostChecks {
    static func main() {
        checkThresholdRejectsOnePacket()
        checkThreeSecondsOfDamageNotifiesOnce()
        checkShortBurstDoesNotNotify()
        checkLivePausedFrozenAndUnmeasuredDoNotNotify()
        checkNewLoadCanNotifyAgain()
        print("Corrupt stream notice checks passed")
    }

    private static func sample(
        rate: Double?,
        playing: Bool = true,
        playhead: Double,
        live: Bool = false
    ) -> CorruptStreamNoticeDetector.Sample {
        .init(damageEventsPerSecond: rate, isPlaying: playing, playheadSeconds: playhead, isLive: live)
    }

    /// The first sample only seeds the playhead. `advancing` later samples are one second apart.
    private static func feed(
        _ detector: inout CorruptStreamNoticeDetector,
        rates: [Double?],
        playing: Bool = true,
        live: Bool = false,
        advancing: Bool = true
    ) -> [Bool] {
        var notices: [Bool] = []
        for (index, rate) in rates.enumerated() {
            let playhead = advancing ? Double(index) : 10
            notices.append(detector.observe(sample(
                rate: rate, playing: playing, playhead: playhead, live: live)))
        }
        return notices
    }

    private static func checkThresholdRejectsOnePacket() {
        precondition(CorruptStreamNoticeDetector.eventsPerSecondThreshold >= 3)
        precondition(CorruptStreamNoticeDetector.consecutiveSamplesRequired >= 3)
        var detector = CorruptStreamNoticeDetector()
        let notices = feed(&detector, rates: Array(repeating: 1, count: 8))
        precondition(notices.allSatisfy { $0 == false }, "one event per second must not notify")
        precondition(detector.didNotice == false)
    }

    private static func checkThreeSecondsOfDamageNotifiesOnce() {
        var detector = CorruptStreamNoticeDetector()
        let high = CorruptStreamNoticeDetector.eventsPerSecondThreshold
        // Seed, then three advancing high samples. Only the last notifies.
        let notices = feed(&detector, rates: [high, high, high, high])
        precondition(notices == [false, false, false, true], "notice on the third advancing high sample, got \(notices)")
        let again = feed(&detector, rates: [high, high, high, high])
        precondition(again.allSatisfy { $0 == false }, "a load notifies once")
        precondition(detector.didNotice)
    }

    private static func checkShortBurstDoesNotNotify() {
        var detector = CorruptStreamNoticeDetector()
        let high = CorruptStreamNoticeDetector.eventsPerSecondThreshold
        let notices = feed(&detector, rates: [high, high, 0, high, high, 0, high])
        precondition(notices.allSatisfy { $0 == false }, "a broken streak must not notify")
        precondition(detector.consecutiveHighSamples == 1)
    }

    private static func checkLivePausedFrozenAndUnmeasuredDoNotNotify() {
        let high = CorruptStreamNoticeDetector.eventsPerSecondThreshold
        var live = CorruptStreamNoticeDetector()
        precondition(feed(&live, rates: Array(repeating: high, count: 6), live: true).allSatisfy { $0 == false })
        var paused = CorruptStreamNoticeDetector()
        precondition(feed(&paused, rates: Array(repeating: high, count: 6), playing: false).allSatisfy { $0 == false })
        var frozen = CorruptStreamNoticeDetector()
        precondition(feed(&frozen, rates: Array(repeating: high, count: 6), advancing: false).allSatisfy { $0 == false })
        var unmeasured = CorruptStreamNoticeDetector()
        precondition(feed(&unmeasured, rates: Array(repeating: nil, count: 6)).allSatisfy { $0 == false })
        var below = CorruptStreamNoticeDetector()
        precondition(feed(&below, rates: Array(repeating: high - 0.01, count: 6)).allSatisfy { $0 == false })
    }

    private static func checkNewLoadCanNotifyAgain() {
        var gate = CorruptStreamNoticeGate<Int>()
        let high = CorruptStreamNoticeDetector.eventsPerSecondThreshold
        func play(_ epoch: Int?, count: Int) -> Bool {
            var fired = false
            for index in 0..<count {
                fired = gate.observe(
                    epoch: epoch,
                    sample: .init(damageEventsPerSecond: high, isPlaying: true, playheadSeconds: Double(index), isLive: false)
                ) || fired
            }
            return fired
        }
        precondition(play(1, count: 5), "first load notifies")
        precondition(play(1, count: 5) == false, "same load stays quiet")
        precondition(play(nil, count: 5) == false, "no load does not notify")
        precondition(gate.detector.didNotice == false, "clearing the load resets the latch")
        precondition(play(2, count: 5), "the next load can notify")
    }
}
#endif
