#if KYRO_BUILD12_PLAYBACK_HOST_TESTS
import Foundation

// Kyro X iOS Build 12: the playback performance milestone's behaviour, through the real Live TV
// controller and session with a fake engine.
// - One `load_timing` line per load (tune, switch, Sports, catch-up, Start Over, Return to Live,
//   retune, retry), with load return, first frame and motion timed separately; timing only.
// - Rapid switching: latest request wins, one engine, one provider connection.
// - Archive seeks: the pending target, repeated skips that add up, latest seek wins, no engine
//   call for a target before the request, and the minute-aligned landing correction.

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

/// Fires scheduled actions when the test advances time.
@MainActor
private final class SteppedScheduler: LiveTVScheduling {
    var now: Double = 100
    private var pending: [(at: Double, id: Int, action: @MainActor @Sendable () -> Void)] = []
    private var nextID = 0

    func schedule(after seconds: Double, _ action: @escaping @MainActor @Sendable () -> Void) -> LiveTVTimerHandle {
        nextID += 1
        let id = nextID
        pending.append((now + seconds, id, action))
        return LiveTVTimerHandle { [weak self] in self?.pending.removeAll { $0.id == id } }
    }

    func advance(by seconds: Double) {
        now += seconds
        let due = pending.filter { $0.at <= now }.sorted { $0.at < $1.at }
        pending.removeAll { $0.at <= now }
        due.forEach { $0.action() }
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
    private(set) var urls: [URL] = []
    private(set) var routes: [LiveTVStreamRoute] = []
    private(set) var stops = 0
    private(set) var openConnections = 0
    private(set) var maximumOpenConnections = 0
    var position: Double? = 0
    /// Engine positions it holds; a seek elsewhere is refused.
    var held: ClosedRange<Double> = 0...600
    private(set) var seeks: [Double] = []
    /// Seeks wait here until the test releases them, so ordering can be controlled.
    var holdsSeeks = false
    var forcedOutcome: LiveTVArchiveSeekOutcome?
    private var seekWaiters: [CheckedContinuation<Void, Never>] = []

    func load(_ url: URL, route: LiveTVStreamRoute) async throws {
        urls.append(url)
        routes.append(route)
        openConnections += 1
        maximumOpenConnections = max(maximumOpenConnections, openConnections)
    }
    func recoverLiveSource() -> Bool { false }
    func play() {}
    func pause() {}
    func stop(final: Bool, releaseAudioSession: Bool) {
        stops += 1
        openConnections = max(0, openConnections - 1)
    }
    var playbackPosition: Double? { position }
    func seek(to seconds: Double) async -> Bool {
        seeks.append(seconds)
        if holdsSeeks { await withCheckedContinuation { seekWaiters.append($0) } }
        let accepted = held.contains(seconds)
        if accepted { position = seconds }
        return accepted
    }
    func seekArchivePosition(to seconds: Double) async -> LiveTVArchiveSeekOutcome {
        if let forcedOutcome { return forcedOutcome }
        return await seek(to: seconds) ? .landed : .refused
    }
    func releaseSeeks() {
        let waiters = seekWaiters
        seekWaiters = []
        waiters.forEach { $0.resume() }
    }
}

@main @MainActor
enum LiveTVBuild12PlaybackHostChecks {
    private static var count = 0
    static func check(_ valid: Bool, _ message: String) {
        precondition(valid, message)
        count += 1
    }

    /// Lets the session's tagged engine events and load tasks run.
    static func settle() async { for _ in 0..<12 { await Task.yield() } }

    static func channel(_ number: Int, ext: String = "ts") -> LiveTVChannel {
        LiveTVChannel(id: "provider-secret:\(number)", guideID: "g\(number)", name: "Channel \(number)",
                      streamURL: URL(string: "http://panel.example/live/user/pass/\(number).\(ext)")!,
                      logoURL: nil, category: "Sports", streamID: number)
    }

    static let start = Date(timeIntervalSince1970: 1_796_320_800)

    static func request(_ kind: LiveTVArchiveRequest.Kind, offset: TimeInterval = 0, channel: Int = 1) -> LiveTVArchiveRequest {
        LiveTVArchiveRequest(kind: kind, channelID: "provider-secret:\(channel)", streamID: channel, programmeID: "show",
                             programmeTitle: "Show", programmeStart: start, programmeEnd: start.addingTimeInterval(7200),
                             startOffset: offset)
    }

