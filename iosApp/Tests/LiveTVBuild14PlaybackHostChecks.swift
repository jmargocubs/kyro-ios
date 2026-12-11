#if KYRO_BUILD14_PLAYBACK_HOST_TESTS
import Foundation

// Kyro X iOS Build 14: playback reliability through the real Live TV controller, session and
// archive seek coordinator, with a fake engine and one stepped clock that drives both the
// controller's timers and the coordinator's sleeps. No simulator, no network.
//
// These are deterministic fixtures. They prove the app's state handling, not a provider's or the
// engine's real-world timing.

enum KyroPerformanceDiagnostics {
    static func playbackBuffering(_ isBuffering: Bool) {}
}

final class LiveTVStartupTrace {
    enum Outcome { case incomplete }
    let id = UUID()
    func record(_ event: String, detail: String? = nil) {}
    func finish(_ outcome: Outcome) {}
}

final class AetherLiveTVEngine {
    func prepareRuntimeDiagnostics(sessionID: UUID, generation: Int, route: LiveTVStreamRoute) {}
}

/// One clock for scheduled timers and awaited sleeps. `advance` moves time event by event and lets
/// the woken work run before the next event.
@MainActor
private final class TestClock: LiveTVScheduling {
    var now: Double = 1_000
    private var timers: [(at: Double, id: Int, action: @MainActor @Sendable () -> Void)] = []
    private var sleepers: [(at: Double, id: Int, continuation: CheckedContinuation<Void, Never>)] = []
    private var nextID = 0

    func schedule(after seconds: Double, _ action: @escaping @MainActor @Sendable () -> Void) -> LiveTVTimerHandle {
        nextID += 1
        let id = nextID
        timers.append((now + seconds, id, action))
        return LiveTVTimerHandle { [weak self] in self?.timers.removeAll { $0.id == id } }
    }

    func sleep(_ seconds: Double) async {
        nextID += 1
        let id = nextID
        let at = now + seconds
        await withCheckedContinuation { sleepers.append((at, id, $0)) }
    }

    var pendingTimers: Int { timers.count }

    func advance(by seconds: Double) async {
        let target = now + seconds
        await LiveTVBuild14PlaybackHostChecks.settle()
        while true {
            let nextTimer = timers.map(\.at).min()
            let nextSleeper = sleepers.map(\.at).min()
            guard let next = [nextTimer, nextSleeper].compactMap({ $0 }).min(), next <= target else { break }
            now = max(now, next)
            if let index = sleepers.firstIndex(where: { $0.at <= now }) {
                let sleeper = sleepers.remove(at: index)
                sleeper.continuation.resume()
            } else if let index = timers.firstIndex(where: { $0.at <= now }) {
                let timer = timers.remove(at: index)
                timer.action()
            }
            await LiveTVBuild14PlaybackHostChecks.settle()
        }
        now = target
        await LiveTVBuild14PlaybackHostChecks.settle()
    }
}

@MainActor
private final class FakeEngine: LiveTVEngineDriving, LiveTVFirstFrameReporting {
    var onPhase: ((LiveTVEnginePhase) -> Void)?
    var onLiveSourceReset: (() -> Void)?
    var onSystemInterruption: (() -> Void)?
    var onSystemInterruptionEnded: (() -> Void)?
    var onAudioRouteLost: (() -> Void)?
    var onFirstFrame: (() -> Void)?
    var onLoadEntry: (() -> Void)?
    var onSeekEntry: (() -> Void)?
    private(set) var urls: [URL] = []
    private(set) var plays = 0
    private(set) var pauses = 0
    private(set) var stops = 0
    private(set) var openConnections = 0
    private(set) var maximumOpenConnections = 0
    var recovers = true
    private(set) var recoveries = 0
    var position: Double? = 0
    var held: ClosedRange<Double> = 0...600
    private(set) var seeks: [Double] = []
    var holdsSeeks = false
    /// Scripted answers, consumed in order before the held-range rule applies.
    var scriptedOutcomes: [LiveTVArchiveSeekOutcome] = []
    private var seekWaiters: [CheckedContinuation<Void, Never>] = []

    func load(_ url: URL, route: LiveTVStreamRoute) async throws {
        onLoadEntry?()
        urls.append(url)
        openConnections += 1
        maximumOpenConnections = max(maximumOpenConnections, openConnections)
        position = 0
    }
    func recoverLiveSource() -> Bool { recoveries += 1; return recovers }
    func play() { plays += 1 }
    func pause() { pauses += 1 }
    func stop(final: Bool, releaseAudioSession: Bool) {
        stops += 1
        openConnections = max(0, openConnections - 1)
    }
    var playbackPosition: Double? { position }
    var isReadyForSeek: Bool { position != nil }
    func seekArchivePosition(to seconds: Double) async -> LiveTVArchiveSeekOutcome {
        onSeekEntry?()
        seeks.append(seconds)
        if holdsSeeks { await withCheckedContinuation { seekWaiters.append($0) } }
        if !scriptedOutcomes.isEmpty {
            let outcome = scriptedOutcomes.removeFirst()
            if outcome == .landed { position = seconds }
            return outcome
        }
        guard held.contains(seconds) else { return .refused }
        position = seconds
        return .landed
    }
    func releaseSeeks() {
        let waiters = seekWaiters
        seekWaiters = []
        waiters.forEach { $0.resume() }
    }
    var heldSeekCount: Int { seekWaiters.count }
}

@main @MainActor
enum LiveTVBuild14PlaybackHostChecks {
    private static var count = 0
    private static var measurements: [String] = []

    static func check(_ valid: Bool, _ message: String) {
        precondition(valid, message)
        count += 1
    }

    static func measure(_ line: String) { measurements.append(line) }

    /// Lets tagged engine events, load tasks and coordinator tasks run.
    static func settle() async { for _ in 0..<20 { await Task.yield() } }

    static func channel(_ number: Int) -> LiveTVChannel {
        LiveTVChannel(id: "provider-secret:\(number)", guideID: "g\(number)", name: "Channel \(number)",
                      streamURL: URL(string: "http://panel.example/live/user/pass/\(number).ts")!,
                      logoURL: nil, category: "Sports", streamID: number)
    }

