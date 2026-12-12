import Foundation
import Observation

/// What the coordinator asks of Live TV. `LiveTVService` is the only production driver; it routes
/// every call through the one Live TV player session and the shared presentation, so Sports Hub
/// never owns a player, an engine or a second session.
@MainActor
protocol KyroSportsPlaybackDriving: AnyObject {
    /// The one Live TV session's state and the channel it is tuned to.
    var sportsPlaybackState: LiveTVPlaybackState { get }
    var sportsPlaybackChannelID: String? { get }
    var sportsAssociationRevision: KyroSportsLiveNowRevision? { get }
    /// The session failed for a reason another channel cannot fix (another app video owns
    /// Picture in Picture). Trying more streams would only fail the same way.
    var sportsPlaybackFailureIsTerminal: Bool { get }
    /// Build 162: the session failed because the provider answered "not found" for the stream.
    var sportsPlaybackFailureIsUnavailableAtSource: Bool { get }
    /// Revalidates the channel against the current catalog. Nil when it is gone or unplayable.
    func sportsResolve(_ channel: LiveTVChannel) -> LiveTVChannel?
    /// Starts or retunes the session without presenting the player.
    func sportsStartPlayback(_ channel: LiveTVChannel)
    /// Shows the channel now playing in Sports Hub's inline player (Build 46). The inline player
    /// expands to the full-screen player and Picture in Picture over the same session.
    func sportsPresentPlayer(_ channel: LiveTVChannel)
    /// Retunes the presented player through its own channel-switch route.
    func sportsRetunePresentedPlayer(_ channel: LiveTVChannel) -> Bool
    func sportsStopPlayback()
    /// What the player measured for the stream now playing (height, frame rate, HDR). Nil until
    /// it knows. Read only after a stream plays; never probes.
    var sportsPlaybackVideoFacts: KyroSportsVideoFacts? { get }
}

extension KyroSportsPlaybackDriving {
    var sportsAssociationRevision: KyroSportsLiveNowRevision? { nil }
    var sportsPlaybackFailureIsUnavailableAtSource: Bool { false }
    var sportsPlaybackVideoFacts: KyroSportsVideoFacts? { nil }
}

/// Build 162: reads the session's privacy-safe failure token ("sourceRefused 404"). Not found
/// and gone mean the provider is not serving that stream now; every other refusal (account,
/// connection limits) stays an ordinary failure.
enum KyroSportsSourceFailure {
    static func isUnavailableAtSource(detail: String?) -> Bool {
        guard let detail else { return false }
        let parts = detail.split(separator: " ")
        guard parts.count == 2, parts[0] == "sourceRefused" else { return false }
        return parts[1] == "404" || parts[1] == "410"
    }
}

/// A stream's standing for the selected event.
enum KyroSportsStreamStatus: Equatable, Sendable {
    /// Credible, not tried yet.
    case untested
    case connecting
    /// Reached actual playback (motion) in this session.
    case verified
    case failed
}

/// The event a Sports Hub playback belongs to and every stream offered for it. Kept for the
/// whole player session, across switches, so Other Streams never re-runs discovery.
struct KyroSportsPlaybackContext: Equatable, Sendable {
    let id: UUID
    let game: KyroSportsGame
    /// Event-specific matches, best first, plus any channel the viewer chose from search.
    private(set) var alternatives: [KyroSportsStreamMatch]
    /// Accepted event matches beyond the initial list, best first. Offered, never tried automatically.
    let overflow: [KyroSportsStreamMatch]
    /// Listed-broadcaster channels with no event evidence. Offered, never tried automatically.
    let broadcasters: [KyroSportsStreamMatch]
    private let rankedManualCandidates: [KyroSportsStreamMatch]
    let associationRevision: KyroSportsLiveNowRevision?
    private(set) var statuses: [String: KyroSportsStreamStatus] = [:]
    /// Failed streams the provider reported as not found. Cleared when one later plays.
    private(set) var unavailableAtSource: Set<String> = []
    var currentChannelID: String?

