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

        // A channel presented by the app-shell cover starts at the tap; list and guide covers, and a
        // cover reopening a catch-up programme, still wait for the cover.
        check(LiveTVStartupTrace.startsBeforeCover(shellCover: true, keepsArchive: false), "shell cover starts at the tap")
        check(!LiveTVStartupTrace.startsBeforeCover(shellCover: false, keepsArchive: false), "list and guide covers wait")
        check(!LiveTVStartupTrace.startsBeforeCover(shellCover: true, keepsArchive: true), "catch-up continuity wins")
        let early = LiveTVStartupTrace(channelID: "p:2", backend: "sqlite", store: store)
        early.record(LiveTVStartupTrace.startedBeforeCoverEvent)
        early.record("player_initialization_requested")
        early.record("player_engine_ready", detail: "engine_cold")
        early.record("playing_motion_ready")
        store.flush()
        let earlyLine = store.read().last.map { LiveTVStartupTrace.journalState($0, kind: .fresh, beforeCover: true) } ?? ""
        check(earlyLine.hasSuffix(" before_cover=1") && earlyLine.contains("outcome=completed"),
              "an early start is marked in the journal: \(earlyLine)")
        check(!failedLine.contains("before_cover"), "an ordinary start carries no marker")
        let phases = LiveTVStartupTrace.EngineTiming(route: .archive(durationSeconds: 13_579),
                                                      stopMS: 12.4, dispatchMS: 3.8)
        let phasedLine = completed.map {
            LiveTVStartupTrace.journalState($0, kind: .channelSwitch, beforeCover: true, engineTiming: phases)
        } ?? ""
        check(phasedLine.hasSuffix(" route=archive stop_call_ms=12 load_dispatch_ms=4 before_cover=1"),
              "teardown call and task dispatch are separate from ready time")
        check(!phasedLine.contains("13579") && !phasedLine.contains("secret"), "no archive length or channel identity")
        let pendingDispatch = LiveTVStartupTrace.EngineTiming(route: .hls, stopMS: 5)
        let dispatchLine = failed.map {
            LiveTVStartupTrace.journalState($0, kind: .fresh, engineTiming: pendingDispatch)
        } ?? ""
        check(dispatchLine.hasSuffix(" route=hls stop_call_ms=5 load_dispatch_ms=na"),
              "a superseded tune has no invented load dispatch timing")

        // The service wiring: only `.present` from the shell under unified navigation starts early,
        // and the cover's task does not ask again for a start that is still the session's.
        let service = (try? String(contentsOfFile: "iosApp/iosApp/LiveTV/LiveTVService.swift", encoding: .utf8)) ?? ""
        check(service.contains("shellCover: presenter == .shell && KyroUnifiedNavigation.isActive"),
              "early start is limited to the unified shell cover")
        let pending = LiveTVEarlyCoverStart(channelID: "p:2", epoch: 4, tuneID: 8)
        check(pending.matches(channelID: "p:2", epoch: 4), "the matching cover claims the attempt, including refusal")
        check(!pending.matches(channelID: "p:3", epoch: 5) && !pending.matches(channelID: "p:2", epoch: 5),
              "a rapid switch or reselect cannot claim an earlier attempt")
        check(pending.ownsTune(channelID: "p:2", tuneID: 8, isArchive: false),
              "an unclaimed current tune can be stopped")
        check(!pending.ownsTune(channelID: "p:2", tuneID: 9, isArchive: false)
              && !pending.ownsTune(channelID: "p:2", tuneID: 8, isArchive: true),
              "expiration cannot stop a newer tune or an archive")
        print("Live TV startup timing: \(count) checks passed.")
    }
}
#endif