    static let start = Date(timeIntervalSince1970: 1_796_320_800)
    /// Two hours after the programme began: the whole programme is in the archive.
    static let watchingAt = start.addingTimeInterval(4 * 3_600)

    static func request(offset: TimeInterval = 0) -> LiveTVArchiveRequest {
        LiveTVArchiveRequest(kind: .catchup, channelID: "provider-secret:1", streamID: 1, programmeID: "show",
                             programmeTitle: "Show", programmeStart: start, programmeEnd: start.addingTimeInterval(7_200),
                             startOffset: offset)
    }

    static func archiveURL(_ request: LiveTVArchiveRequest) -> URL {
        URL(string: "http://panel.example/timeshift/user/pass/120/m\(Int(request.requestStart.timeIntervalSince(start) / 60))/1.ts")!
    }

    private static func makeSession(_ clock: TestClock, _ engine: FakeEngine,
                                    active: @escaping () -> Bool = { true },
                                    pip: @escaping () -> Bool = { false }) -> LiveTVPlayerSession {
        let session = LiveTVPlayerSession(scheduler: clock, makeEngine: { engine },
                                          isOtherVideoActive: { false }, isOwnPictureInPictureEngaged: pip)
        session.onLoadTiming = { _ in }
        session.controller.isApplicationActive = { active() }
        session.controller.eventLog = LiveTVPlaybackEventLog(writesJournal: false)
        return session
    }

    /// A live tune that reached motion.
    private static func playing(_ clock: TestClock, _ engine: FakeEngine, active: @escaping () -> Bool = { true },
                                pip: @escaping () -> Bool = { false }) async -> LiveTVPlayerSession {
        let session = makeSession(clock, engine, active: active, pip: pip)
        session.play(channel(1))
        await settle()
        engine.onPhase?(.playing)
        await settle()
        precondition(session.state == .playing, "fixture reaches playing")
        return session
    }

    static func main() async {
        #if KYRO_ARCHIVE_INPUT_HOST_TESTS
        if CommandLine.arguments.contains("--profile") {
            await profileHostStages()
            return
        }
        #endif
        if CommandLine.arguments.contains("--compare-only") {
            await comparativeTransportTrace()
            measurements.forEach { print($0) }
            return
        }
        await sportsUnexpectedPause()
        await unrequestedPauseRecoveryIsBounded()
        await interruptionsClaimEnginePauses()
        await viewerAndWindowPausesStand()
        await bufferingIsNotAPause()
        await staleCallbacksAndRapidSwitching()
        await networkInterruptionRecovery()
        await stopCancelsPendingWork()
        await sustainedOperation()
        seekConfirmation()
        await seeking()
        await seekingWhilePaused()
        await seekCancellation()
        await seekDelayedAndMissingCompletion()
        #if KYRO_ARCHIVE_INPUT_HOST_TESTS
        await measuredInputFeedback()
        #endif
        surfaceStatus()
        await controlsDoNotPopUpOnBuffering()
        diagnosticsReport()
        print("Build 14 playback: \(count) checks passed.")
        measurements.forEach { print("  measured: \($0)") }
    }

    // MARK: Sports Hub unexpected pause

    /// The owner's report: an event starts, then pauses until Play is pressed. Build 13 answered an
    /// engine pause it had not asked for by pausing the engine again and then pausing every later
    /// motion, so the engine's own recovery could never win.
    static func sportsUnexpectedPause() async {
        let clock = TestClock()
        let engine = FakeEngine()
        let session = await playing(clock, engine)

        engine.onPhase?(.paused) // AVPlayer drops to paused after a stall, or an AVKit reconcile
        await settle()
        check(session.state == .paused && session.controller.pauseSource == .engineUnrequested,
              "an unrequested engine pause is recorded as such")
        check(engine.pauses == 0, "the controller does not pause the engine again on top of it")

        engine.onPhase?(.playing) // the engine re-asserts play within its recovery window
        await settle()
        check(session.state == .playing && engine.pauses == 0,
              "the engine's own resume is accepted, not paused again (the Build 13 trap)")
        check(engine.plays == 0, "nothing was forced: the engine recovered by itself")

        // The engine does not recover: one bounded resume after the grace, no viewer press needed.
        engine.onPhase?(.paused)
        await settle()
        await clock.advance(by: LiveTVPlaybackController.unrequestedPauseGraceSeconds - 0.1)
        check(engine.plays == 0 && session.state == .paused, "nothing happens inside the grace")
        await clock.advance(by: 0.2)
        check(engine.plays == 1 && session.state == .buffering, "one resume after the grace")
        engine.onPhase?(.playing)
        await settle()
        check(session.state == .playing, "playback continues without the viewer pressing Play")
        let events = session.controller.eventLog.entries.map(\.event)
        check(events.contains("engine_paused") && events.contains("cmd_resume"),
              "the log names the unrequested pause and the recovery")
        check(session.controller.eventLog.entries.contains { $0.event == "cmd_resume" && $0.detail.contains("src=recovery") },
              "the recovery's resume carries its source")
        session.stop()
    }