    init(game: KyroSportsGame, alternatives: [KyroSportsStreamMatch], overflow: [KyroSportsStreamMatch] = [],
         broadcasters: [KyroSportsStreamMatch], rankedManualCandidates: [KyroSportsStreamMatch] = [],
         associationRevision: KyroSportsLiveNowRevision? = nil) {
        id = UUID()
        self.game = game
        self.associationRevision = associationRevision
        var seen = Set<String>()
        self.alternatives = alternatives.filter { seen.insert($0.channel.id).inserted }
        self.overflow = overflow.prefix(KyroSportsStreamMatcher.maximumOverflowMatches)
            .filter { seen.insert($0.channel.id).inserted }
        self.broadcasters = broadcasters.filter { seen.insert($0.channel.id).inserted }
        self.rankedManualCandidates = Array(rankedManualCandidates.prefix(10))
    }

    func status(of channelID: String) -> KyroSportsStreamStatus { statuses[channelID] ?? .untested }

    mutating func setStatus(_ status: KyroSportsStreamStatus, for channelID: String) {
        statuses[channelID] = status
        if status != .failed { unavailableAtSource.remove(channelID) }
    }

    mutating func markFailed(_ channelID: String, unavailableAtSource isUnavailable: Bool) {
        statuses[channelID] = .failed
        if isUnavailable { unavailableAtSource.insert(channelID) } else { unavailableAtSource.remove(channelID) }
    }

    /// Adds a channel picked from channel search so it stays listed after a switch.
    mutating func include(_ match: KyroSportsStreamMatch) {
        guard !alternatives.contains(where: { $0.channel.id == match.channel.id }),
              !overflow.contains(where: { $0.channel.id == match.channel.id }),
              !broadcasters.contains(where: { $0.channel.id == match.channel.id }) else { return }
        alternatives.append(match)
    }

    func match(for channelID: String) -> KyroSportsStreamMatch? {
        alternatives.first { $0.channel.id == channelID }
            ?? overflow.first { $0.channel.id == channelID }
            ?? broadcasters.first { $0.channel.id == channelID }
    }

    /// The player only offers alternatives with strong evidence for this event. Broader leads
    /// and listed networks remain available in event discovery, not as same-content feeds.
    var eventAlternatives: [KyroSportsStreamMatch] {
        (alternatives + overflow).filter {
            $0.channel.id != currentChannelID && $0.isAutoPlayEligible
                && ($0.source == .guide || $0.source == .channelName)
        }
    }

    var eventSwitchRows: [KyroSportsStreamMatch] {
        let current = currentChannelID.flatMap { match(for: $0) }
        return current.map { [$0] + eventAlternatives } ?? eventAlternatives
    }

    /// Already-computed leads, never a reason to retune automatically. Listed networks
    /// without event evidence stay in discovery rather than the in-player switcher.
    var manualSwitchRows: [KyroSportsStreamMatch] {
        var seen = Set(eventSwitchRows.map(\.channel.id))
        return rankedManualCandidates.filter {
            $0.channel.id != currentChannelID && !$0.isAutoPlayEligible
                && ($0.source == .guide || $0.source == .channelName)
                && seen.insert($0.channel.id).inserted
        }
    }

    var hasSwitchableFeeds: Bool { !eventAlternatives.isEmpty || !manualSwitchRows.isEmpty }
}

/// One-tap Sports Hub playback.
///
/// Tap → candidates → try the best one in the existing Live TV session → show the inline player
/// only once a stream actually plays. A failure or a silent stream moves to the next credible
/// candidate, within a fixed number of attempts and a total time budget. Only one session exists,
/// so at most one stream is ever connecting, and a newer tap or Cancel supersedes the attempt.
@MainActor
@Observable
final class KyroSportsPlaybackCoordinator {
    enum Phase: Equatable {
        case idle
        /// Discovering candidates for a tapped event.
        case searching(KyroGameID)
        /// Trying `attempt` (1-based) of `total` before the player is shown.
        case connecting(channelName: String, attempt: Int, total: Int)
        /// This event owns the session: inline, full screen or in Picture in Picture.
        case presented
        /// Nothing credible played. The event's discovery screen takes over.
        case exhausted(KyroSportsGame, KyroSportsStreamMatchResult)
        /// Playback cannot start for a reason that trying other streams will not fix.
        case unavailable(KyroSportsGame, KyroSportsStreamMatchResult, message: String)
    }