    static func archiveURL(_ minute: Int) -> URL {
        URL(string: "http://panel.example/timeshift/user/pass/120/2026-12-02:18-\(String(format: "%02d", minute))/1.ts")!
    }

    static func main() async {
        timelineFormat()
        await loadTimingThroughTheSession()
        await rapidSwitching()
        await archiveSeeks()
        await seekInterruption()
        seekPolicy()
        print("Build 12 playback: \(count) checks passed.")
    }

    // MARK: Timeline

    private static func timelineFormat() {
        var timeline = LiveTVLoadTimeline(purpose: .channelSwitch, route: .transportStream, generation: 3, startedAt: 10)
        check(!timeline.isComplete, "nothing measured yet")
        timeline.loadReturned(at: 10.8123)
        timeline.motion(at: 11.2)
        check(!timeline.isComplete, "a video load needs its first frame as well as motion")
        timeline.firstFrame(at: 11.05)
        timeline.firstFrame(at: 19)
        check(timeline.isComplete, "first frame and motion complete a video load")
        let line = timeline.journalDetail(.completed)
        check(line == "purpose=switch route=transport_stream outcome=completed load_return_ms=812 display_ready_ms=1050 motion_ms=1200 engine=warm",
              "milestones from the request, first mark wins: \(line)")

        var audio = LiveTVLoadTimeline(purpose: .tune, route: .audioOnly, generation: 1, startedAt: 0, engineInitMS: 41.6)
        audio.motion(at: 0.5)
        check(audio.isComplete, "an audio-only load completes at motion")
        check(audio.journalDetail(.completed).hasSuffix("display_ready_ms=na motion_ms=500 engine=cold init_ms=42"),
              "no frame for audio, and a cold engine's creation time: \(audio.journalDetail(.completed))")

        let archive = LiveTVLoadTimeline(purpose: .startOver, route: .archive(durationSeconds: 3_611), generation: 2, startedAt: 0)
        let failed = archive.journalDetail(.failed)
        check(failed == "purpose=start_over route=archive outcome=failed load_return_ms=na display_ready_ms=na motion_ms=na engine=warm",
              "an unfinished load says so: \(failed)")
        check(!failed.contains("3611") && !failed.contains("http"), "no archive length or address")
    }

    // MARK: Session wiring