    static func unrequestedPauseRecoveryIsBounded() async {
        let clock = TestClock()
        let engine = FakeEngine()
        let session = await playing(clock, engine)

        // A second unrequested pause inside the spacing stays paused: no loop.
        engine.onPhase?(.paused); await settle()
        await clock.advance(by: 1.1)
        engine.onPhase?(.playing); await settle()
        engine.onPhase?(.paused); await settle()
        await clock.advance(by: 5)
        check(engine.plays == 1 && session.state == .paused, "a second pause within 30 s is left to the viewer")
        check(session.controller.eventLog.entries.contains { $0.event == "recovery_skipped" && $0.detail.contains("spacing") },
              "and the log says why")

        // The viewer presses Play; later pauses are recovered again until the budget runs out.
        session.togglePlayback(); engine.onPhase?(.playing); await settle()
        // The first recovery above was one; two more spend the budget, the next is left alone.
        for round in 0..<3 {
            await clock.advance(by: LiveTVPlaybackController.unrequestedPauseRecoverySpacingSeconds + 1)
            engine.onPhase?(.paused); await settle()
            await clock.advance(by: 1.1)
            if round < 2 { engine.onPhase?(.playing); await settle() }
        }
        check(session.controller.unrequestedPauseRecoveries == LiveTVPlaybackController.unrequestedPauseRecoveryBudget,
              "at most three automatic resumes in ten minutes")
        check(session.state == .paused, "after the budget the viewer decides")
        check(clock.pendingTimers == 0, "no timer is left armed")
        // Ten minutes later the window has rolled: a long game keeps its protection.
        session.togglePlayback(); engine.onPhase?(.playing); await settle()
        await clock.advance(by: LiveTVPlaybackController.unrequestedPauseRecoveryWindowSeconds)
        let playsBefore = engine.plays
        engine.onPhase?(.paused); await settle()
        await clock.advance(by: 1.1)
        check(engine.plays == playsBefore + 1, "the budget is a rolling window, not a lifetime cap")
        engine.onPhase?(.playing); await settle()

        // A new tune has a fresh budget.
        session.play(channel(2)); await settle()
        engine.onPhase?(.playing); await settle()
        check(session.controller.unrequestedPauseRecoveries == 0, "the budget is per tune")

        // In the background nothing is resumed.
        let backgroundEngine = FakeEngine()
        var active = true
        let background = await playing(TestClock(), backgroundEngine, active: { active })
        active = false
        backgroundEngine.onPhase?(.paused); await settle()
        let backgroundClock = TestClock()
        _ = backgroundClock
        check(background.state == .paused, "paused in the background")
        background.stop()
        session.stop()
    }

    static func interruptionsClaimEnginePauses() async {
        // The engine's pause lands before the interruption notification reaches Live TV.
        let clock = TestClock()
        let engine = FakeEngine()
        let session = await playing(clock, engine)
        engine.onPhase?(.paused); await settle()
        engine.onSystemInterruption?(); await settle()
        await clock.advance(by: 3)
        check(engine.plays == 0 && session.state == .paused, "an interruption is never resumed over by recovery")
        check(session.controller.pauseSource == .interruption, "the interruption claims the engine's pause")
        engine.onSystemInterruptionEnded?(); await settle()
        check(engine.plays == 1 && session.state == .playing, "its end (shouldResume) resumes as before")

        // A lost route claims it too and never resumes on its own.
        engine.onPhase?(.paused); await settle()
        engine.onAudioRouteLost?(); await settle()
        await clock.advance(by: 3)
        engine.onSystemInterruptionEnded?(); await settle()
        check(engine.plays == 1 && session.state == .paused && session.controller.pauseSource == .routeLost,
              "headphones unplugged: stays paused")
        session.stop()

        // The ordinary order (notification first) is unchanged.
        let clock2 = TestClock()
        let engine2 = FakeEngine()
        let second = await playing(clock2, engine2)
        engine2.onSystemInterruption?(); await settle()
        check(second.state == .paused && engine2.pauses == 1, "an interruption pauses Live TV")
        engine2.onPhase?(.paused); await settle()
        await clock2.advance(by: 3)
        check(engine2.plays == 0, "the engine's echo of that pause starts no recovery")
        second.stop()
    }

    static func viewerAndWindowPausesStand() async {
        let clock = TestClock()
        let engine = FakeEngine()
        let session = await playing(clock, engine)
        session.togglePlayback()
        check(session.state == .paused && engine.pauses == 1, "viewer pause")
        engine.onPhase?(.paused); await settle()
        engine.onPhase?(.playing); await settle()
        check(session.state == .paused && engine.pauses == 2, "the viewer's pause stands over an engine resume")
        await clock.advance(by: 60)
        check(engine.plays == 0, "an intentional pause is never resumed automatically")
        session.togglePlayback()
        check(engine.plays == 1 && session.state == .playing, "Play resumes the same stream")
        check(engine.urls.count == 1, "without a reload")
        session.stop()

        var inWindow = false
        let clock2 = TestClock()
        let engine2 = FakeEngine()
        let windowed = await playing(clock2, engine2, pip: { inWindow })
        inWindow = true
        engine2.onPhase?(.paused); await settle() // Pause in the PiP window
        await clock2.advance(by: 5)
        check(windowed.state == .paused && windowed.controller.pauseSource == .pictureInPicture && engine2.plays == 0,
              "a pause in the window is the viewer's")
        engine2.onPhase?(.playing); await settle() // Play in the window
        check(windowed.state == .playing && engine2.pauses == 0, "Play in the window resumes")
        windowed.stop()
    }

    static func bufferingIsNotAPause() async {
        let clock = TestClock()
        let engine = FakeEngine()
        let session = await playing(clock, engine)
        for _ in 0..<5 {
            engine.onPhase?(.rebuffering); await settle()
            check(session.state == .buffering, "rebuffering is buffering")
            engine.onPhase?(.playing); await settle()
        }
        check(session.state == .playing && engine.pauses == 0 && engine.plays == 0,
              "buffering never becomes a pause and needs no Play")
        engine.onPhase?(.seeking); await settle()
        check(session.state == .playing && session.controller.isStallTimerArmed,
              "a seek is not buffering but is still bounded")
        engine.onPhase?(.playing); await settle()
        check(!session.controller.isStallTimerArmed, "landing clears the bound")
        engine.onPhase?(.rebuffering); await settle()
        await clock.advance(by: LiveTVPlaybackController.stallTimeoutSeconds + 1)
        check(session.state == .failed, "a stall that never ends fails with Retry, it never pauses")
        session.stop()
    }