    /// A stream that has not moved by then is treated as not working.
    static let attemptTimeoutSeconds: Double = 12
    /// No tap keeps trying for longer than this, whatever is left to try.
    static let totalBudgetSeconds: Double = 30

    private(set) var phase: Phase = .idle
    private(set) var context: KyroSportsPlaybackContext?
    /// Build 165: the playing event's newest score and status, as the Sports Hub already refreshes
    /// it (its feed or its pinned-event refresher). The full-screen player reads this; it starts no
    /// polling of its own.
    private(set) var latestGame: KyroSportsGame?

    /// Records the hub's newest copy of the playing event; other events and unchanged copies are
    /// ignored, so this never invalidates the player for nothing.
    func noteLatestGame(_ game: KyroSportsGame?) {
        guard let game, game.id == context?.game.id, game != latestGame else { return }
        latestGame = game
    }

    /// The playing event with its newest known score, or nil when no event plays.
    var currentGame: KyroSportsGame? {
        guard let context else { return nil }
        return latestGame.flatMap { $0.id == context.game.id ? $0 : nil } ?? context.game
    }

    @ObservationIgnored weak var driver: (any KyroSportsPlaybackDriving)?
    @ObservationIgnored private let scheduler: any LiveTVScheduling
    @ObservationIgnored private var queue: [KyroSportsStreamMatch] = []
    @ObservationIgnored private var attemptNumber = 0
    @ObservationIgnored private var attemptTotal = 0
    @ObservationIgnored private var startedAt: Double = 0
    @ObservationIgnored private var attemptChannelID: String?
    @ObservationIgnored private var attemptTimer: LiveTVTimerHandle?
    @ObservationIgnored private var pendingResult: KyroSportsStreamMatchResult?
    /// Bumps on every start, cancel and attempt, so a late timer or search result is ignored.
    @ObservationIgnored private(set) var generation = 0
    /// Channel the presented player is switching to from Other Streams.
    @ObservationIgnored private var switchingChannelID: String?
    /// The stream the viewer picked on the discovery screen, while it is the latest attempt.
    @ObservationIgnored private var chosenChannelID: String?
    /// Passive playback history for broadcast ranking. Nil in tests that do not check it.
    @ObservationIgnored var health: KyroSportsStreamHealthStore?
    /// The presented session's last state and channel, so only a playing → buffering change counts
    /// as a stall.
    @ObservationIgnored private var lastPresentedState: LiveTVPlaybackState?
    @ObservationIgnored private var lastPresentedChannelID: String?
    @ObservationIgnored private var attemptStartedAt: Double = 0

    init(scheduler: any LiveTVScheduling) {
        self.scheduler = scheduler
    }

    var isBusy: Bool {
        switch phase {
        case .searching, .connecting: true
        case .idle, .presented, .exhausted, .unavailable: false
        }
    }

    /// Whether `gameID` is the event that owns the playing session.
    func isPlaying(_ gameID: KyroGameID) -> Bool {
        phase == .presented && context?.game.id == gameID
    }

    // MARK: Starting and stopping

    /// Discovery is about to run for `game`. Supersedes any attempt in flight.
    @discardableResult
    func beginSearching(_ game: KyroSportsGame) -> Int {
        cancelAttempt(stopPlayback: isConnecting)
        generation &+= 1
        phase = .searching(game.id)
        return generation
    }

