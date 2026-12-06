#if os(iOS) || KYRO_LIVETV166_HOST_TESTS
import Foundation

// Ordinary Live TV: each channel's recent playback on this device, used only to order and explain
// a channel's own quality versions (`LiveTVQualityVariants`). Recorded passively from playback the
// viewer started; nothing here opens, probes or retries a stream, and nothing is backed up or sent.
//
// The rules mirror Sports Hub's `KyroSportsStreamHealth` on purpose (two stalls within 2 h or two
// failures within 6 h make a channel unstable until two clean starts follow; two failures with no
// success since, or a recent "not found", make it failing). They are kept separate so the Sports
// ranking file, shared with tvOS, does not change, and so ordinary zapping never evicts the
// history Sports Hub keeps for event feeds.

/// One channel's recent playback.
struct LiveTVChannelHealth: Codable, Equatable, Sendable {
    static let historyLimit = 6
    static let failureMemory: TimeInterval = 6 * 60 * 60
    static let unavailableMemory: TimeInterval = 90 * 60
    static let stallMemory: TimeInterval = 2 * 60 * 60

    var successes: [Date] = []
    var failures: [Date] = []
    var unavailable: [Date] = []
    var stalls: [Date] = []
    var startupMilliseconds: [Int] = []
    var updated = Date.distantPast

    mutating func recordSuccess(at date: Date, startup: TimeInterval?) {
        successes = Array((successes + [date]).suffix(Self.historyLimit))
        if let startup, (0...60).contains(startup) {
            startupMilliseconds = Array((startupMilliseconds + [Int(startup * 1000)]).suffix(Self.historyLimit))
        }
        updated = date
    }

    mutating func recordFailure(at date: Date, unavailableAtSource: Bool) {
        failures = Array((failures + [date]).suffix(Self.historyLimit))
        if unavailableAtSource { unavailable = Array((unavailable + [date]).suffix(Self.historyLimit)) }
        updated = date
    }

    mutating func recordStall(at date: Date) {
        stalls = Array((stalls + [date]).suffix(Self.historyLimit))
        updated = date
    }

    /// Two failures within six hours with no success since, or a recent "not found".
    func isFailing(at now: Date) -> Bool {
        let lastSuccess = successes.max() ?? .distantPast
        let recent = failures.filter { $0 > lastSuccess && now.timeIntervalSince($0) < Self.failureMemory }
        let refused = unavailable.contains { $0 > lastSuccess && now.timeIntervalSince($0) < Self.unavailableMemory }
        return recent.count >= 2 || refused
    }

    /// Plays, but does not hold up. Unknown history is never unstable.
    func isUnstable(at now: Date) -> Bool {
        let recentStalls = stalls.filter { now.timeIntervalSince($0) < Self.stallMemory }
        let recentFailures = failures.filter { now.timeIntervalSince($0) < Self.failureMemory }
        guard recentStalls.count >= 2 || recentFailures.count >= 2,
              let lastProblem = (recentStalls + recentFailures).max() else { return false }
        return successes.filter { $0 > lastProblem }.count < 2
    }

    var medianStartupMilliseconds: Int? {
        guard !startupMilliseconds.isEmpty else { return nil }
        return startupMilliseconds.sorted()[startupMilliseconds.count / 2]
    }
}

/// What history says about one version, for its row and its place in the list.
extension LiveTVChannelReliability {
    init(_ health: LiveTVChannelHealth?, now: Date) {
        guard let health else { self = .unknownOrHealthy; return }
        if health.isFailing(at: now) { self = .failing }
        else if health.isUnstable(at: now) { self = .unstable }
        else { self = .unknownOrHealthy }
    }

}

/// Turns the session's state changes into history events. Pure, so the rules are host-tested.
struct LiveTVChannelHealthRecorder: Equatable {
    enum Event: Equatable {
        case success(channelID: String, startup: TimeInterval?)
        case failure(channelID: String, unavailableAtSource: Bool)
        case stall(channelID: String)
    }

    private var channelID: String?
    private var tuneID: Int?
    private var lastState: LiveTVPlaybackState = .stopped
    private var connectingSince: TimeInterval?
    private var played = false
    private var failed = false
    private var wasExcluded = false

    /// `uptime` is a monotonic clock. Catch-up, sports, radio handoffs and local refusals
    /// are excluded from linear channel history.
    mutating func observe(state: LiveTVPlaybackState, channelID: String?, tuneID: Int? = nil,
                          excluded: Bool, unavailableAtSource: Bool, uptime: TimeInterval) -> Event? {
        defer { lastState = state }
        guard let channelID, state != .stopped else {
            self.channelID = nil; connectingSince = nil; played = false; failed = false
            return nil
        }
        if channelID != self.channelID || tuneID != self.tuneID || wasExcluded
            || (lastState == .failed && state == .connecting) {
            // A new channel, or Retry after a failure: a new start.
            self.channelID = channelID; connectingSince = nil; played = false; failed = false
            self.tuneID = tuneID
        }
        wasExcluded = excluded
        if excluded { return nil }
        switch state {
        case .connecting:
            if !played, connectingSince == nil { connectingSince = uptime }
            return nil
        case .playing:
            guard !played else { return nil }
            played = true
            return .success(channelID: channelID, startup: connectingSince.map { max(0, uptime - $0) })
        case .buffering:
            return played && lastState == .playing ? .stall(channelID: channelID) : nil
        case .failed:
            guard !failed else { return nil }
            failed = true
            return .failure(channelID: channelID, unavailableAtSource: unavailableAtSource)
        case .paused, .stopped:
            return nil
        }
    }
}

/// Keeps the history on this device only. Bounded, never backed up, never sent anywhere.
@MainActor
final class LiveTVChannelHealthStore {
    static let shared = LiveTVChannelHealthStore()
    static let defaultsKey = "kyro.livetv.channelHealth.v1"
    static let channelLimit = 300

    private let defaults: UserDefaults
    private let now: () -> Date
    private(set) var channels: [String: LiveTVChannelHealth]

    init(defaults: UserDefaults = .standard, now: @escaping () -> Date = Date.init) {
        self.defaults = defaults
        self.now = now
        channels = defaults.data(forKey: Self.defaultsKey)
            .flatMap { try? JSONDecoder().decode([String: LiveTVChannelHealth].self, from: $0) } ?? [:]
    }

    func record(_ event: LiveTVChannelHealthRecorder.Event) {
        let date = now()
        switch event {
        case .success(let id, let startup): channels[id, default: .init()].recordSuccess(at: date, startup: startup)
        case .failure(let id, let unavailable):
            channels[id, default: .init()].recordFailure(at: date, unavailableAtSource: unavailable)
        case .stall(let id): channels[id, default: .init()].recordStall(at: date)
        }
        if channels.count > Self.channelLimit {
            let keep = channels.sorted { $0.value.updated > $1.value.updated }.prefix(Self.channelLimit)
            channels = Dictionary(uniqueKeysWithValues: keep.map { ($0.key, $0.value) })
        }
        if let data = try? JSONEncoder().encode(channels) { defaults.set(data, forKey: Self.defaultsKey) }
    }

    func reliability(of channelIDs: [String]) -> [String: LiveTVChannelReliability] {
        let date = now()
        return Dictionary(uniqueKeysWithValues: Set(channelIDs).map { ($0, LiveTVChannelReliability(channels[$0], now: date)) })
    }
}
#endif