    static func staleCallbacksAndRapidSwitching() async {
        let clock = TestClock()
        let engine = FakeEngine()
        let session = await playing(clock, engine)
        // An old stream's pause arriving after the switch.
        let oldPhase = engine.onPhase
        session.play(channel(2))
        oldPhase?(.paused) // delivered with the new generation only if sent after the switch
        await settle()
        // The pause above is tagged at publish time with the new generation (the old stream was
        // stopped first); the controller is still connecting, so it changes nothing.
        check(session.state == .connecting, "a pause while connecting does not pause the new stream")
        engine.onPhase?(.playing); await settle()
        check(session.state == .playing, "the new stream plays")

        // Stale event from an earlier generation through the controller directly.
        let stale = session.controller.generation - 1
        session.controller.phaseChanged(.paused, generation: stale)
        session.controller.phaseChanged(.failed(.network, detail: nil), generation: stale)
        check(session.state == .playing, "events from an earlier load are ignored")
        check(session.controller.eventLog.entries.contains { $0.event == "stale_event" }, "and logged as stale")

        for number in 3...22 { session.play(channel(number)) }
        await settle()
        engine.onPhase?(.playing); await settle()
        check(session.state == .playing && session.activeChannelID == "provider-secret:22", "latest of 20 switches wins")
        check(session.enginesCreated == 1 && engine.maximumOpenConnections <= 1, "one engine, one connection")
        session.stop()
        check(engine.openConnections == 0, "stop releases the connection")
    }

    static func networkInterruptionRecovery() async {
        let clock = TestClock()
        let engine = FakeEngine()
        engine.recovers = false
        let session = await playing(clock, engine)
        engine.onPhase?(.stalled(reconnecting: true)); await settle()
        check(session.state == .buffering, "a network stall is buffering, not a pause")
        engine.onLiveSourceReset?(); await settle()
        check(engine.urls.count == 2, "first reset reloads at once")
        engine.onPhase?(.playing); await settle()
        check(session.state == .playing && engine.pauses == 0, "recovered without a pause")
        // Resets keep coming: spaced 20 s apart, three per tune, then a failure with Retry.
        for _ in 0..<3 {
            engine.onLiveSourceReset?(); await settle()
            await clock.advance(by: LiveTVPlaybackController.retuneSpacingSeconds + 1)
        }
        engine.onLiveSourceReset?(); await settle()
        check(session.state == .failed && engine.urls.count == 4, "bounded: three retunes, then failed")
        check(clock.pendingTimers == 0, "no retry loop left running")
        session.togglePlayback()
        check(session.state == .connecting, "Retry is the viewer's")
        session.stop()

        // Paused by the viewer: a lost source is noted, nothing reconnects until Play.
        let clock2 = TestClock()
        let engine2 = FakeEngine()
        let paused = await playing(clock2, engine2)
        paused.togglePlayback()
        engine2.onLiveSourceReset?(); await settle()
        await clock2.advance(by: 60)
        check(engine2.urls.count == 1 && paused.state == .paused, "a paused stream is not reconnected on its own")
        paused.togglePlayback(); await settle()
        check(engine2.urls.count == 2 && paused.state == .connecting, "Play reconnects the lost source")
        paused.stop()
    }

    static func stopCancelsPendingWork() async {
        let clock = TestClock()
        let engine = FakeEngine()
        let session = await playing(clock, engine)
        engine.onPhase?(.paused); await settle()
        session.stop()
        await clock.advance(by: 5)
        check(engine.plays == 0 && session.state == .stopped, "stop cancels a pending recovery")
        check(clock.pendingTimers == 0, "and every timer")
    }

    /// Repeated operation: a long session of rebuffers, unrequested pauses, seeks and viewer
    /// pauses. The state stays consistent, nothing accumulates and the log stays bounded.
    static func sustainedOperation() async {
        let clock = TestClock()
        let engine = FakeEngine()
        let session = await playing(clock, engine)
        var viewerPauses = 0
        for cycle in 0..<600 {
            switch cycle % 6 {
            case 0: engine.onPhase?(.rebuffering)
            case 1: engine.onPhase?(.playing)
            case 2: engine.onPhase?(.seeking)
            case 3: engine.onPhase?(.playing)
            case 4:
                if cycle % 60 == 4 { session.togglePlayback(); viewerPauses += 1; session.togglePlayback() }
            default:
                if cycle % 120 == 5 { engine.onPhase?(.paused); await settle(); await clock.advance(by: 1.1); engine.onPhase?(.playing) }
            }
            await settle()
            await clock.advance(by: 2)
        }
        check(session.state == .playing, "still playing after 600 operations (20 simulated minutes)")
        check(engine.urls.count == 1 && session.enginesCreated == 1, "no reloads or extra engines")
        check(session.controller.eventLog.entries.count <= LiveTVPlaybackEventLog.capacity, "the log stays bounded")
        check(clock.pendingTimers == 0, "no timers accumulate")
        measure("sustained: 600 ops, \(viewerPauses) viewer pause/resume pairs, \(engine.plays) engine plays, 1 load, log=\(session.controller.eventLog.entries.count)")
        session.stop()
    }

    // MARK: Seek confirmation (adapter logic)

    static func seekConfirmation() {
        var deferred = LiveTVSeekConfirmation(requested: 300, clamped: 300)
        deferred.observe(id: 7, origin: .deferred, signal: .began, target: 300, now: 0)
        deferred.observe(id: 7, origin: .deferred, signal: .landed, target: 300, now: 0.4)
        check(deferred.outcome == .landed, "a deferred seek is ours: Build 13 waited 8 s on it")

        var noSession = LiveTVSeekConfirmation(requested: 300, clamped: 300)
        noSession.observe(id: 3, origin: .programmatic, signal: .rejected(notSeekable: false), target: 300, now: 0)
        check(noSession.outcome == .refused, "a refusal for no session goes to a re-request, not nowhere")

        var other = LiveTVSeekConfirmation(requested: 300, clamped: 300)
        other.observe(id: 1, origin: .other, signal: .landed, target: 300, now: 0)
        other.observe(id: 2, origin: .programmatic, signal: .began, target: 120, now: 0)
        check(other.outcome == nil && other.ticket == nil, "a scrub or another target is not this seek")

        var late = LiveTVSeekConfirmation(requested: 300, clamped: 300)
        late.observe(id: 4, origin: .programmatic, signal: .began, target: 300, now: 0)
        late.observe(id: 4, origin: .programmatic, signal: .stalled, target: 300, now: 2)
        check(!late.hasExpired(startedAt: 0, now: 3.4), "a stalled seek still waits for a late landing")
        late.observe(id: 4, origin: .programmatic, signal: .landed, target: 300, now: 3.4)
        check(late.outcome == .landed, "and the late landing counts")

        var expired = LiveTVSeekConfirmation(requested: 300, clamped: 300)
        expired.observe(id: 5, origin: .programmatic, signal: .began, target: 300, now: 0)
        expired.observe(id: 5, origin: .programmatic, signal: .stalled, target: 300, now: 2)
        check(expired.hasExpired(startedAt: 0, now: 3.6), "but not for long")
        check(LiveTVSeekConfirmation(requested: 1, clamped: 1).hasExpired(startedAt: 0, now: 6.0),
              "the overall bound is 6 s (Build 13: 8 s)")

        var byClock = LiveTVSeekConfirmation(requested: 300, clamped: 300)
        byClock.observePosition(300.8, settled: true, startedAt: 0, now: 0.1)
        check(byClock.outcome == nil, "the clock right after the press is still the old picture")
        byClock.observePosition(300.8, settled: false, startedAt: 0, now: 1)
        check(byClock.outcome == nil, "an optimistic clock while positioning is not a landing")
        byClock.observePosition(300.8, settled: true, startedAt: 0, now: 1)
        check(byClock.outcome == .landed, "the settled clock at the target confirms it without an event")

        var superseded = LiveTVSeekConfirmation(requested: 300, clamped: 300)
        superseded.observe(id: 9, origin: .programmatic, signal: .began, target: 300, now: 0)
        superseded.observe(id: 9, origin: .programmatic, signal: .superseded, target: 300, now: 0.2)
        check(superseded.outcome == .superseded, "a newer seek ends it")
    }

