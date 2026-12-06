#if KYRO_LIVETV_FAILURE_HOST_TESTS
import Foundation

// Live TV failure classification: every AetherEngine error kind the engine source declares
// reaches the viewer as a specific message, never "unknown reason". Then the controller path:
// a classified load failure shows that message with Retry, and the catch-up fallback and
// music audio fallback still see the failures they did before.
// The script passes the engine's declared kinds as arguments, read from the checked-out engine.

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
    func load(_ url: URL, generation: Int) { loads.append(url) }
    func pause() {}
    func resume() {}
    func clear(final: Bool) {}
    func recoverLiveSource(_ url: URL, generation: Int) -> Bool { true }
}

@main @MainActor
enum LiveTVPlaybackFailureHostChecks {
    private static var count = 0
    static func check(_ valid: Bool, _ message: String) {
        precondition(valid, message)
        count += 1
    }

    static let live = URL(string: "http://panel.example/live/u/p/9.ts")!

    static func main() {
        let engineKinds = Array(CommandLine.arguments.dropFirst())
        check(engineKinds.count >= 20, "the script passed the engine's declared error kinds (\(engineKinds.count))")
        classification(engineKinds)
        controllerPath()
        print("Live TV playback failures: \(count) checks passed.")
    }

    private static func classification(_ engineKinds: [String]) {
        for kind in engineKinds {
            check(LiveTVPlaybackFailure.classifyEngine(kind: kind, code: nil) != .unknown,
                  "engine kind \(kind) has a specific viewer message")
        }
        let expected: [(String, Int?, LiveTVPlaybackFailure)] = [
            ("storageExhausted", nil, .storageFull),
            ("vodSourceFailed", -5, .streamEnded),
            ("hlsIngestFailed", 3, .itemFailure),
            ("hlsFormatUnsupported", nil, .unsupportedStream),
            ("sourceFabricatesRanges", nil, .unsupportedStream),
            ("audioTrackSwitchFailed", nil, .audioUnavailable),
            // Unchanged mappings.
            ("sourceRefused", 403, .refused),
            ("sourceRefused", 404, .network),
            ("sourceRateLimited", 509, .rateLimited),
            ("audioBridgeProducedNoOutput", nil, .audioUnavailable),
            ("liveReloadNeverReady", nil, .sourceLost),
        ]
        for (kind, code, failure) in expected {
            check(LiveTVPlaybackFailure.classifyEngine(kind: kind, code: code) == failure, "\(kind) → \(failure)")
        }
        check(LiveTVPlaybackFailure.classifyEngine(kind: "notAKindYet", code: nil) == .unknown,
              "a kind the app has not met still falls back to unknown")
        check(LiveTVPlaybackFailure.classifyEngine(kind: nil, code: nil) == .unknown, "no error info stays unknown")

        let storage = LiveTVPlaybackFailure.storageFull.message
        check(storage.localizedCaseInsensitiveContains("storage") && !storage.localizedCaseInsensitiveContains("another channel"),
              "a full device says to free space, not to pick another channel")
        check(LiveTVPlaybackFailure.diagnosticDetail(kind: "storageExhausted", code: 28) == "storageExhausted 28",
              "the diagnostic token keeps the engine kind and code")
    }

    private static func controllerPath() {
        let output = RecordingOutput()
        let controller = LiveTVPlaybackController(scheduler: ManualScheduler())
        controller.output = output

        controller.play(channelID: "p:9", url: live)
        let failure = LiveTVPlaybackFailure.classifyEngine(kind: "storageExhausted", code: 28)
        controller.loadFailed(LiveTVEngineLoadError(failure: failure, detail: "storageExhausted 28"),
                              generation: controller.generation)
        check(controller.state == .failed && controller.canRetry, "a full device fails the start with Retry")
        check(controller.errorMessage == LiveTVPlaybackFailure.storageFull.message
                && controller.failureDetail == "storageExhausted 28",
              "the viewer sees the storage message; diagnostics keep the token")
        controller.retry()
        check(controller.state == .connecting && output.loads.count == 2, "Retry loads the same channel again")

        // Music channels still fall back to audio only on the engine's silent-bridge failure,
        // and not on a failed audio-track switch, which is now classified the same way.
        controller.play(channelID: "p:10", url: live, musicPlayback: .videoWithAudioFallback)
        controller.loadFailed(LiveTVEngineLoadError(failure: .audioUnavailable, detail: "audioTrackSwitchFailed"),
                              generation: controller.generation)
        check(controller.state == .failed && !controller.playsAudioOnly,
              "an audio-track switch failure does not trigger the music audio fallback")
        controller.play(channelID: "p:11", url: live, musicPlayback: .videoWithAudioFallback)
        controller.loadFailed(LiveTVEngineLoadError(failure: .audioUnavailable, detail: "audioBridgeProducedNoOutput"),
                              generation: controller.generation)
        check(controller.state == .connecting && controller.playsAudioOnly,
              "the silent audio bridge still retries as audio only")
    }
}
#endif