    /// Candidates for the search started as `token`. Tries them in order, or hands over to the
    /// discovery screen when none is strong enough to try.
    func start(_ result: KyroSportsStreamMatchResult, for game: KyroSportsGame, token: Int, allowsAutomaticPlayback: Bool) {
        guard token == generation, case .searching(let id) = phase, id == game.id else { return }
        pendingResult = result
        chosenChannelID = nil
        context = KyroSportsPlaybackContext(game: game, alternatives: result.matches,
                                            overflow: result.overflowMatches,
                                            broadcasters: result.possibleBroadcasters,
                                            rankedManualCandidates: result.rankedManualCandidates,
                                            associationRevision: result.associationRevision)
        queue = allowsAutomaticPlayback ? Array(result.autoPlayCandidates.prefix(KyroSportsStreamMatcher.maximumAutoPlayCandidates)) : []
        attemptNumber = 0
        attemptTotal = queue.count
        startedAt = scheduler.now
        guard !queue.isEmpty else {
            phase = .exhausted(game, result)
            return
        }
        tryNext()
    }

    /// Playback cannot start now (Live TV's Picture in Picture would not close). The discovery
    /// screen shows the candidates with `message`. When this follows a stream picked on that
    /// screen, the event's context stays, so streams that already failed are still marked.
    func startUnavailable(_ result: KyroSportsStreamMatchResult, for game: KyroSportsGame, token: Int, message: String) {
        guard token == generation, case .searching(let id) = phase, id == game.id else { return }
        pendingResult = result
        if let context, context.game.id == game.id {
            phase = .unavailable(game, annotated(result, with: context), message: message)
        } else {
            context = nil
            phase = .unavailable(game, result, message: message)
        }
    }

    /// The viewer cancelled, the Sports Hub went away, or the app left the foreground before a
    /// stream played. A player already on screen is left alone.
    func cancel() {
        guard isBusy else { return }
        let wasConnecting = isConnecting
        cancelAttempt(stopPlayback: wasConnecting)
        generation &+= 1
        phase = .idle
        context = nil
    }

    /// The discovery screen was shown or closed; nothing is pending any more.
    func acknowledgeFallback() {
        switch phase {
        case .exhausted, .unavailable:
            phase = .idle
            context = nil
            chosenChannelID = nil
        case .idle, .searching, .connecting, .presented:
            break
        }
    }

    /// The viewer picked a stream on the discovery screen. Plays it through the same route,
    /// keeping the event's other streams for Other Streams in the player.
    func playChosen(_ match: KyroSportsStreamMatch, game: KyroSportsGame, result: KyroSportsStreamMatchResult) {
        cancelAttempt(stopPlayback: isConnecting)
        generation &+= 1
        pendingResult = result
        if context?.game.id != game.id {
            context = KyroSportsPlaybackContext(game: game, alternatives: result.matches,
                                                overflow: result.overflowMatches,
                                                broadcasters: result.possibleBroadcasters,
                                                rankedManualCandidates: result.rankedManualCandidates,
                                                associationRevision: result.associationRevision)
        }
        context?.include(match)
        chosenChannelID = match.channel.id
        queue = [match]
        attemptNumber = 0
        attemptTotal = 1
        startedAt = scheduler.now
        tryNext()
    }

    // MARK: Session events

