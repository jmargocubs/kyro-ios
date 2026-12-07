#if KYRO_PLAYBACK166_HOST_TESTS
import Foundation

// Build 166: one-tap catch-up, archive-to-archive, quality switches during archive playback,
// Return to Live and seeking, through the real Live TV playback controller and session with a
// fake engine (the same engine-free stubs as Build 165).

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
private final class FakeEngine: LiveTVEngineDriving {
    var onPhase: ((LiveTVEnginePhase) -> Void)?
    var onLiveSourceReset: (() -> Void)?
    var onSystemInterruption: (() -> Void)?
    var onSystemInterruptionEnded: (() -> Void)?
    var onAudioRouteLost: (() -> Void)?
    private(set) var urls: [URL] = []
    private(set) var stops = 0
    /// Open provider connections: a load opens one, a stop closes it.
    private(set) var openConnections = 0
    private(set) var maximumOpenConnections = 0
    var position: Double? = 0
    var acceptsSeeks = true
    private(set) var seeks: [Double] = []
    private let events = AsyncStream<LiveTVStreamRoute>.makeStream()
    var loadedRoutes: AsyncStream<LiveTVStreamRoute> { events.stream }

    func load(_ url: URL, route: LiveTVStreamRoute) async throws {
        urls.append(url)
        openConnections += 1
        maximumOpenConnections = max(maximumOpenConnections, openConnections)
        events.continuation.yield(route)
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
        return acceptsSeeks
    }
}

@main @MainActor
enum KyroBuild166PlaybackHostChecks {
    private static var count = 0
    static func check(_ valid: Bool, _ message: String) {
        precondition(valid, message)
        count += 1
    }

    static let fhdLive = URL(string: "http://panel.example/live/u/p/9.ts")!
    static let sdLive = URL(string: "http://panel.example/live/u/p/10.ts")!
    static func archiveURL(_ stream: Int, _ minute: Int) -> URL {
        URL(string: "http://panel.example/timeshift/u/p/60/2026-12-02:13-\(String(format: "%02d", minute))/\(stream).ts")!
    }

    static func request(_ id: String, start: Date, kind: LiveTVArchiveRequest.Kind = .catchup,
                        channel: String = "p:9", stream: Int = 9) -> LiveTVArchiveRequest {
        LiveTVArchiveRequest(kind: kind, channelID: channel, streamID: stream, programmeID: id, programmeTitle: id,
                             programmeStart: start, programmeEnd: start.addingTimeInterval(7200))
    }

    static func main() async throws {
        await oneTapFlows()
        print("Build 166 playback: \(count) checks passed.")
    }