    private static func loadTimingThroughTheSession() async {
        let scheduler = SteppedScheduler()
        let engine = FakeEngine()
        let session = LiveTVPlayerSession(scheduler: scheduler, makeEngine: { engine }, isOtherVideoActive: { false })
        var lines: [String] = []
        session.onLoadTiming = { lines.append($0) }

        // A fresh tune: load returns, the first frame shows, then it moves.
        session.play(channel(1))
        await settle()
        scheduler.now += 0.9
        engine.onFirstFrame?()
        scheduler.now += 0.2
        engine.onPhase?(.playing)
        await settle()
        check(session.state == .playing && lines.count == 1, "one line for one tune")
        check(lines.last?.hasPrefix("purpose=tune route=transport_stream outcome=completed load_return_ms=0 display_ready_ms=900 motion_ms=1100 engine=cold init_ms=") == true,
              "a fresh tune with its first frame before motion: \(lines.last ?? "")")
        check(lines.allSatisfy { !$0.contains("secret") && !$0.contains("panel.example") && !$0.contains("user") },
              "no channel, provider or address in the journal")

        // A switch while playing.
        session.play(channel(2))
        await settle()
        scheduler.now += 0.4
        engine.onPhase?(.playing)
        await settle()
        check(lines.count == 1, "motion alone does not finish a video load")
        scheduler.now += 0.3
        engine.onFirstFrame?()
        await settle()
        check(lines.last == "purpose=switch route=transport_stream outcome=completed load_return_ms=0 display_ready_ms=700 motion_ms=400 engine=warm",
              "a switch whose frame came after motion, on the warm engine: \(lines.last ?? "")")

        // Motion with no first-frame signal at all: written after the grace, labelled.
        session.play(channel(3))
        await settle()
        engine.onPhase?(.playing)
        await settle()
        let beforeGrace = lines.count
        scheduler.advance(by: LiveTVLoadTimeline.firstFrameGraceSeconds + 0.1)
        check(lines.count == beforeGrace + 1 && lines.last?.contains("outcome=no_frame") == true
              && lines.last?.contains("display_ready_ms=na") == true, "a missing frame signal is not invented: \(lines.last ?? "")")

        // Start Over, then Return to Live on the same channel.
        session.playArchive(channel(3), url: archiveURL(0), request: request(.startOver))
        await settle()
        engine.onFirstFrame?()
        engine.onPhase?(.playing)
        await settle()
        check(lines.last?.hasPrefix("purpose=start_over route=archive outcome=completed") == true, "Start Over is timed: \(lines.last ?? "")")
        session.playArchive(channel(3), url: archiveURL(30), request: request(.catchup, offset: 1800))
        await settle()
        check(session.loadTimeline?.purpose == .catchup, "a catch-up load is labelled catch-up")
        engine.onFirstFrame?()
        engine.onPhase?(.playing)
        await settle()
        session.play(channel(3))
        await settle()
        check(session.loadTimeline?.purpose == .returnToLive, "the live stream of the archive's channel is Return to Live")
        engine.onFirstFrame?()
        engine.onPhase?(.playing)
        await settle()
        check(lines.last?.hasPrefix("purpose=return_live route=transport_stream outcome=completed") == true,
              "Return to Live is timed: \(lines.last ?? "")")

        // A failure, then Retry.
        engine.onPhase?(.failed(.unknown, detail: nil))
        await settle()
        check(session.state == .failed && lines.last?.hasPrefix("purpose=return_live") == true,
              "a completed load is not written twice when the stream later fails")
        session.retry()
        await settle()
        check(session.loadTimeline?.purpose == .retry, "Retry is labelled")
        engine.onPhase?(.failed(.unknown, detail: nil))
        await settle()
        check(lines.last?.hasPrefix("purpose=retry route=transport_stream outcome=failed") == true,
              "a load that fails before playing is written as failed: \(lines.last ?? "")")

        // A live source reset the engine cannot renew in place reloads: a retune.
        session.retry()
        await settle()
        engine.onFirstFrame?()
        engine.onPhase?(.playing)
        await settle()
        engine.onLiveSourceReset?()
        await settle()
        check(session.loadTimeline?.purpose == .retune, "an engine-requested reload is a retune")

        // Stop ends the load being timed.
        session.stop()
        check(lines.last?.hasPrefix("purpose=retune route=transport_stream outcome=stopped") == true,
              "stop closes the timeline: \(lines.last ?? "")")
        check(session.enginesCreated == 1, "one engine across every kind of load")

        // HLS and audio-only routes keep their labels.
        let hls = channel(7, ext: "m3u8")
        session.play(hls)
        await settle()
        check(session.loadTimeline?.route == "hls", "HLS route label")
        session.stop()
    }

    private static func rapidSwitching() async {
        let scheduler = SteppedScheduler()
        let engine = FakeEngine()
        let session = LiveTVPlayerSession(scheduler: scheduler, makeEngine: { engine }, isOtherVideoActive: { false })
        var lines: [String] = []
        session.onLoadTiming = { lines.append($0) }

        // Five taps before anything plays: the last wins.
        for number in 1...5 { session.play(channel(number)) }
        await settle()
        check(session.activeChannelID == "provider-secret:5", "the last tap is the active channel")
        check(engine.maximumOpenConnections == 1, "each switch closes the previous connection before the next opens")
        check(session.enginesCreated == 1, "rapid switching reuses one engine")
        check(lines.count == 4 && lines.allSatisfy { $0.contains("outcome=replaced") },
              "the four superseded loads are written as replaced: \(lines)")
        engine.onFirstFrame?()
        engine.onPhase?(.playing)
        await settle()
        check(session.state == .playing && lines.last?.contains("outcome=completed") == true,
              "the final channel plays and completes")

        // Events the outgoing stream published before the switch are tagged with its generation
        // and cannot start or time the new channel.
        session.play(channel(6))
        await settle()
        engine.onPhase?(.playing)
        engine.onFirstFrame?()
        session.play(channel(7))
        await settle()
        check(session.state == .connecting && session.loadTimeline?.firstFrameAt == nil
              && session.loadTimeline?.motionAt == nil, "the previous channel's late frame and motion are ignored")
        engine.onFirstFrame?()
        engine.onPhase?(.playing)
        await settle()
        check(session.activeChannelID == "provider-secret:7" && session.state == .playing, "latest request wins")
        session.stop()
        check(engine.openConnections == 0, "stop leaves no connection open")
    }

    // MARK: Archive seeks