    // MARK: Archive seeking

    private static func archiveFixture(_ clock: TestClock, _ engine: FakeEngine,
                                       offset: TimeInterval = 600) async -> (LiveTVPlayerSession, LiveTVArchiveSeekCoordinator, () -> Int) {
        let session = makeSession(clock, engine)
        let first = request(offset: offset)
        session.playArchive(channel(1), url: archiveURL(first), request: first)
        await settle()
        engine.onPhase?(.playing); await settle()
        var rerequests = 0
        let coordinator = LiveTVArchiveSeekCoordinator(session: session) { [weak session] moved in
            guard let session else { return false }
            rerequests += 1
            session.playArchive(channel(1), url: archiveURL(moved), request: moved, continuation: true)
            return true
        }
        coordinator.sleep = { await clock.sleep($0) }
        coordinator.now = { clock.now }
        return (session, coordinator, { rerequests })
    }

    /// Programme offset of the picture, from the engine's own position.
    private static func offset(_ session: LiveTVPlayerSession) -> TimeInterval {
        LiveTVPlaybackPosition.archive(session.activeArchive!, enginePosition: session.observedEnginePosition,
                                       now: watchingAt).programmeOffset
    }

    /// Identical command-size fixtures on the tagged implementation and the candidate.
    /// An engine held in flight separates immediate UI dispatch from confirmation and landing.
    static func comparativeTransportTrace() async {
        let scenarios: [(String, [Double], Bool)] = [
            ("back", [-10], false), ("forward", [10], false),
            ("five-back", Array(repeating: -10, count: 5), false),
            ("five-forward", Array(repeating: 10, count: 5), false),
            ("alternating", [-10, 10, -10, 10, 10], false),
            ("paused", [-10, -10], true)
        ]
        for (name, deltas, paused) in scenarios {
            let clock = TestClock()
            let engine = FakeEngine()
            let (session, seeks, rerequests) = await archiveFixture(clock, engine)
            engine.position = 120
            if paused { session.togglePlayback() }
            engine.holdsSeeks = true
            let pressed = clock.now
            seeks.skip(by: deltas[0], at: watchingAt)
            check(session.playbackPosition == 120 + deltas[0] && clock.now == pressed,
                  "pending target is visible synchronously")
            await settle()
            check(engine.heldSeekCount == 1, "an engine request is outstanding before newer commands")
            let dispatch = clock.now - pressed
            for delta in deltas.dropFirst() { seeks.skip(by: delta, at: watchingAt) }
            let target = 120 + deltas.reduce(0, +)
            await clock.advance(by: 0.25)
            check(engine.position == 120 && session.playbackPosition == target,
                  "pending target accumulates without pretending the engine landed")
            engine.holdsSeeks = false
            engine.releaseSeeks()
            await settle()
            check(engine.position == target && session.pendingArchivePosition == nil,
                  "latest confirmed target matches actual engine position")
            check(rerequests() == 0 && engine.urls.count == 1 && session.state == (paused ? .paused : .playing),
                  "held data does not reload or change viewer transport")
            measure("\(name): path=native dispatch_ms=\(Int(dispatch * 1000)) confirmation_and_landing_ms=\(Int((clock.now - pressed) * 1000)) target=\(Int(target)) actual=\(Int(engine.position!)) engine_dispatches=\(engine.seeks.count) provider_requests=\(rerequests()) reloads=\(engine.urls.count - 1)")
            session.stop()
        }
        await seeking()
        await seekCancellation()
        measure("cancellation: Stop and Return to Live prevent pending provider calls; channel switch prevents stale landing")
    }

