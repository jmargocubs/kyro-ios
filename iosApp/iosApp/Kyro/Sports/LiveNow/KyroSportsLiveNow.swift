import Foundation
import Observation
import CryptoKit

// Build 39 (Phase S9): Live Now is where Sports Hub plays sports.
//
// An event appears in Live Now only when ESPN reports it in progress AND the local stream matcher
// found at least one strong event-specific channel or guide match for it (the same evidence the
// Build 38 one-tap flow tries automatically). Population is metadata only: nothing here owns a
// player, starts a stream or touches the network. A tap still proves a stream plays.

/// What a Live Now match was computed against. A new catalog or guide generation makes every
/// cached match stale.
struct KyroSportsLiveNowRevision: Hashable, Sendable {
    let providerID: UUID
    let catalogRevision: Int
    let guideGeneration: Int
}

/// Local, explicit confirmations only. These are preferences among advisory rows, never
/// playback evidence. Persistent bytes contain only a salted digest, date and reason code.
@MainActor
@Observable
final class KyroSportsManualLearning {
    enum EvidenceGap: String, Codable { case missingGuide, staleGuide, insufficientEventEvidence }
    private struct Entry: Codable {
        let date: Date
        let gap: EvidenceGap
    }

    static let lifetime: TimeInterval = 6 * 3_600
    static let capacity = 48
    static let defaultsKey = "kyro.ios.sportsManualLearning.v1"
    private static let saltKey = "kyro.ios.sportsManualLearning.salt.v1"
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let salt: UUID
    private var entries: [String: Entry]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let salt = defaults.string(forKey: Self.saltKey).flatMap(UUID.init(uuidString:)) ?? UUID()
        self.salt = salt
        defaults.set(salt.uuidString, forKey: Self.saltKey)
        entries = [:]
        if let data = defaults.data(forKey: Self.defaultsKey), data.count <= 32_768,
           let decoded = try? JSONDecoder().decode([String: Entry].self, from: data), decoded.count <= Self.capacity {
            entries = decoded.filter { (0..<Self.lifetime).contains(Date().timeIntervalSince($0.value.date)) }
            persist()
        }
    }

    private func key(_ match: KyroSportsStreamMatch, game: KyroSportsGame, provider: UUID) -> String {
        let parts = [salt.uuidString, provider.uuidString, game.id.description,
                     KyroSportsPlaybackEligibility.signature(of: game), match.channel.id]
        let payload = parts.map { "\($0.utf8.count):\($0)" }.joined()
        return SHA256.hash(data: Data(payload.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private func isAdvisory(_ match: KyroSportsStreamMatch) -> Bool {
        !match.isAutoPlayEligible && (match.source == .guide || match.source == .channelName)
    }

    func isConfirmed(_ match: KyroSportsStreamMatch, game: KyroSportsGame, provider: UUID, now: Date = .now) -> Bool {
        guard isAdvisory(match), let entry = entries[key(match, game: game, provider: provider)] else { return false }
        return (0..<Self.lifetime).contains(now.timeIntervalSince(entry.date))
    }

    func confirm(_ match: KyroSportsStreamMatch, game: KyroSportsGame, provider: UUID,
                 gap: EvidenceGap, now: Date = .now) {
        guard game.status.isLive, isAdvisory(match) else { return }
        let digest = key(match, game: game, provider: provider)
        entries = entries.filter { (0..<Self.lifetime).contains(now.timeIntervalSince($0.value.date)) }
        if entries[digest] == nil, entries.count >= Self.capacity,
           let oldest = entries.min(by: { ($0.value.date, $0.key) < ($1.value.date, $1.key) })?.key {
            entries.removeValue(forKey: oldest)
        }
        entries[digest] = Entry(date: now, gap: gap)
        persist()
    }

    func forget(_ match: KyroSportsStreamMatch, game: KyroSportsGame, provider: UUID) {
        entries.removeValue(forKey: key(match, game: game, provider: provider))
        persist()
    }

    func clear() { entries.removeAll(); persist() }

    func counts(now: Date = .now) -> [EvidenceGap: Int] {
        entries.values.reduce(into: [:]) { counts, entry in
            if (0..<Self.lifetime).contains(now.timeIntervalSince(entry.date)) { counts[entry.gap, default: 0] += 1 }
        }
    }

    func rank(_ rows: [KyroSportsStreamMatch], game: KyroSportsGame, provider: UUID, now: Date = .now) -> [KyroSportsStreamMatch] {
        let partition = rows.reduce(into: (confirmed: [KyroSportsStreamMatch](), other: [KyroSportsStreamMatch]())) {
            if isConfirmed($1, game: game, provider: provider, now: now) { $0.confirmed.append($1) }
            else { $0.other.append($1) }
        }
        return partition.confirmed + partition.other
    }

    private func persist() {
        if entries.isEmpty { defaults.removeObject(forKey: Self.defaultsKey) }
        else if let bytes = try? JSONEncoder().encode(entries) { defaults.set(bytes, forKey: Self.defaultsKey) }
    }
}

/// Caches lookup inputs, not ranked matches. A scheduled event can never supply a
/// playback decision; a live tap still runs all current evidence/ranking gates.
struct KyroSportsUpcomingLookupCache<Value> {
    static var maximumTargets: Int { 6 }
    static var horizon: TimeInterval { 48 * 60 * 60 }
    private struct Entry {
        let signature: String
        let warmedAt: Date
        let start: Date
        let value: Value
    }
    private var revision: KyroSportsLiveNowRevision?
    private var entries: [KyroGameID: Entry] = [:]

    static func targets(in games: [KyroSportsGame], now: Date) -> [KyroSportsGame] {
        games.filter {
            guard $0.status.isScheduled, !$0.isStartTimeTBD, let start = $0.startTime else { return false }
            return (0...horizon).contains(start.timeIntervalSince(now))
        }.sorted {
            ($0.startTime ?? .distantFuture, $0.id.description) < ($1.startTime ?? .distantFuture, $1.id.description)
        }.prefix(maximumTargets).map { $0 }
    }

    mutating func value(for game: KyroSportsGame, revision: KyroSportsLiveNowRevision,
                        now: Date) -> Value? {
        synchronize(revision)
        guard game.status.isScheduled || game.status.isLive,
              let entry = entries[game.id], Self.isFresh(entry, now: now),
              entry.signature == KyroSportsPlaybackEligibility.signature(of: game) else { return nil }
        return entry.value
    }

    mutating func store(_ value: Value, for game: KyroSportsGame, revision: KyroSportsLiveNowRevision, now: Date) {
        synchronize(revision)
        guard !Self.targets(in: [game], now: now).isEmpty else { return }
        entries = entries.filter { Self.isFresh($0.value, now: now) }
        if entries[game.id] == nil, entries.count >= Self.maximumTargets,
           let oldest = entries.min(by: { $0.value.warmedAt < $1.value.warmedAt })?.key {
            entries.removeValue(forKey: oldest)
        }
        guard let start = game.startTime else { return }
        entries[game.id] = Entry(signature: KyroSportsPlaybackEligibility.signature(of: game), warmedAt: now,
                                 start: start, value: value)
    }

    private static func isFresh(_ entry: Entry, now: Date) -> Bool {
        guard entry.warmedAt <= now else { return false }
        let untilStart = entry.start.timeIntervalSince(now)
        let lifetime: TimeInterval = untilStart <= 15 * 60 ? 60 : untilStart <= 2 * 3600 ? 5 * 60 : 30 * 60
        return now.timeIntervalSince(entry.warmedAt) < lifetime
    }

    private mutating func synchronize(_ current: KyroSportsLiveNowRevision) {
        guard revision != current else { return }
        revision = current
        entries.removeAll(keepingCapacity: true)
    }
}

/// Provider-independent projection used by the 48-hour entry point. It only includes
/// timestamped scheduled events; stale, unknown and time-TBD rows stay in their normal schedule.
enum KyroSportsUpcomingDiscovery {
    static let horizon: TimeInterval = 48 * 60 * 60
    static let visibleLimit = 8

    static func events(in games: [KyroSportsGame], now: Date,
                       horizon: TimeInterval = KyroSportsUpcomingDiscovery.horizon) -> [KyroSportsGame] {
        var seen = Set<KyroGameID>()
        return games.filter { game in
            guard game.status == .scheduled, !game.isStartTimeTBD,
                  let start = game.startTime, start > now, start.timeIntervalSince(now) <= horizon,
                  seen.insert(game.id).inserted else { return false }
            return true
        }.sorted {
            ($0.startTime ?? .distantFuture, $0.id.description) < ($1.startTime ?? .distantFuture, $1.id.description)
        }
    }
}

/// Upcoming discovery is presentation evidence, not playback authority. Only a fresh,
/// event-specific guide entry with the matcher's strict event gates is called expected.
struct KyroSportsUpcomingBroadcastRow: Identifiable, Sendable {
    enum Evidence: Equatable, Sendable { case expectedInGuide, unconfirmed }
    let match: KyroSportsStreamMatch
    let evidence: Evidence
    var id: String { match.id }
}

enum KyroSportsUpcomingBroadcastPolicy {
    static let maximumRows = 12

    static func rows(from result: KyroSportsStreamMatchResult) -> [KyroSportsUpcomingBroadcastRow] {
        let exact = result.matches + result.overflowMatches
        let expected = exact.filter {
            guard case .guide = $0.source else { return false }
            return $0.program != nil && !$0.isStale && $0.isAutoPlayEligible
        }
        var seen = Set(expected.map(\.id))
        let tentative = (result.rankedManualCandidates + exact + result.possibleBroadcasters).filter { match in
            guard seen.insert(match.id).inserted else { return false }
            if case .manual = match.source { return false }
            return true
        }.prefix(maximumRows)
        return expected.prefix(maximumRows).map {
            KyroSportsUpcomingBroadcastRow(match: $0, evidence: .expectedInGuide)
        } + tentative.map {
            KyroSportsUpcomingBroadcastRow(match: $0, evidence: .unconfirmed)
        }
    }
}

/// Process-local association cache. Shorter lived than the UI's discovery badges because it
/// supplies a tap's playback queue. Holds only bounded results, never writes provider data.
struct KyroSportsAssociationCache {
    static let capacity = 48
    static let lifetime: TimeInterval = 30
    private struct Entry {
        let signature: String
        let ranking: KyroSportsRankingInput
        let stored: Date
        let expires: Date
        let result: KyroSportsStreamMatchResult
    }
    private var scope: KyroSportsLiveNowRevision?
    private var entries: [KyroGameID: Entry] = [:]

    mutating func read(_ game: KyroSportsGame, scope: KyroSportsLiveNowRevision,
                       ranking: KyroSportsRankingInput, now: Date) -> KyroSportsStreamMatchResult? {
        resetIfNeeded(scope)
        guard game.status.isLive, let entry = entries[game.id], entry.stored <= now, now < entry.expires,
              entry.signature == KyroSportsPlaybackEligibility.signature(of: game), entry.ranking == ranking else { return nil }
        return entry.result
    }

    mutating func store(_ result: KyroSportsStreamMatchResult, game: KyroSportsGame,
                        scope: KyroSportsLiveNowRevision, ranking: KyroSportsRankingInput, now: Date) {
        resetIfNeeded(scope)
        guard game.status.isLive, !result.indexWasCancelled else { return }
        let programmeEnd = result.autoPlayCandidates.compactMap { $0.program?.end }.min()
        let expires = min(now.addingTimeInterval(Self.lifetime), programmeEnd ?? .distantFuture)
        guard now < expires else { return }
        entries = entries.filter { $0.value.expires > now }
        if entries[game.id] == nil, entries.count >= Self.capacity,
           let oldest = entries.min(by: { $0.value.stored < $1.value.stored })?.key { entries.removeValue(forKey: oldest) }
        entries[game.id] = Entry(signature: KyroSportsPlaybackEligibility.signature(of: game), ranking: ranking,
                                stored: now, expires: expires, result: result)
    }

    private mutating func resetIfNeeded(_ newScope: KyroSportsLiveNowRevision) {
        guard scope != newScope else { return }
        entries.removeAll(keepingCapacity: true)
        scope = newScope
    }
}

/// Whether Live Now can look for streams right now.
enum KyroSportsLiveNowAvailability: Equatable, Sendable {
    /// No Live TV provider is set up.
    case noProvider
    /// The provider's playable catalog is downloading for this session.
    case catalogLoading
    /// No playable catalog this session and no download running (it failed or is not due).
    case catalogUnavailable
    case ready(KyroSportsLiveNowRevision)
}

/// The local matcher, as Live Now sees it. Deliberately no playback API: populating Live Now can
/// never start, test or present a stream.
@MainActor
protocol KyroSportsLiveNowSource: AnyObject {
    var liveNowAvailability: KyroSportsLiveNowAvailability { get }
    /// Event-to-stream candidates from the prebuilt channel index and guide. Nil when the work was
    /// cancelled or the catalog changed underneath it. Must not download anything.
    func liveNowMatches(for game: KyroSportsGame, now: Date) async -> KyroSportsStreamMatchResult?
}

/// The strong stream evidence found for one live event.
struct KyroSportsLiveNowEvidence: Equatable, Sendable {
    /// Channels strong enough to try automatically (`isAutoPlayEligible`), best first.
    let strongChannelIDs: [String]
    let revision: KyroSportsLiveNowRevision
    let computedAt: Date
    /// The event fields matching depends on, so a corrected start time or broadcast re-matches.
    let signature: String

    var qualifies: Bool { !strongChannelIDs.isEmpty }
    /// Shown on the card: strong event matches, never padded with broadcasters or guesses.
    var streamCount: Int { strongChannelIDs.count }

    init(result: KyroSportsStreamMatchResult, revision: KyroSportsLiveNowRevision, computedAt: Date, signature: String) {
        var seen = Set<String>()
        strongChannelIDs = result.matches.filter(\.isAutoPlayEligible).map(\.channel.id)
            .filter { seen.insert($0).inserted }
        self.revision = revision
        self.computedAt = computedAt
        self.signature = signature
    }
}

/// One Sports Hub playback rule for every entry point: Live Now cards, schedule cards, featured
/// cards and accessibility actions.
enum KyroSportsPlaybackEligibility {
    /// ESPN must report the event in progress. Upcoming, final, postponed, canceled, suspended
    /// and unknown events are informational.
    static func isInProgress(_ game: KyroSportsGame) -> Bool { game.status.isLive }

    /// A tap may start playback: the event is live and Live Now holds strong stream evidence.
    static func canStartPlayback(_ game: KyroSportsGame, evidence: KyroSportsLiveNowEvidence?) -> Bool {
        isInProgress(game) && (evidence?.qualifies ?? false)
    }

    static func signature(of game: KyroSportsGame) -> String {
        [game.home.team.id, game.away.team.id, game.home.team.fullName, game.away.team.fullName,
         game.startTime.map { String(Int($0.timeIntervalSince1970)) } ?? "-",
         game.isStartTimeTBD ? "tbd" : "", game.broadcast ?? "", game.league.rawValue,
         game.competitionKey ?? "", game.tournament ?? "", game.isSingles ? "singles" : "",
         game.note ?? "", game.home.team.abbreviation, game.away.team.abbreviation, game.home.team.alternateNames.joined(separator: ";"),
         game.away.team.alternateNames.joined(separator: ";")].map { "\($0.utf8.count):\($0)" }.joined()
    }
}

/// Live Now: live events with strong stream evidence, kept current as scores, the catalog and the
/// guide change. One instance per process (owned by `LiveTVService`) so its cache outlives a tab
/// switch.
@MainActor
@Observable
final class KyroSportsLiveNowModel {
    struct Item: Identifiable, Equatable {
        /// The newest game value from the schedule, so scores stay live.
        let game: KyroSportsGame
        let streamCount: Int
        var id: KyroGameID { game.id }
    }

    enum Status: Equatable {
        case noProvider
        /// Waiting for the catalog download or the first matching pass.
        case checking
        /// The channel list did not load this session, so nothing can be matched.
        case channelsUnavailable
        case ready
    }

    /// Matches older than this are refreshed: guide programmes move as the event runs.
    static let evidenceLifetime: TimeInterval = 5 * 60
    /// Events matched at once. Each match is bounded by the channel index (no catalog scan), and
    /// this keeps a busy Saturday from flooding the cooperative pool.
    static let maximumConcurrentMatches = 2

    private(set) var items: [Item] = []
    private(set) var status: Status = .checking
    /// Events ESPN reports in progress for the current filter, matched or not.
    private(set) var liveEventCount = 0
    private(set) var isResolving = false

    @ObservationIgnored private weak var source: (any KyroSportsLiveNowSource)?
    private var evidence: [KyroGameID: KyroSportsLiveNowEvidence] = [:]
    @ObservationIgnored private var liveGames: [KyroSportsGame] = []
    @ObservationIgnored private var lastNow = Date()
    @ObservationIgnored private var resolveTask: Task<Void, Never>?
    @ObservationIgnored private var pendingSignatures: [KyroGameID: String] = [:]
    @ObservationIgnored private var pendingRevision: KyroSportsLiveNowRevision?
    @ObservationIgnored private var generation = 0
    /// Matching calls made, for tests and diagnostics.
    @ObservationIgnored private(set) var matchCalls = 0

    init(source: (any KyroSportsLiveNowSource)?) {
        self.source = source
    }

    /// Evidence for a game, current or kept from the previous catalog until re-matched.
    func evidence(for id: KyroGameID) -> KyroSportsLiveNowEvidence? { evidence[id] }

    /// Cached cards can remain visible during a refresh, but only current evidence unlocks Play.
    func canPlay(_ game: KyroSportsGame) -> Bool {
        guard case .ready(let revision)? = source?.liveNowAvailability,
              let item = items.first(where: { $0.id == game.id }),
              let known = evidence[game.id],
              known.revision == revision,
              known.signature == KyroSportsPlaybackEligibility.signature(of: game),
              known.signature == KyroSportsPlaybackEligibility.signature(of: item.game),
              lastNow.timeIntervalSince(known.computedAt) < Self.evidenceLifetime else { return false }
        return KyroSportsPlaybackEligibility.canStartPlayback(game, evidence: known)
    }

    /// Strong streams known for a playable game, for schedule and featured cards.
    func streamCount(for game: KyroSportsGame) -> Int? {
        canPlay(game) ? evidence[game.id]?.streamCount : nil
    }

    /// The schedule, catalog or guide changed. Cheap when nothing needs re-matching: cached
    /// evidence for the same revision and event is reused, and only missing or stale events are
    /// matched.
    func update(games: [KyroSportsGame], now: Date) {
        lastNow = now
        var seen = Set<KyroGameID>()
        liveGames = games.filter { KyroSportsPlaybackEligibility.isInProgress($0) && seen.insert($0.id).inserted }
        if liveEventCount != liveGames.count { liveEventCount = liveGames.count }
        // Ended events leave immediately and their evidence goes with them. Evidence for events
        // outside the current sport filter is kept while fresh, so switching back is instant.
        let ended = Set(games.filter { !KyroSportsPlaybackEligibility.isInProgress($0) }.map(\.id))
        evidence = evidence.filter { id, known in
            seen.contains(id) || (!ended.contains(id) && now.timeIntervalSince(known.computedAt) < Self.evidenceLifetime)
        }

        guard let source else { return finish(status: .noProvider) }
        let revision: KyroSportsLiveNowRevision
        switch source.liveNowAvailability {
        case .noProvider:
            cancelResolution()
            evidence = [:]
            return finish(status: .noProvider)
        case .catalogLoading:
            // Keep what was found before; the download bumps the catalog revision when done.
            cancelResolution()
            return finish(status: evidence.isEmpty && !liveGames.isEmpty ? .checking : .ready)
        case .catalogUnavailable:
            cancelResolution()
            return finish(status: .channelsUnavailable)
        case .ready(let current):
            revision = current
        }

        let due = liveGames.filter { needsMatching($0, revision: revision, now: now) }
        // Score changes don't restart work, but corrections to the matchup or broadcast do.
        let covered = resolveTask != nil && pendingRevision == revision && due.allSatisfy {
            pendingSignatures[$0.id] == KyroSportsPlaybackEligibility.signature(of: $0)
        }
        if !due.isEmpty, !covered {
            startResolution(due, revision: revision)
        }
        let unresolved = liveGames.contains { evidence[$0.id] == nil }
        finish(status: unresolved && isResolving ? .checking : .ready)
    }

    /// The Sports Hub went away or the app left the foreground. Cached evidence stays.
    func cancel() {
        cancelResolution()
        rebuildItems()
    }

    /// A hidden category must not keep an old verified stream count or card on screen.
    func updateVisibility() {
        cancelResolution()
        evidence = [:]
        update(games: liveGames, now: lastNow)
    }

    /// Waits for the matching pass in flight. For tests.
    func settle() async {
        while let task = resolveTask {
            await task.value
            if resolveTask == task { break }
        }
    }

    // MARK: Private

    private func needsMatching(_ game: KyroSportsGame, revision: KyroSportsLiveNowRevision, now: Date) -> Bool {
        guard let known = evidence[game.id] else { return true }
        return known.revision != revision
            || known.signature != KyroSportsPlaybackEligibility.signature(of: game)
            || now.timeIntervalSince(known.computedAt) >= Self.evidenceLifetime
    }

    private func startResolution(_ games: [KyroSportsGame], revision: KyroSportsLiveNowRevision) {
        resolveTask?.cancel()
        generation &+= 1
        let token = generation
        pendingSignatures = Dictionary(uniqueKeysWithValues: games.map {
            ($0.id, KyroSportsPlaybackEligibility.signature(of: $0))
        })
        pendingRevision = revision
        isResolving = true
        let now = lastNow
        resolveTask = Task { [weak self] in
            await self?.resolve(games, revision: revision, now: now, token: token)
            guard let self, self.generation == token else { return }
            self.resolveTask = nil
            self.pendingSignatures = [:]
            self.pendingRevision = nil
            self.isResolving = false
            self.finish(status: .ready)
        }
    }

    /// Matches `games` in batches of `maximumConcurrentMatches`. Each batch's results land
    /// before the next starts, so the first live events appear without waiting for the rest.
    private func resolve(_ games: [KyroSportsGame], revision: KyroSportsLiveNowRevision, now: Date, token: Int) async {
        guard let source else { return }
        var start = 0
        while start < games.count {
            let batch = Array(games[start..<min(start + Self.maximumConcurrentMatches, games.count)])
            start += batch.count
            matchCalls += batch.count
            // The group body touches no model state, so it compiles the same whatever isolation
            // the toolchain infers for it.
            let results = await withTaskGroup(of: (KyroSportsGame, KyroSportsStreamMatchResult?).self) { group in
                for game in batch {
                    group.addTask { @MainActor [weak source] in (game, await source?.liveNowMatches(for: game, now: now)) }
                }
                var collected: [(KyroSportsGame, KyroSportsStreamMatchResult?)] = []
                for await item in group { collected.append(item) }
                return collected
            }
            for (game, result) in results {
                guard !Task.isCancelled, generation == token else { return }
                apply(result, for: game, revision: revision, now: now)
            }
        }
    }

    private func apply(_ result: KyroSportsStreamMatchResult?, for game: KyroSportsGame,
                       revision: KyroSportsLiveNowRevision, now: Date) {
        // A cancelled pass, or one computed against a catalog or guide that has since changed,
        // never replaces evidence: the next update re-matches against the new revision.
        let signature = KyroSportsPlaybackEligibility.signature(of: game)
        guard let result, !result.indexWasCancelled,
              case .ready(let current)? = source?.liveNowAvailability, current == revision,
              let newest = liveGames.first(where: { $0.id == game.id }),
              KyroSportsPlaybackEligibility.signature(of: newest) == signature else { return }
        evidence[game.id] = KyroSportsLiveNowEvidence(result: result, revision: revision, computedAt: now,
                                                      signature: signature)
        rebuildItems()
    }

    private func cancelResolution() {
        resolveTask?.cancel()
        resolveTask = nil
        generation &+= 1
        pendingSignatures = [:]
        pendingRevision = nil
        isResolving = false
    }

    private func finish(status newStatus: Status) {
        if status != newStatus { status = newStatus }
        rebuildItems()
    }

    private func rebuildItems() {
        let next = liveGames.compactMap { game -> Item? in
            guard let known = evidence[game.id], known.qualifies else { return nil }
            return Item(game: game, streamCount: known.streamCount)
        }
        if next != items { items = next }
    }
}

/// What Live Now says when it has no cards. Never claims availability it has not found.
struct KyroSportsLiveNowEmptyContent: Equatable {
    let symbol: String
    let title: String
    let message: String?
    let showsProgress: Bool

    /// `isLoadingScores`: the selected sports have not answered yet, so "nothing is live" would be
    /// a guess.
    init(status: KyroSportsLiveNowModel.Status, liveEventCount: Int, category: KyroSportsCategory,
         isLoadingScores: Bool = false) {
        let sport = category == .all ? "" : "\(category.shortName) "
        if liveEventCount == 0, isLoadingScores {
            symbol = "sportscourt"
            title = "Loading live \(sport)games…"
            message = nil
            showsProgress = true
            return
        }
        if liveEventCount == 0 {
            symbol = "sportscourt"
            title = "No \(sport)games are live right now"
            message = "Live games with a matching channel appear here."
            showsProgress = false
            return
        }
        switch status {
        case .noProvider:
            symbol = "antenna.radiowaves.left.and.right"
            title = liveEventCount == 1 ? "1 game is live" : "\(liveEventCount) games are live"
            message = "Add a Live TV provider to watch games here."
            showsProgress = false
        case .channelsUnavailable:
            symbol = "exclamationmark.arrow.triangle.2.circlepath"
            title = liveEventCount == 1 ? "1 game is live" : "\(liveEventCount) games are live"
            message = "Your channels haven't loaded. Open Live TV to refresh them."
            showsProgress = false
        case .checking:
            symbol = "antenna.radiowaves.left.and.right"
            title = "Checking your channels…"
            message = liveEventCount == 1 ? "1 game is live." : "\(liveEventCount) games are live."
            showsProgress = true
        case .ready:
            // Build 68: live, but nothing playable. Says so in one row; the scores are below.
            symbol = "tv.slash"
            title = liveEventCount == 1 ? "1 game is live · no matching channel"
                : "\(liveEventCount) games are live · no matching channels"
            message = "Follow the scores below, or open a game for details."
            showsProgress = false
        }
    }
}