    private static func archiveSeeks() async {
        let scheduler = SteppedScheduler()
        let engine = FakeEngine()
        let session = LiveTVPlayerSession(scheduler: scheduler, makeEngine: { engine }, isOtherVideoActive: { false })
        session.onLoadTiming = { _ in }
        let show = request(.catchup)
        session.playArchive(channel(1), url: archiveURL(0), request: show)
        await settle()
        engine.onPhase?(.playing)
        await settle()
        engine.position = 300

        // Two 30-second skips before the first lands: the second starts from the first's target.
        engine.holdsSeeks = true
        let first = LiveTVPlaybackPosition.archive(show, enginePosition: session.playbackPosition, now: start.addingTimeInterval(86_400))
        let firstSerial = session.beginArchiveSeek(toEnginePosition: first.skipTarget(by: 30))
        check(session.pendingArchivePosition == 330 && session.playbackPosition == 330,
              "the target shows at once, before the engine answers")
        let firstTask = Task { await session.performArchiveSeek(serial: firstSerial!) }
        await settle()
        let second = LiveTVPlaybackPosition.archive(show, enginePosition: session.playbackPosition, now: start.addingTimeInterval(86_400))
        check(second.skipTarget(by: 30) == 360, "a second skip adds to the first (Build 11 computed 330 again)")
        let secondSerial = session.beginArchiveSeek(toEnginePosition: second.skipTarget(by: 30))!
        let secondTask = Task { await session.performArchiveSeek(serial: secondSerial) }
        await settle()
        engine.releaseSeeks()
        let firstOutcome = await firstTask.value
        let secondOutcome = await secondTask.value
        check(firstOutcome == .superseded && secondOutcome == .landed, "latest seek wins; the older answer is ignored")
        check(session.pendingArchivePosition == nil && session.playbackPosition == 360, "landing hands the position back to the engine")
        engine.holdsSeeks = false

        // A refused seek keeps its target for the re-request; a new load clears it.
        let refusedSerial = session.beginArchiveSeek(toEnginePosition: 4_000)!
        check(await session.performArchiveSeek(serial: refusedSerial) == .refused, "outside what is held: refused")
        check(session.isLatestArchiveSeek(refusedSerial) && session.pendingArchivePosition == 4_000,
              "the target stays on the bar while the re-request is prepared")
        let moved = show.shifted(toProgrammeOffset: 4_030)
        session.playArchive(channel(1), url: archiveURL(7), request: moved)
        engine.position = 0  // the new request plays from its start
        await settle()
        check(session.pendingArchivePosition == nil && !session.isLatestArchiveSeek(refusedSerial),
              "the new request takes over the position")
        check(LiveTVPlaybackPosition.archive(moved, enginePosition: session.playbackPosition, now: start.addingTimeInterval(86_400))
                .programmeOffset == 4_020, "the re-request starts on the target's minute")

        // Before the request's start: refused without asking the engine, shown at the target.
        engine.onPhase?(.playing)
        await settle()
        engine.position = 10
        let seeksBefore = engine.seeks.count
        let backSerial = session.beginArchiveSeek(toEnginePosition: -600)!
        check(LiveTVPlaybackPosition.archive(moved, enginePosition: session.playbackPosition, now: start.addingTimeInterval(86_400))
                .programmeOffset == 3_420, "a target before the request still shows where it is")
        check(await session.performArchiveSeek(serial: backSerial) == .refused && engine.seeks.count == seeksBefore,
              "no engine seek for a position the request does not contain")
        session.abandonArchiveSeek(backSerial)
        check(session.pendingArchivePosition == nil && session.playbackPosition == 10, "an abandoned seek shows the real position")

        // Correct a minute-granularity request only when the held data reaches the target.
        engine.held = 0...25
        let correction = session.beginArchiveSeek(toEnginePosition: 30)!
        check(await session.performArchiveSeek(serial: correction) == .refused
              && session.playbackPosition == 30, "same-minute pending target survives a refusal")
        session.restartArchive(url: archiveURL(8))
        await settle()
        check(session.isLatestArchiveSeek(correction) && session.playbackPosition == 30,
              "the same archive's URL fallback keeps the pending landing")
        engine.held = 0...600
        check(await session.performArchiveSeek(serial: correction) == .landed
              && session.pendingArchivePosition == nil, "retry lands at the requested second")

        let stalled = session.beginArchiveSeek(toEnginePosition: 52)!
        engine.forcedOutcome = .unconfirmed
        // Build 14: an unconfirmed seek is not a landing, but it is no longer silently dropped:
        // its target stays pending for the coordinator to reconcile or re-request.
        check(await session.performArchiveSeek(serial: stalled) == .unconfirmed
              && session.isLatestArchiveSeek(stalled) && session.playbackPosition == 52,
              "timeout is not a landing, and its target waits for recovery")
        session.abandonArchiveSeek(stalled)
        engine.forcedOutcome = nil

        // The old Bool entry point keeps its contract for existing callers.
        check(await session.seekArchive(toEnginePosition: 120) && session.pendingArchivePosition == nil, "held seek")
        check(await session.seekArchive(toEnginePosition: 9_000) == false && session.pendingArchivePosition == nil,
              "a refused seek through the old entry point leaves no pending target")

        // Live is not seekable through the archive path.
        session.play(channel(1))
        await settle()
        check(session.beginArchiveSeek(toEnginePosition: 10) == nil, "no archive seek on live")
        session.stop()
    }