    /// Re-reads the session. Production wiring calls it on every session state change; tests call
    /// it after changing the fake driver.
    func sessionDidChange() {
        guard let driver else { return }
        if case .connecting = phase, let channelID = attemptChannelID {
            guard driver.sportsPlaybackChannelID == channelID else { return }
            switch driver.sportsPlaybackState {
            case .playing:
                attemptSucceeded(channelID)
            case .failed:
                if driver.sportsPlaybackFailureIsTerminal {
                    stopAsUnavailable("A video is still playing in Picture in Picture. Close it, then try again.")
                } else {
                    attemptFailed(channelID)
                }
            case .stopped:
                // Something else ended the session (sign-out, provider removal).
                cancel()
            case .connecting, .buffering, .paused:
                break
            }
            return
        }
        guard phase == .presented, var context else { return }
        guard let channelID = driver.sportsPlaybackChannelID else { return }
        context.currentChannelID = channelID
        let previous = context.status(of: channelID)
        switch driver.sportsPlaybackState {
        case .playing:
            context.setStatus(.verified, for: channelID)
            // A stream the viewer switched to and watched is remembered for this event.
            if previous != .verified, context.match(for: channelID) != nil {
                health?.recordSuccess(channelID: channelID, startup: nil, video: driver.sportsPlaybackVideoFacts,
                                      chosenFor: switchingChannelID == channelID ? context.game.id.description : nil)
            }
            if switchingChannelID == channelID { switchingChannelID = nil }
        case .failed:
            if context.match(for: channelID) != nil {
                let unavailable = driver.sportsPlaybackFailureIsUnavailableAtSource
                context.markFailed(channelID, unavailableAtSource: unavailable)
                if previous != .failed { health?.recordFailure(channelID: channelID, unavailableAtSource: unavailable) }
            }
            if switchingChannelID == channelID { switchingChannelID = nil }
        case .buffering where previous == .verified && switchingChannelID != channelID
                && lastPresentedState == .playing && lastPresentedChannelID == channelID:
            // A stream that was playing ran dry: kept as a stall in this device's history.
            if context.match(for: channelID) != nil { health?.recordStall(channelID: channelID) }
        case .connecting, .buffering:
            if switchingChannelID == channelID { context.setStatus(.connecting, for: channelID) }
        case .paused, .stopped:
            break
        }
        lastPresentedState = driver.sportsPlaybackState
        lastPresentedChannelID = channelID
        self.context = context
    }

    /// The player closed (not into Picture in Picture or back into the inline player). The event
    /// context ends with it.
    func playerClosed() {
        guard phase == .presented else { return }
        phase = .idle
        context = nil
        switchingChannelID = nil
        lastPresentedState = nil
        lastPresentedChannelID = nil
    }

    /// Live TV played something outside this event (the Live TV tab, Search). Other Streams must
    /// not follow ordinary playback.
    func ordinaryPlaybackStarted() {
        cancelAttempt(stopPlayback: false)
        generation &+= 1
        phase = .idle
        context = nil
        switchingChannelID = nil
    }

    // MARK: Other Streams

    /// Switches the presented player to another stream for this event. Returns false when the
    /// channel no longer resolves; the player keeps its current stream.
    @discardableResult
    func switchTo(_ match: KyroSportsStreamMatch) -> Bool {
        guard phase == .presented, var context, let driver,
              !(context.associationRevision != nil && context.associationRevision != driver.sportsAssociationRevision
                && context.manualSwitchRows.contains(where: { $0.channel.id == match.channel.id })),
              let channel = driver.sportsResolve(match.channel) else { return false }
        context.include(match)
        guard driver.sportsRetunePresentedPlayer(channel) else { return false }
        switchingChannelID = channel.id
        context.currentChannelID = channel.id
        context.setStatus(.connecting, for: channel.id)
        self.context = context
        sessionDidChange()
        return true
    }

    // MARK: Private

    private var isConnecting: Bool {
        if case .connecting = phase { return true }
        return false
    }

    private func tryNext() {
        guard let driver else { return exhaust() }
        attemptTimer?.cancel()
        attemptTimer = nil
        while !queue.isEmpty {
            let remaining = Self.totalBudgetSeconds - (scheduler.now - startedAt)
            guard remaining > 0.5 else { break }
            let match = queue.removeFirst()
            attemptNumber += 1
            guard let channel = driver.sportsResolve(match.channel) else {
                context?.setStatus(.failed, for: match.channel.id)
                continue
            }
            generation &+= 1
            let token = generation
            attemptChannelID = channel.id
            context?.setStatus(.connecting, for: channel.id)
            context?.currentChannelID = channel.id
            phase = .connecting(channelName: channel.name, attempt: attemptNumber, total: attemptTotal)
            attemptTimer = scheduler.schedule(after: min(Self.attemptTimeoutSeconds, remaining)) { [weak self] in
                self?.attemptTimedOut(token: token, channelID: channel.id)
            }
            attemptStartedAt = scheduler.now
            driver.sportsStartPlayback(channel)
            // The session may already have answered (a refused stream fails synchronously).
            sessionDidChange()
            return
        }
        exhaust()
    }

