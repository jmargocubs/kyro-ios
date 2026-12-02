#if KYRO_PLAYBACK165_HOST_TESTS
import Foundation

// Build 165: archive playback (catch-up, Start Over, Return to Live) through the real Live TV
// playback controller and session, driven by a fake engine. The engine-free stubs below are the
// same ones Build 129 uses for the full LiveTVModels.swift.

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

@MainActor
private final class ManualScheduler: LiveTVScheduling {
    var now: Double = 0
    func schedule(after seconds: Double, _ action: @escaping @MainActor @Sendable () -> Void) -> LiveTVTimerHandle {
        LiveTVTimerHandle {}
    }
}

@MainActor
private final class RecordingOutput: LiveTVPlaybackOutput {
    var loads: [URL] = []
    var clears = 0
    func load(_ url: URL, generation: Int) { loads.append(url) }
    func pause() {}
    func resume() {}
    func clear(final: Bool) { clears += 1 }
    func recoverLiveSource(_ url: URL, generation: Int) -> Bool { true }
}

@MainActor
private final class FakeEngine: LiveTVEngineDriving {
    var onPhase: ((LiveTVEnginePhase) -> Void)?
    var onLiveSourceReset: (() -> Void)?
    var onSystemInterruption: (() -> Void)?
    var onSystemInterruptionEnded: (() -> Void)?
    var onAudioRouteLost: (() -> Void)?
    private(set) var routes: [LiveTVStreamRoute] = []
    private(set) var urls: [URL] = []
    private(set) var stops = 0
    var position: Double? = 0
    var acceptsSeeks = true
    private(set) var seeks: [Double] = []
    private let events = AsyncStream<LiveTVStreamRoute>.makeStream()
    var loadedRoutes: AsyncStream<LiveTVStreamRoute> { events.stream }

    func load(_ url: URL, route: LiveTVStreamRoute) async throws {
        routes.append(route)
        urls.append(url)
        events.continuation.yield(route)
    }
    func recoverLiveSource() -> Bool { false }
    func play() {}
    func pause() {}
    func stop(final: Bool, releaseAudioSession: Bool) { stops += 1 }
    var playbackPosition: Double? { position }
    func seek(to seconds: Double) async -> Bool {
        seeks.append(seconds)
        return acceptsSeeks
    }
}

@main @MainActor
enum KyroBuild165PlaybackHostChecks {
    private static var count = 0
    static func check(_ valid: Bool, _ message: String) {
        precondition(valid, message)
        count += 1
    }

    static let live = URL(string: "http://panel.example/live/u/p/9.ts")!
    static let archiveURL = URL(string: "http://panel.example/timeshift/u/p/60/2026-12-02:13-00/9.ts")!
    static let phpURL = URL(string: "http://panel.example/streaming/timeshift.php?stream=9")!

    static func request(_ kind: LiveTVArchiveRequest.Kind = .catchup, offset: TimeInterval = 0) -> LiveTVArchiveRequest {
        let start = Date(timeIntervalSince1970: 1_796_320_800)  // 2026-12-02 18:00 UTC
        return LiveTVArchiveRequest(kind: kind, channelID: "p:9", streamID: 9, programmeID: "espn:1",
                                    programmeTitle: "Big Day", programmeStart: start,
                                    programmeEnd: start.addingTimeInterval(3600), startOffset: offset)
    }

    static func main() async throws {
        controllerArchiveRules()
        await sessionArchiveRules()
        positionRules()
        print("Build 165 playback: \(count) checks passed.")
    }

    private static func controllerArchiveRules() {
        let output = RecordingOutput()
        let controller = LiveTVPlaybackController(scheduler: ManualScheduler())
        controller.output = output
        var events: [LiveTVArchiveEvent] = []
        controller.onArchiveEvent = { events.append($0) }

        controller.play(channelID: "p:9", url: live)
        controller.phaseChanged(.playing, generation: controller.generation)
        check(controller.state == .playing && controller.activeArchive == nil, "live plays")
        controller.play(channelID: "p:9", url: live)
        check(output.loads.count == 1, "replaying the live channel stays a no-op")

        let catchup = request()
        controller.play(channelID: "p:9", url: archiveURL, archive: catchup)
        check(output.loads.count == 2 && controller.activeArchive == catchup && controller.state == .connecting,
              "the same channel from its archive is a new tune")
        controller.play(channelID: "p:9", url: archiveURL, archive: catchup)
        check(output.loads.count == 2, "replaying the same archive request is a no-op")
        controller.phaseChanged(.playing, generation: controller.generation)
        controller.phaseChanged(.rebuffering, generation: controller.generation)
        controller.phaseChanged(.playing, generation: controller.generation)
        check(events == [.started(catchup)], "an archive reports started once, at its first motion")
        controller.phaseChanged(.ended, generation: controller.generation)
        check(events.last == .ended(catchup) && controller.state != .failed,
              "an archive that plays to its end finishes, it does not fail")

        // A failure before the first frame asks the session for the other URL form.
        let startOver = request(.startOver)
        var asked: [LiveTVArchiveRequest] = []
        controller.onArchiveStartFailure = { request, _ in
            asked.append(request)
            controller.restartArchive(url: phpURL)
            return true
        }
        controller.play(channelID: "p:9", url: archiveURL, archive: startOver)
        let generation = controller.generation
        controller.phaseChanged(.failed(.refused, detail: "http 404"), generation: generation)
        check(asked == [startOver] && controller.state == .connecting && controller.generation != generation
              && output.loads.last == phpURL && controller.activeArchive == startOver,
              "a refused archive is retried once on the panel's other URL form, keeping the request")
        controller.onArchiveStartFailure = { _, _ in false }
        controller.phaseChanged(.failed(.refused, detail: "http 404"), generation: controller.generation)
        check(controller.state == .failed && controller.canRetry && controller.activeArchive == startOver,
              "when no form is left the failure shows, with Retry, still on the archive")
        controller.retry()
        check(controller.activeArchive == startOver && controller.state == .connecting, "Retry retries the archive")
        controller.phaseChanged(.playing, generation: controller.generation)
        controller.phaseChanged(.failed(.network, detail: nil), generation: controller.generation)
        check(controller.state == .failed, "a failure after playback started is a normal failure")

        controller.play(channelID: "p:9", url: live)
        check(controller.activeArchive == nil && output.loads.last == live, "Return to Live tunes the live stream")
        controller.phaseChanged(.playing, generation: controller.generation)
        controller.phaseChanged(.ended, generation: controller.generation)
        check(controller.state == .failed && controller.errorMessage != nil, "a live stream that ends is still a failure")
        controller.play(channelID: "p:9", url: archiveURL, archive: catchup)
        controller.stop()
        check(controller.activeArchive == nil && controller.state == .stopped, "stop clears the archive")
    }