    private static func seekInterruption() async {
        for exit in ["switch", "live", "end"] {
            let scheduler = SteppedScheduler()
            let engine = FakeEngine()
            let session = LiveTVPlayerSession(scheduler: scheduler, makeEngine: { engine }, isOtherVideoActive: { false })
            session.onLoadTiming = { _ in }
            session.controller.onArchiveEvent = { [weak session] event in
                if case .ended = event { session?.play(channel(1)) }
            }
            session.playArchive(channel(1), url: archiveURL(0), request: request(.catchup))
            await settle()
            engine.onPhase?(.playing)
            await settle()
            engine.holdsSeeks = true
            let forward = session.beginArchiveSeek(toEnginePosition: 90)!
            let oldest = Task { await session.performArchiveSeek(serial: forward) }
            await settle()
            let backward = session.beginArchiveSeek(toEnginePosition: 50)!
            let backwards = Task { await session.performArchiveSeek(serial: backward) }
            await settle()
            let scrub = session.beginArchiveSeek(toEnginePosition: 290)!
            let latest = Task { await session.performArchiveSeek(serial: scrub) }
            await settle()
            check(session.playbackPosition == 290, "scrub replaces alternating skips immediately")
            if exit == "end" { engine.onPhase?(.ended) }
            else { session.play(channel(exit == "switch" ? 2 : 1)) }
            await settle()
            engine.releaseSeeks()
            let oldResult = await oldest.value
            let backResult = await backwards.value
            let scrubResult = await latest.value
            check(oldResult == .superseded && backResult == .superseded && scrubResult == .superseded,
                  "no old seek controls the successor after \(exit)")
            check(session.activeArchive == nil && session.pendingArchivePosition == nil, "exit clears seek intent")
            session.stop()
        }
    }

    private static func seekPolicy() {
        check(LiveTVArchiveSeekPolicy.waitsInPlace(target: 330, from: 300), "a short forward skip waits for data")
        check(!LiveTVArchiveSeekPolicy.waitsInPlace(target: 270, from: 300), "backward data is not coming")
        check(!LiveTVArchiveSeekPolicy.waitsInPlace(target: 1_300, from: 300), "a long jump re-requests")
        let shifted = request(.catchup).shifted(toProgrammeOffset: 760)
        check(shifted.startOffset == 720, "archives start on whole minutes")
        check(LiveTVArchiveSeekPolicy.landingCorrection(for: shifted, targetOffset: 760) == 40,
              "a re-request for 12:40 lands at 12:00 and moves 40 s on")
        check(LiveTVArchiveSeekPolicy.landingCorrection(for: shifted, targetOffset: 720.1) == nil,
              "a start within tolerance needs no correction")
        let oddStart = start.addingTimeInterval(40)
        let odd = LiveTVArchiveRequest(kind: .catchup, channelID: "fixture", streamID: 1,
                                       programmeID: "odd", programmeTitle: "Odd", programmeStart: oddStart,
                                       programmeEnd: oddStart.addingTimeInterval(3600))
        let crossedMinute = odd.shifted(toProgrammeOffset: 21)
        check(crossedMinute.requestStart == start.addingTimeInterval(60)
              && LiveTVArchiveSeekPolicy.landingCorrection(for: crossedMinute, targetOffset: 21) == 1,
              "programme timestamps with seconds seek from the containing provider minute")
        check(LiveTVArchiveSeekPolicy.rerequestDebounceSeconds < 0.5 && LiveTVArchiveSeekPolicy.heldRetryDelays.reduce(0, +) < 1.5,
              "waiting costs well under the ~1 s a provider request takes")
        check(request(.catchup, offset: 600).programmeOffset(enginePosition: -900) == 0, "never before the programme")
    }
}
#endif
