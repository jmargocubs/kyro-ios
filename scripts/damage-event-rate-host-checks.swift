#if KYRO_DAMAGE_RATE_HOST_TESTS
@main
enum DamageEventRateHostChecks {
    static func main() {
        typealias Counters = DamageEventRate.Counters
        precondition(DamageEventRate.perSecond(current: Counters(), previous: Counters(), elapsedSeconds: 1) == nil)

        let seeded = Counters(softwareVideoPacketsDropped: 400, corruptedFrames: 80)
        precondition(DamageEventRate.perSecond(current: seeded, previous: Counters(), elapsedSeconds: 1) == 0)

        let previous = Counters(softwareVideoPacketsDropped: 10, audioBridgeDamageEvents: 1, corruptedFrames: 4)
        let current = Counters(softwareVideoPacketsDropped: 12, audioBridgeDamageEvents: 4, corruptedFrames: 6)
        precondition(DamageEventRate.perSecond(current: current, previous: previous, elapsedSeconds: 2) == 3.5)

        let resetFrom = Counters(softwareVideoPacketsDropped: 5_000, audioBridgeDamageEvents: 90, corruptedFrames: 40)
        let resetTo = Counters(softwareVideoPacketsDropped: 0, audioBridgeDamageEvents: 90, corruptedFrames: 3)
        precondition(DamageEventRate.perSecond(current: resetTo, previous: resetFrom, elapsedSeconds: 1) == 0)

        let after = Counters(softwareVideoPacketsDropped: 4, audioBridgeDamageEvents: 3)
        let baseline = Counters(softwareVideoPacketsDropped: 0, audioBridgeDamageEvents: 2)
        precondition(DamageEventRate.perSecond(current: after, previous: baseline, elapsedSeconds: 1) == 5)

        let quiet = Counters(audioBridgeDamageEvents: 4)
        precondition(DamageEventRate.perSecond(current: quiet, previous: quiet, elapsedSeconds: 1) == 0)

        let one = Counters(corruptedFrames: 1)
        let two = Counters(corruptedFrames: 2)
        precondition(DamageEventRate.perSecond(
            current: two, previous: one, elapsedSeconds: DamageEventRate.minimumElapsedSeconds - 0.01) == nil)

        let start = Counters(softwareVideoPacketsDropped: 0)
        let later = Counters(softwareVideoPacketsDropped: 9)
        precondition(DamageEventRate.perSecond(current: later, previous: start, elapsedSeconds: 9) == 1)

        print("Damage event rate checks passed")
    }
}
#endif