    #if KYRO_ARCHIVE_INPUT_HOST_TESTS
    /// Build 14 commands through a fake engine. Awaiting the fixture does not enter the timed
    /// result; receipt is stamped at the engine boundary, before touch/display/network/decoder.
    static func profileHostStages() async {
        var coldLoads: [Double] = [], switches: [Double] = [], seekAcks: [Double] = [], seekReceipts: [Double] = []
        let n = 160
        func elapsed(_ started: UInt64, _ ended: UInt64) -> Double { Double(ended - started) / 1_000 }
        let first = channel(1), second = channel(2)
        for i in 0..<(n + 10) {
            let clock = TestClock(), engine = FakeEngine()
            var receipt: UInt64?
            engine.onLoadEntry = { receipt = DispatchTime.now().uptimeNanoseconds }
            let started = DispatchTime.now().uptimeNanoseconds
            let session = makeSession(clock, engine)
            session.play(first)
            await settle()
            guard let cold = receipt else { preconditionFailure("cold load never reached engine") }
            engine.onPhase?(.playing)
            await settle()
            check(session.state == .playing, "cold fixture reached playback")
            receipt = nil
            let switchStarted = DispatchTime.now().uptimeNanoseconds
            session.play(second)
            await settle()
            guard let swapped = receipt else { preconditionFailure("switch never reached engine") }
            engine.onPhase?(.playing)
            await settle()
            check(session.activeChannelID == second.id && engine.maximumOpenConnections == 1,
                  "warm switch keeps one engine connection")
            session.stop()
            if i >= 10 {
                coldLoads.append(elapsed(started, cold))
                switches.append(elapsed(switchStarted, swapped))
            }
        }

        let clock = TestClock(), engine = FakeEngine()
        let (session, seeks, rerequests) = await archiveFixture(clock, engine)
        for i in 0..<(n + 10) {
            engine.position = 120
            var received: UInt64?, acknowledged: UInt64?
            engine.onSeekEntry = { received = DispatchTime.now().uptimeNanoseconds }
            let started = DispatchTime.now().uptimeNanoseconds
            LiveTVArchiveSkipInput.activate(.portraitForward, acknowledge: {
                acknowledged = DispatchTime.now().uptimeNanoseconds
            }, dispatch: { seeks.skip(by: 10, at: watchingAt) })
            await settle()
            guard let ack = acknowledged, let receipt = received else { preconditionFailure("native seek was not sent") }
            check(ack <= receipt && engine.position == 130 && session.pendingArchivePosition == nil,
                  "acknowledgement precedes engine receipt and seek lands")
            if i >= 10 {
                seekAcks.append(elapsed(started, ack))
                seekReceipts.append(elapsed(started, receipt))
            }
        }
        check(rerequests() == 0 && engine.urls.count == 1, "native seek did not reopen the stream")
        session.stop()

        for (label, samples) in [("New session + first fake load", coldLoads), ("Warm switch + fake load", switches),
                                 ("Native seek action → acknowledgement", seekAcks), ("Native seek action → fake engine entry", seekReceipts)] {
            let sorted = samples.sorted()
            func p(_ q: Double) -> Double { sorted[Int(ceil(q * Double(sorted.count))) - 1] }
            print(String(format: "%@ n=%d p50=%.3f p95=%.3f p99=%.3f us", label, sorted.count, p(0.5), p(0.95), p(0.99)))
        }
        print("\(count) host profile assertions; excludes device, provider, decode and render time")
    }

    @inline(never)
    static func measuredInputFeedback() async {
        let clock = TestClock()
        let engine = FakeEngine()
        let (session, seeks, rerequests) = await archiveFixture(clock, engine)
        let routes: [(LiveTVArchiveSkipInput.Origin, TimeInterval)] = [
            (.portraitBack, -10), (.portraitForward, 10), (.fullscreenBack, -10), (.fullscreenForward, 10)
        ]
        var timings: [[UInt64]] = [[], []]
        var acknowledged = 0
        var commands = 0
        for i in 0..<320 {
            let withFeedback = i % 2
            let (origin, delta) = routes[(i / 2) % routes.count]
            engine.position = 120
            let before = DispatchTime.now().uptimeNanoseconds
            let dispatch = {
                let received = DispatchTime.now().uptimeNanoseconds
                timings[withFeedback].append(received - before)
                commands += 1
                seeks.skip(by: delta, at: watchingAt)
            }
            if withFeedback == 1 {
                LiveTVArchiveSkipInput.activate(origin, acknowledge: { acknowledged += 1 }, dispatch: dispatch)
            } else {
                dispatch() // Build 14: native action invokes the exact same coordinator directly.
            }
            check(session.playbackPosition == 120 + delta, "pending target is visible before the native action returns")
            await settle()
            check(engine.position == 120 + delta && session.pendingArchivePosition == nil,
                  "the exact engine landing matches both input routes")
        }
        check(acknowledged == 160 && commands == 320, "one acknowledgement and dispatch per registered activation")
        engine.position = 120
        engine.holdsSeeks = true
        for (origin, delta) in routes + [(.portraitBack, -10), (.portraitBack, -10)] {
            LiveTVArchiveSkipInput.activate(origin, acknowledge: { acknowledged += 1 }) {
                commands += 1
                seeks.skip(by: delta, at: watchingAt)
            }
        }
        check(acknowledged == 166 && commands == 326 && session.playbackPosition == 100,
              "all rapid presses individually acknowledge and accumulate before engine receipt")
        await settle()
        check(engine.heldSeekCount == 1 && engine.position == 120, "acknowledgement is independent of engine landing")
        engine.holdsSeeks = false
        engine.releaseSeeks()
        await settle()
        check(engine.position == 100 && rerequests() == 0 && engine.urls.count == 1,
              "rapid native input lands at the net target without reload")
        for (index, label) in ["Build 14-style direct", "Acknowledged native action"].enumerated() {
            let ordered = timings[index].sorted()
            measure("\(label): n=\(ordered.count) activation-to-dispatch host median=\(ordered[ordered.count / 2]) ns p90=\(ordered[ordered.count * 9 / 10]) ns (excludes touch, display and engine)")
        }
        session.stop()
    }
    #endif