    private func attemptSucceeded(_ channelID: String) {
        attemptTimer?.cancel()
        attemptTimer = nil
        attemptChannelID = nil
        queue = []
        context?.setStatus(.verified, for: channelID)
        health?.recordSuccess(channelID: channelID, startup: scheduler.now - attemptStartedAt,
                              video: driver?.sportsPlaybackVideoFacts,
                              chosenFor: chosenChannelID == channelID ? context?.game.id.description : nil)
        guard let driver, let match = context?.match(for: channelID),
              let channel = driver.sportsResolve(match.channel) else { return exhaust() }
        phase = .presented
        driver.sportsPresentPlayer(channel)
    }

    private func attemptFailed(_ channelID: String) {
        // A timeout reaches here with the session still connecting: not a provider answer.
        let isUnavailable = driver?.sportsPlaybackState == .failed
            && driver?.sportsPlaybackFailureIsUnavailableAtSource == true
        context?.markFailed(channelID, unavailableAtSource: isUnavailable)
        health?.recordFailure(channelID: channelID, unavailableAtSource: isUnavailable)
        attemptChannelID = nil
        tryNext()
    }

    private func attemptTimedOut(token: Int, channelID: String) {
        guard token == generation, isConnecting, attemptChannelID == channelID else { return }
        attemptTimer = nil
        attemptFailed(channelID)
    }

    private func exhaust() {
        attemptTimer?.cancel()
        attemptTimer = nil
        attemptChannelID = nil
        queue = []
        driver?.sportsStopPlayback()
        guard let context, let result = pendingResult else {
            phase = .idle
            return
        }
        phase = .exhausted(context.game, annotated(result, with: context))
    }

    private func stopAsUnavailable(_ message: String) {
        attemptTimer?.cancel()
        attemptTimer = nil
        attemptChannelID = nil
        queue = []
        driver?.sportsStopPlayback()
        guard let context, let result = pendingResult else {
            phase = .idle
            return
        }
        phase = .unavailable(context.game, annotated(result, with: context), message: message)
    }

    /// The discovery screen lists what was tried, so it does not offer a failed stream as new.
    /// Includes channels picked from channel search, which only the context holds, so a pick
    /// that did not play is reported rather than forgotten when the screen comes back.
    private func annotated(_ result: KyroSportsStreamMatchResult, with context: KyroSportsPlaybackContext) -> KyroSportsStreamMatchResult {
        var result = result
        let channelIDs = (result.matches + result.overflowMatches + result.possibleBroadcasters + context.alternatives).map(\.channel.id)
        result.attemptStatuses = Dictionary(channelIDs.map { ($0, context.status(of: $0)) },
                                            uniquingKeysWith: { first, _ in first })
        result.unavailableAtSourceIDs = context.unavailableAtSource
        result.choiceDidNotPlay = chosenChannelID.map { context.status(of: $0) == .failed } ?? false
        return result
    }

    private func cancelAttempt(stopPlayback: Bool) {
        attemptTimer?.cancel()
        attemptTimer = nil
        attemptChannelID = nil
        queue = []
        if stopPlayback { driver?.sportsStopPlayback() }
    }
}

/// Whether discovery may try streams by itself. Build 39: only an event ESPN reports in progress.
/// An upcoming game's channel shows something else now, and a finished one is over, so neither
/// starts playback; the Sports Hub shows them as scores and schedules only.
enum KyroSportsPlaybackPolicy {
    static func allowsAutomaticPlayback(_ game: KyroSportsGame, now: Date) -> Bool {
        KyroSportsPlaybackEligibility.isInProgress(game)
    }
}