    private static func sessionArchiveRules() async {
        let engine = FakeEngine()
        let session = LiveTVPlayerSession(scheduler: ManualScheduler(), makeEngine: { engine }, isOtherVideoActive: { false })
        let channel = LiveTVChannel(id: "p:9", guideID: "espn", name: "US: ESPN FHD", streamURL: live,
                                    logoURL: nil, category: "Sports", streamID: 9)
        var routes = engine.loadedRoutes.makeAsyncIterator()
        session.play(channel)
        check(await routes.next() == .transportStream, "live loads the transport stream route")
        session.playArchive(channel, url: archiveURL, request: request(.startOver))
        let route = await routes.next()
        check(route == .archive(durationSeconds: 3600) && engine.urls.last == archiveURL,
              "Start Over loads the archive route with the programme's declared length")
        check(session.enginesCreated == 1 && engine.stops == 2,
              "one engine: the live connection is stopped before the archive one opens")
        let shifted = request(.startOver).shifted(toProgrammeOffset: 1800)
        session.playArchive(channel, url: archiveURL, request: shifted)
        check(await routes.next() == .archive(durationSeconds: 1800), "a shifted request declares only what is left")
        check(session.activeArchive == shifted && session.activeChannelID == channel.id, "the session reports the archive")

        engine.acceptsSeeks = true
        check(await session.seekArchive(toEnginePosition: 120) && engine.seeks.last == 120, "a held seek goes to the engine")
        engine.acceptsSeeks = false
        check(await session.seekArchive(toEnginePosition: 900) == false, "a refused seek reports that a new request is needed")
        check(await session.seekArchive(toEnginePosition: -5) == false && engine.seeks.last == 0, "seeks never go negative")

        session.play(channel)
        check(await routes.next() == .transportStream && session.activeArchive == nil,
              "Return to Live: the session's live replay is not skipped while an archive plays")
        check(await session.seekArchive(toEnginePosition: 10) == false, "live is not seekable through the archive path")
        session.stop()
        check(session.activeArchive == nil, "closing the player ends the archive")
    }

    private static func positionRules() {
        let catchup = request()
        let start = catchup.programmeStart
        let after = start.addingTimeInterval(7200)
        let played = LiveTVPlaybackPosition.archive(catchup, enginePosition: 900, now: after)
        check(played.mode == .catchup && played.programmeOffset == 900 && played.behindLive == nil
              && played.reachableOffset == 3600 && played.isSeekable, "catch-up of a finished programme")
        check(played.skipTarget(by: 10) == 910 && played.skipTarget(by: -1000) == 0
              && played.skipTarget(by: 9_999) == 3595, "skips stay inside the programme")

        let now = start.addingTimeInterval(2704)
        let over = LiveTVPlaybackPosition.archive(request(.startOver), enginePosition: 600, now: now)
        check(over.mode == .startOver && over.behindLive == 2104 && over.behindLiveText == "35:04 behind live",
              "Start Over shows how far behind live")
        check(over.skipTarget(by: 9_999) == 2674, "Start Over never skips into the future")
        let shifted = LiveTVPlaybackPosition.archive(request(.startOver, offset: 1200), enginePosition: 60, now: now)
        check(shifted.programmeOffset == 1260, "a shifted request's engine time maps to programme time")
        let live = LiveTVPlaybackPosition.live(programmeStart: start, programmeEnd: start.addingTimeInterval(3600), now: now)
        check(live.mode == .live && !live.isSeekable && live.behindLive == nil && live.behindLiveText == nil,
              "live is never seekable and never behind")
        check(LiveTVPlaybackPosition.archive(request(.startOver), enginePosition: 2690, now: now).behindLiveText == nil,
              "within 30 s of live it reads as live")
        check(LiveTVArchiveEndAction.resolve(catchup) == .returnToLive, "an archive that ends returns to live")
    }
}
#endif