    static func seeking() async {
        let clock = TestClock()
        let engine = FakeEngine()
        let (session, seeks, rerequests) = await archiveFixture(clock, engine)
        engine.position = 120 // programme 12:00
        engine.held = 60...240

        // One press, inside what is held: a local move.
        seeks.skip(by: -30, at: watchingAt)
        check(session.playbackPosition == 90, "the target shows at once")
        await clock.advance(by: 0.1)
        check(engine.seeks.last == 90 && offset(session) == 690 && session.pendingArchivePosition == nil,
              "a single press lands")

        // Repeated presses add up; the engine is busy, so only the newest target matters.
        engine.holdsSeeks = true
        seeks.skip(by: 30, at: watchingAt)
        seeks.skip(by: 30, at: watchingAt)
        seeks.skip(by: 30, at: watchingAt)
        check(session.playbackPosition == 180, "three presses of +30 from 1:30 make 3:00")
        await settle()
        engine.holdsSeeks = false
        engine.releaseSeeks()
        await clock.advance(by: 0.1)
        check(engine.position == 180 && session.pendingArchivePosition == nil && session.state == .playing,
              "the final position is the sum; older answers change nothing")

        // Alternating presses produce the right final target.
        engine.holdsSeeks = true
        for delta in [-30.0, 30, -30, -30, 30] { seeks.skip(by: delta, at: watchingAt) }
        check(session.playbackPosition == 150, "alternating presses net to -30")
        engine.holdsSeeks = false
        engine.releaseSeeks()
        await clock.advance(by: 0.1)
        check(engine.position == 150, "and land there")
        check(rerequests() == 0, "no provider request for moves inside the held data")

        // Backward past the held data: refused, then one provider request for a burst of presses.
        let before = engine.urls.count
        let pressedAt = clock.now
        for _ in 0..<5 { seeks.skip(by: -60, at: watchingAt) }
        await clock.advance(by: 0.2)
        check(rerequests() == 0, "the re-request waits for the burst to end")
        await clock.advance(by: 0.3)
        check(rerequests() == 1 && engine.urls.count == before + 1, "five presses, one provider request")
        check(session.state == .buffering && session.surfaceStatus == .none,
              "the re-request continues the viewing: no connecting status, transport stays")
        // The target was 2:30 - 5:00 into this request: programme 7:30, minute 7 requested.
        check(session.activeArchive?.requestStart == start.addingTimeInterval(420), "the target's minute is requested")
        engine.onPhase?(.playing); await settle()
        engine.position = 0
        engine.held = 0...10 // the exact second is not downloaded yet
        await clock.advance(by: 0.8)
        engine.held = 0...120
        await clock.advance(by: 0.8)
        check(engine.position == 30 && offset(session) == 450 && session.pendingArchivePosition == nil,
              "the landing correction reaches the exact second once the data arrives")
        measure("seek re-request: 5 presses -> 1 provider request, exact landing \(String(format: "%.2f", clock.now - pressedAt)) s after the first press (fixture clock)")
        check(engine.pauses == 0 && engine.plays == 0, "seeking never paused or forced play")
        session.stop()
    }

    static func seekingWhilePaused() async {
        let clock = TestClock()
        let engine = FakeEngine()
        let (session, seeks, rerequests) = await archiveFixture(clock, engine)
        engine.position = 120
        engine.held = 60...240
        session.togglePlayback()
        let pausesAfterViewer = engine.pauses
        seeks.skip(by: -30, at: watchingAt)
        await clock.advance(by: 0.1)
        check(session.state == .paused && engine.position == 90 && engine.plays == 0,
              "a local seek while paused stays paused")

        seeks.skip(by: -600, at: watchingAt)
        await clock.advance(by: 0.5)
        check(rerequests() == 1, "a far seek while paused re-requests")
        check(session.state == .paused, "the viewer's pause carries into the new request")
        await settle()
        check(engine.pauses > pausesAfterViewer, "the new load is held paused when it returns, before any sound")
        engine.onPhase?(.paused); await settle()
        engine.position = 0
        engine.held = 0...120 // the new connection's data
        await clock.advance(by: 2)
        check(session.state == .paused && engine.plays == 0, "nothing resumes it")
        check(session.pendingArchivePosition == nil, "the landing correction ran while paused")
        session.togglePlayback()
        check(session.state == .buffering && engine.plays == 1, "Play continues the new request")
        engine.onPhase?(.playing); await settle()
        check(session.state == .playing, "and plays")
        session.stop()
    }

    static func seekCancellation() async {
        // Stop while a re-request is waiting.
        let clock = TestClock()
        let engine = FakeEngine()
        let (session, seeks, rerequests) = await archiveFixture(clock, engine)
        engine.position = 120
        engine.held = 60...240
        seeks.skip(by: -600, at: watchingAt)
        await clock.advance(by: 0.1)
        session.stop()
        await clock.advance(by: 2)
        check(rerequests() == 0 && session.state == .stopped, "Stop cancels a pending seek")

        // Return to Live (a live tune) while a re-request is waiting.
        let clock2 = TestClock()
        let engine2 = FakeEngine()
        let (session2, seeks2, rerequests2) = await archiveFixture(clock2, engine2)
        engine2.position = 120
        engine2.held = 60...240
        seeks2.skip(by: -600, at: watchingAt)
        await clock2.advance(by: 0.1)
        session2.play(channel(1)) // Return to Live
        await clock2.advance(by: 2)
        check(rerequests2() == 0 && session2.activeArchive == nil, "Return to Live cancels it")

        // A channel change during the landing correction.
        let clock3 = TestClock()
        let engine3 = FakeEngine()
        let (session3, seeks3, rerequests3) = await archiveFixture(clock3, engine3)
        engine3.position = 120
        engine3.held = 60...240
        seeks3.skip(by: -600, at: watchingAt)
        await clock3.advance(by: 0.5)
        check(rerequests3() == 1, "re-requested")
        session3.play(channel(4))
        let seeksBefore = engine3.seeks.count
        await clock3.advance(by: 15)
        check(engine3.seeks.count == seeksBefore && session3.activeArchive == nil,
              "a channel change ends the landing correction")
        session3.stop()
    }

