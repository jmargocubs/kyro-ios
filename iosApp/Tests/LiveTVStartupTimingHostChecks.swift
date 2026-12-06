#if KYRO_LIVETV_STARTUP_TIMING_HOST_TESTS
import Foundation

// Live TV start and channel-switch timing: the real `LiveTVStartupTrace` journals one
// `startup_timing` line per selection, saying whether it was a channel switch, with timing only
// (no channel, stream or provider identity), so a device journal can be compared with the Build
// 160 baseline (median 1.6 s, 90th percentile 4.0 s).

enum KyroPerformanceDiagnostics {
    static func playbackBuffering(_ isBuffering: Bool) {}
}

final class AetherLiveTVEngine {
    func prepareRuntimeDiagnostics(sessionID: UUID, generation: Int, route: LiveTVStreamRoute) {}
}

@main
enum LiveTVStartupTimingHostChecks {
    private static var count = 0
    static func check(_ valid: Bool, _ message: String) {
        precondition(valid, message)
        count += 1
    }

    static func main() {
        let suite = "kyro.startup.timing.\(UUID().uuidString)"
        let store = PlaybackDiagnosticsStore(defaults: UserDefaults(suiteName: suite)!)

        let switching = LiveTVStartupTrace(channelID: "provider:secret-channel", backend: "sqlite",
                                           kind: .channelSwitch, store: store)
        switching.record("player_initialization_requested")
        switching.record("player_engine_ready", detail: "engine_warm")
        switching.record("playing_motion_ready")
        store.flush()
        let completed = store.read().last
        check(completed?.outcome == .completed && completed?.engine == "warm", "a switch that plays completes")
        let line = completed.map { LiveTVStartupTrace.journalState($0, kind: .channelSwitch) } ?? ""
        check(line.hasPrefix("outcome=completed kind=switch engine=warm "), "the journal line names a warm switch: \(line)")
        check(line.contains("total_ms=") && !line.contains("total_ms=na") && line.contains("request_to_ready_ms="),
              "a completed start carries its timings")
        check(!line.contains("secret") && !line.contains("provider:"), "no channel or provider identity")

        let fresh = LiveTVStartupTrace(channelID: "p:1", backend: "sqlite", store: store)
        check(fresh.kind == .fresh, "a start with nothing playing is fresh by default")
        fresh.record("playback_failed")
        store.flush()
        let failed = store.read().last
        let failedLine = failed.map { LiveTVStartupTrace.journalState($0, kind: fresh.kind) } ?? ""
        check(failedLine.hasPrefix("outcome=failed kind=fresh ") && failedLine.hasSuffix("total_ms=na"),
              "a failed start says so, with no total: \(failedLine)")

        fresh.finish(.completed)
        store.flush()
        check(store.read().count == 2 && store.read().last?.outcome == .failed,
              "one record per trace, and a finished trace is not overwritten")
        check(LiveTVStartupTrace.Kind.sports.rawValue == "sports", "Sports Hub attempts are labelled")
        print("Live TV startup timing: \(count) checks passed.")
    }
}
#endif