    private static func oneTapFlows() async {
        let engine = FakeEngine()
        let session = LiveTVPlayerSession(scheduler: ManualScheduler(), makeEngine: { engine }, isOtherVideoActive: { false })
        let fhd = LiveTVChannel(id: "p:9", guideID: "espn", name: "US: ESPN FHD", streamURL: fhdLive,
                                logoURL: nil, category: "Sports", streamID: 9)
        let sd = LiveTVChannel(id: "p:10", guideID: "espn", name: "US: ESPN", streamURL: sdLive,
                               logoURL: nil, category: "Sports", streamID: 10)
        var routes = engine.loadedRoutes.makeAsyncIterator()
        let start = Date(timeIntervalSince1970: 1_796_320_800)  // 2026-12-02 18:00 UTC

        session.play(fhd)
        check(await routes.next() == .transportStream && session.activeArchive == nil, "live plays")

        // Live → archive: one tap on an earlier programme.
        let game = request("game", start: start)
        session.playArchive(fhd, url: archiveURL(9, 0), request: game)
        check(await routes.next() == .archive(durationSeconds: 7200) && session.activeArchive == game,
              "live to archive: the programme plays through the same session")
        check(engine.maximumOpenConnections == 1 && session.enginesCreated == 1,
              "the live connection closed before the archive opened; one engine")

        // Full screen / PiP restore over the archive keeps it (the service asks first).
        check(LiveTVArchiveContinuity.keepsArchive(presentedChannelID: fhd.id, activeChannelID: session.activeChannelID,
                                                   activeArchive: session.activeArchive, state: session.state),
              "a presented surface over the archive would keep it")

        // Archive → archive: another earlier programme replaces it.
        let news = request("news", start: start.addingTimeInterval(-7200))
        session.playArchive(fhd, url: archiveURL(9, 0), request: news)
        check(await routes.next() == .archive(durationSeconds: 7200) && session.activeArchive == news
              && session.activeArchive != game, "archive to archive: the selected programme replaces the previous one")
        check(engine.maximumOpenConnections == 1, "still one provider connection")

        // Seeking inside the archive.
        engine.acceptsSeeks = true
        check(await session.seekArchive(toEnginePosition: 1800) && engine.seeks.last == 1800, "a held seek moves in place")
        engine.acceptsSeeks = false
        check(await session.seekArchive(toEnginePosition: 5000) == false, "an unheld seek asks for a new request")

        // Repeated and alternating requests execute in caller order and clamp negatives before
        // reaching the engine; a refusal is not success and is available to the provider fallback.
        engine.acceptsSeeks = true
        for target in [1810.0, 1820.0, 1810.0, 1830.0] {
            check(await session.seekArchive(toEnginePosition: target), "rapid archive seek is accepted")
        }
        check(Array(engine.seeks.suffix(4)) == [1810, 1820, 1810, 1830], "alternating directions retain exact requested targets")
        engine.acceptsSeeks = false
        check(await session.seekArchive(toEnginePosition: 1840) == false, "refused seek never reports success")

        // Quality switch during the archive: same programme, same minute, other version's stream.
        engine.position = 1_234
        let position = LiveTVPlaybackPosition.archive(news, enginePosition: session.playbackPosition, now: start.addingTimeInterval(86_400))
        let moved = news.retargeted(channelID: sd.id, streamID: 10, programmeOffset: position.programmeOffset)
        session.playArchive(sd, url: archiveURL(10, 20), request: moved)
        check(await routes.next() == .archive(durationSeconds: 7200 - 1200), "the version loads the rest of the programme")
        check(session.activeChannelID == sd.id && session.activeArchive?.programmeID == "news"
              && session.activeArchive?.startOffset == 1200 && engine.urls.last == archiveURL(10, 20),
              "the archive stays on the same programme at the same minute; never live")
        check(LiveTVPlaybackPosition.archive(moved, enginePosition: 34, now: start.addingTimeInterval(86_400)).programmeOffset == 1234,
              "the moved request's engine time maps back to the same programme second")
        check(engine.maximumOpenConnections == 1, "a version switch never opens two connections")

        // Return to Live on the version now playing.
        session.play(sd)
        check(await routes.next() == .transportStream && session.activeArchive == nil && session.activeChannelID == sd.id,
              "Return to Live restores the live stream of the version playing")
        session.play(sd)
        check(engine.urls.count == 5, "replaying live is still a no-op")

        // Quality switch while live is a plain tune of the other version.
        session.play(fhd)
        check(await routes.next() == .transportStream && session.activeChannelID == fhd.id && session.activeArchive == nil,
              "a live quality switch tunes the other version live")

        // Start Over keeps the playing programme distinct from the next one airing.
        let startOver = request("now", start: start, kind: .startOver)
        session.playArchive(fhd, url: archiveURL(9, 0), request: startOver)
        _ = await routes.next()
        check(session.activeArchive?.kind == .startOver && session.activeArchive?.programmeID == "now",
              "Start Over is its own archive request")
        session.stop()
        check(session.activeArchive == nil && engine.openConnections == 0, "closing ends the archive and the connection")
    }
}
#endif