    static func seekDelayedAndMissingCompletion() async {
        // The engine never confirms, but its clock is at the target: reconciled, no re-request.
        let clock = TestClock()
        let engine = FakeEngine()
        let (session, seeks, rerequests) = await archiveFixture(clock, engine)
        engine.position = 120
        engine.scriptedOutcomes = [.unconfirmed]
        seeks.skip(by: 30, at: watchingAt)
        engine.position = 152 // the picture moved, a keyframe past the target
        await clock.advance(by: 1)
        check(rerequests() == 0 && session.pendingArchivePosition == nil, "an unconfirmed seek that moved is reconciled")
        check(seeks.outcomes.contains("seek_reconciled"), "and logged as reconciled")

        // The engine never confirms and did not move: recovered without a second press.
        engine.position = 150
        engine.scriptedOutcomes = [.unconfirmed]
        seeks.skip(by: 120, at: watchingAt)
        await clock.advance(by: 1)
        check(rerequests() == 1, "a seek that did not happen is re-requested once")

        // A newer press while the older one is still unanswered: the older answer is superseded.
        let clock2 = TestClock()
        let engine2 = FakeEngine()
        let (session2, seeks2, rerequests2) = await archiveFixture(clock2, engine2)
        engine2.position = 120
        engine2.held = 0...600
        engine2.holdsSeeks = true
        seeks2.skip(by: 60, at: watchingAt)
        await settle()
        seeks2.skip(by: -90, at: watchingAt)
        await settle()
        engine2.holdsSeeks = false
        engine2.releaseSeeks()
        await clock2.advance(by: 0.1)
        check(engine2.position == 90 && session2.pendingArchivePosition == nil, "latest request wins over a late answer")
        check(rerequests2() == 0, "and costs no provider request")

        // A re-request whose exact landing never becomes possible: bounded, then the minute stands.
        let clock3 = TestClock()
        let engine3 = FakeEngine()
        let (session3, seeks3, _) = await archiveFixture(clock3, engine3)
        engine3.position = 120
        engine3.held = 60...240
        seeks3.skip(by: -570, at: watchingAt) // programme 2:30
        await clock3.advance(by: 0.5)
        engine3.onPhase?(.playing); await settle()
        engine3.held = 0...1
        await clock3.advance(by: LiveTVArchiveSeekPolicy.landingBudgetSeconds + 1)
        check(session3.pendingArchivePosition == nil && session3.state == .playing,
              "a landing that never becomes possible gives up within its budget; playback is not stuck")
        check(seeks3.outcomes.contains("seek_landing_gave_up"), "and says so")
        session3.stop()
        session2.stop()
        session.stop()
    }

    // MARK: Presentation

    static func surfaceStatus() {
        check(LiveTVSurfaceStatus(state: .buffering) == .none, "buffering draws nothing over the video")
        check(LiveTVSurfaceStatus(state: .playing) == .none && LiveTVSurfaceStatus(state: .paused) == .none,
              "playing and paused draw nothing")
        check(LiveTVSurfaceStatus(state: .connecting) == .initialConnection, "a first connection is still shown")
        check(LiveTVSurfaceStatus(state: .failed) == .failure, "a failure is still shown")

        // The views draw only through LiveTVSurfaceStatus: no buffering or seeking text remains.
        let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        for path in ["iosApp/iosApp/LiveTV/LiveTVPlayerView.swift", "iosApp/iosApp/LiveTV/LiveTVInlinePlayerChrome.swift",
                     "iosApp/iosApp/LiveTV/LiveTVWatchView.swift", "iosApp/iosApp/Kyro/Sports/Playback/KyroSportsInlinePlayer.swift"] {
            guard let text = try? String(contentsOf: root.appendingPathComponent(path), encoding: .utf8) else {
                check(false, "\(path) readable"); continue
            }
            check(!text.contains("\"Buffering…\"") && !text.contains("\"Seeking…\""), "\(path) has no buffering or seeking overlay")
        }
    }

    static func controlsDoNotPopUpOnBuffering() async {
        let clock = TestClock()
        let controls = LiveTVControlsVisibility(scheduler: clock)
        controls.update(state: .playing, isOverlayPresented: false)
        await clock.advance(by: LiveTVControlsVisibility.hideDelaySeconds - 0.1)
        controls.interact() // Build 19 uses the existing interaction path at native press-down.
        await clock.advance(by: 0.2)
        check(controls.isVisible && clock.pendingTimers == 1, "the old deadline cannot hide an active skip press")
        await clock.advance(by: LiveTVControlsVisibility.hideDelaySeconds)
        check(!controls.isVisible, "controls hide while playing")
        controls.update(state: .buffering, isOverlayPresented: false)
        check(!controls.isVisible, "a rebuffer does not bring the controls back over the video")
        controls.update(state: .paused, isOverlayPresented: false)
        check(controls.isVisible, "paused still shows them")
    }

    static func diagnosticsReport() {
        let log = LiveTVPlaybackEventLog(writesJournal: false)
        log.record(session: 2, request: 5, "cmd_pause", "src=viewer", uptime: 10)
        log.record(session: 2, request: 5, "engine_paused", "src=engine_unrequested http://panel.example/live/u/p/1.ts", uptime: 11)
        for index in 0..<(LiveTVPlaybackEventLog.capacity + 20) { log.record(session: 3, request: 6, "engine_phase", "n=\(index)", uptime: 12) }
        check(log.entries.count == LiveTVPlaybackEventLog.capacity, "the event log is bounded")
        let journal = """
        2026-12-07T10:00:00.000Z livetv session_state playing->paused
        2026-12-07T10:00:01.000Z radio station_changed name=Secret FM
        2026-12-07T10:00:02.000Z livetv_pb engine_paused url=https://host.example/a?token=abc username=jon password=hunter2 10.0.0.12:8080
        2026-12-07T10:00:03.000Z sports request_failed key=AbCdEfGhIjKlMnOpQrStUvWxYz0123456789
        """
        let report = LiveTVPlaybackDiagnosticsReport.make(
            appVersion: "1.0.166 (14)", generatedAt: Date(timeIntervalSince1970: 0),
            snapshot: .init(state: "playing", pauseSource: "none", session: 3, request: 6, archive: false,
                            continuation: false, engineSeeking: false, recoveriesUsed: 0),
            events: [LiveTVPlaybackEventLog.Entry(uptime: 1, session: 1, request: 1, event: "engine_paused",
                                                  detail: "http://panel.example/live/user/pass/1.ts")],
            journal: journal)
        check(!report.contains("panel.example") && !report.contains("host.example"), "URLs are removed")
        check(!report.contains("hunter2") && !report.contains("username=jon") && !report.contains("abc"),
              "credentials and tokens are removed")
        check(!report.contains("10.0.0.12"), "addresses are removed")
        check(!report.contains("AbCdEfGhIjKlMnOpQrStUvWxYz0123456789"), "long tokens are removed")
        check(!report.contains("Secret FM"), "only playback categories are included")
        check(report.contains("livetv session_state playing->paused") && report.contains("engine_paused"),
              "playback lines remain readable")
    }
}
#endif
