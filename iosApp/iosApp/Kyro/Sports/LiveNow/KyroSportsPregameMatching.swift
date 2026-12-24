import Foundation

/// How an event's schedule sits relative to its nominal start during pregame matching.
enum KyroSportsPregameTiming: String, Codable, Equatable, Sendable {
    case scheduled
    case delayed
    case tennisNotBefore
    case live
    case ended
    case unknown

    static func resolve(for game: KyroSportsGame, now: Date) -> Self {
        switch game.status {
        case .scheduled:
            guard let start = game.startTime, now >= start else { return .scheduled }
            return game.league == .atp || game.league == .wta ? .tennisNotBefore : .delayed
        case .live:
            return .live
        case .final, .postponed, .canceled, .suspended:
            return .ended
        case .unknown:
            return .unknown
        }
    }

    var isPregame: Bool {
        switch self {
        case .scheduled, .delayed, .tennisNotBefore: true
        case .live, .ended, .unknown: false
        }
    }

    var label: String {
        switch self {
        case .scheduled: "Scheduled"
        case .delayed: "Delayed"
        case .tennisNotBefore: "Not before scheduled start"
        case .live: "Live"
        case .ended: "Ended"
        case .unknown: "Update pending"
        }
    }
}

enum KyroSportsPregamePlaybackState: String, Codable, Equatable, Sendable {
    case notYetPlayable
    case liveNoVerifiedStream
    case livePlayable
    case ended
}

/// One channel-level association with an upcoming or live event. This is presentation evidence,
/// never playback authority; the normal live tap still runs every current gate.
struct KyroSportsPregameMatchRow: Identifiable, Equatable, Sendable {
    enum Evidence: String, Codable, Equatable, Sendable {
        case verifiedAssociation
        case likelyCandidate
    }

    let match: KyroSportsStreamMatch
    let evidence: Evidence

    var id: String { match.id }

    /// A different feed of the same broadcast (home/away, alternate language or alternate kind).
    var isAlternateFeed: Bool {
        match.broadcast?.feed != nil || match.broadcast?.kind == .alternate
    }
}

/// A compact, persistent-friendly pregame status. It keeps counts and status only: no channel
/// names, stream URLs, credentials or playback permission.
struct KyroSportsPregameSummary: Codable, Equatable, Sendable {
    let listedBroadcasters: [String]
    let verifiedCount: Int
    let likelyCount: Int
    let alternateFeedCount: Int
    let timing: KyroSportsPregameTiming
    let playback: KyroSportsPregamePlaybackState

    var hasEvidence: Bool {
        verifiedCount > 0 || likelyCount > 0 || !listedBroadcasters.isEmpty
    }

    /// A short status line for Sports Hub rows and event details.
    var statusLine: String {
        switch playback {
        case .livePlayable:
            return verifiedCount > 0 ? "Playable now · \(verifiedCount) verified" : "Playable now"
        case .liveNoVerifiedStream:
            return "Live · no verified playable stream"
        case .ended:
            return "Event ended"
        case .notYetPlayable:
            var parts: [String] = []
            switch timing {
            case .delayed, .tennisNotBefore:
                parts.append(timing.label)
            case .scheduled, .live, .ended, .unknown:
                break
            }
            if verifiedCount > 0 { parts.append("\(verifiedCount) verified") }
            if likelyCount > 0 { parts.append("\(likelyCount) likely") }
            if verifiedCount == 0, likelyCount == 0, !listedBroadcasters.isEmpty {
                parts.append("\(listedBroadcasters.joined(separator: ", ")) listed")
            }
            if parts.isEmpty { parts.append("No channel evidence yet") }
            parts.append("not playable yet")
            return parts.joined(separator: " · ")
        }
    }
}

/// Pure pregame policy built on the existing schedule, broadcaster registry and stream matcher.
/// It never probes a stream and never upgrades an association to playback permission.
enum KyroSportsPregamePolicy {
    static let horizon: TimeInterval = 48 * 60 * 60
    static let maximumRows = 15

    static func listedBroadcasters(_ broadcast: String?) -> [String] {
        guard let broadcast else { return [] }
        var seen = Set<String>()
        return broadcast.split(whereSeparator: { "/,&".contains($0) }).compactMap { part in
            let name = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, name.uppercased() != "TBD",
                  seen.insert(name.lowercased()).inserted else { return nil }
            return String(name.prefix(64))
        }.prefix(8).map { $0 }
    }

    static func timing(for game: KyroSportsGame, now: Date) -> KyroSportsPregameTiming {
        KyroSportsPregameTiming.resolve(for: game, now: now)
    }

    /// A pregame association verification gate. Like the live autoplay gate it requires both
    /// participants and a trustworthy time, but it does not require the event to be in progress.
    static func isVerifiedAssociation(_ match: KyroSportsStreamMatch, game: KyroSportsGame,
                                      now: Date, sharedProgramIDs: Set<String>) -> Bool {
        guard game.status.isScheduled, doubleheaderCompatible(match, game: game) else { return false }
        switch match.source {
        case .guide:
            guard !match.isStale, let program = match.program,
                  !sharedProgramIDs.contains(program.id) else { return false }
            guard !game.isStartTimeTBD, let start = game.startTime else {
                return program.isAiring(at: now)
            }
            let offset = program.start.timeIntervalSince(start)
            let coversStart = program.start <= start && program.end >= start.addingTimeInterval(3600)
            return abs(offset) <= 30 * 60 || coversStart
        case .channelName:
            // Dedicated tennis slots depend on the tournament and order of play; keep scheduled
            // tennis channel names advisory until a live tap or guide can confirm them.
            guard !(game.league == .atp || game.league == .wta),
                  !game.isStartTimeTBD, let start = game.startTime else { return false }
            guard let delta = KyroSportsScheduleEvidence.zonedKickoffDelta(match.channel.name, from: start),
                  delta <= 30 * 60 else { return false }
            let context = KyroSportsStreamMatcher.MatchContext(game: game)
            let name = KyroSportsStreamMatcher.analyze(match.channel.name, context: context)
            let category = KyroSportsStreamMatcher.analyze(match.channel.category, context: context)
            guard !name.isRejected, !category.isRejected, name.bothSides, name.strongSides == 2,
                  name.mentionsLeague || category.mentionsLeague else { return false }
            return true
        case .manual, .broadcaster:
            return false
        }
    }

    /// A doubleheader number must agree when either side names one. A missing/conflicting number
    /// keeps the feed as a likely candidate rather than a verified association.
    static func doubleheaderCompatible(_ match: KyroSportsStreamMatch, game: KyroSportsGame) -> Bool {
        guard game.league == .mlb else { return true }
        let expected = KyroSportsScheduleEvidence.doubleheaderNumbers(in: game.note ?? "")
        let statedText = [match.channel.name, match.program?.title, match.program?.subtitle]
            .compactMap { $0 }.joined(separator: " ")
        let stated = KyroSportsScheduleEvidence.doubleheaderNumbers(in: statedText)
        return expected.count <= 1 && stated.count <= 1 && expected == stated
    }

    static func rows(from result: KyroSportsStreamMatchResult, game: KyroSportsGame,
                     now: Date = .now) -> [KyroSportsPregameMatchRow] {
        let classified = classify(result, game: game, now: now)
        return Array((classified.verified + classified.likely).prefix(maximumRows))
    }

    static func summary(for game: KyroSportsGame, result: KyroSportsStreamMatchResult,
                        now: Date = .now) -> KyroSportsPregameSummary {
        let classified = classify(result, game: game, now: now)
        let rows = classified.verified + classified.likely
        return KyroSportsPregameSummary(
            listedBroadcasters: listedBroadcasters(game.broadcast),
            verifiedCount: classified.verified.count,
            likelyCount: classified.likely.count,
            alternateFeedCount: rows.filter(\.isAlternateFeed).count,
            timing: timing(for: game, now: now),
            playback: playbackState(for: game, result: result)
        )
    }

    private static func classify(_ result: KyroSportsStreamMatchResult, game: KyroSportsGame,
                                 now: Date) -> (verified: [KyroSportsPregameMatchRow],
                                                likely: [KyroSportsPregameMatchRow]) {
        var verified: [KyroSportsPregameMatchRow] = []
        var likely: [KyroSportsPregameMatchRow] = []
        var seenChannels = Set<String>()
        let acceptedRows = uniqueAccepted(result)
        let sharedPrograms = sharedGuideProgramIDs(acceptedRows)

        func add(_ match: KyroSportsStreamMatch) {
            guard seenChannels.insert(match.channel.id).inserted else { return }
            let evidence: KyroSportsPregameMatchRow.Evidence = isVerifiedAssociation(
                match, game: game, now: now, sharedProgramIDs: sharedPrograms
            ) ? .verifiedAssociation : .likelyCandidate
            let row = KyroSportsPregameMatchRow(match: match, evidence: evidence)
            if evidence == .verifiedAssociation { verified.append(row) } else { likely.append(row) }
        }

        for match in acceptedRows { add(match) }
        for match in result.rankedManualCandidates where match.source != .manual { add(match) }
        for match in result.possibleBroadcasters { add(match) }
        return (verified, likely)
    }

    private static func uniqueAccepted(_ result: KyroSportsStreamMatchResult) -> [KyroSportsStreamMatch] {
        var seen = Set<String>()
        return (result.matches + result.overflowMatches).filter { seen.insert($0.id).inserted }
    }

    private static func sharedGuideProgramIDs(_ accepted: [KyroSportsStreamMatch]) -> Set<String> {
        var byProgram: [String: [KyroSportsStreamMatch]] = [:]
        for match in accepted where match.source == .guide {
            guard let program = match.program else { continue }
            byProgram[program.id, default: []].append(match)
        }
        return Set(byProgram.compactMap { programID, matches in
            guard matches.count > 1,
                  KyroSportsIntelligence.listingIsShared(matches.map(\.channel.name)) else { return nil }
            return programID
        })
    }

    private static func playbackState(for game: KyroSportsGame,
                                      result: KyroSportsStreamMatchResult) -> KyroSportsPregamePlaybackState {
        switch game.status {
        case .live:
            return result.matches.contains(where: \.isAutoPlayEligible) || !result.autoPlayCandidates.isEmpty
                ? .livePlayable : .liveNoVerifiedStream
        case .final, .postponed, .canceled, .suspended:
            return .ended
        case .scheduled, .unknown:
            return .notYetPlayable
        }
    }
}

/// Adaptive pregame refresh cadence: every six hours far out, hourly inside six hours, every
/// 15 minutes inside an hour, then at the scheduled start. A delayed game refreshes every minute;
/// tennis after its "not before" time refreshes less aggressively because order of play can move.
enum KyroSportsPregameRefreshPolicy {
    static let horizon: TimeInterval = KyroSportsPregamePolicy.horizon
    static let maximumTargets = 8
    static let delayedLookback: TimeInterval = 2 * 60 * 60
    static let tennisLookback: TimeInterval = 6 * 60 * 60

    static func isCacheable(_ game: KyroSportsGame) -> Bool {
        game.status == .scheduled && !game.isStartTimeTBD && game.startTime != nil
    }

    static func targets(in games: [KyroSportsGame], now: Date,
                        horizon: TimeInterval = KyroSportsPregameRefreshPolicy.horizon,
                        limit: Int = maximumTargets) -> [KyroSportsGame] {
        var seen = Set<KyroGameID>()
        let eligible = games.filter { game in
            guard game.status == .scheduled, !game.isStartTimeTBD, let start = game.startTime else { return false }
            let delta = start.timeIntervalSince(now)
            let lookback = game.league == .atp || game.league == .wta ? tennisLookback : delayedLookback
            guard delta <= horizon, delta >= -lookback else { return false }
            return seen.insert(game.id).inserted
        }
        let ordered = eligible.sorted {
            ($0.startTime ?? .distantFuture, $0.id.description) < ($1.startTime ?? .distantFuture, $1.id.description)
        }
        return Array(ordered.prefix(max(0, limit)))
    }

    static func nextRefresh(for game: KyroSportsGame, now: Date) -> Date? {
        guard isCacheable(game), let start = game.startTime else { return nil }
        if start <= now {
            let interval: TimeInterval = game.league == .atp || game.league == .wta ? 5 * 60 : 60
            return now.addingTimeInterval(interval)
        }
        let remaining = start.timeIntervalSince(now)
        let interval: TimeInterval
        if remaining > 6 * 60 * 60 {
            interval = 6 * 60 * 60
        } else if remaining > 60 * 60 {
            interval = 60 * 60
        } else if remaining > 15 * 60 {
            interval = 15 * 60
        } else {
            interval = max(1, remaining)
        }
        return now.addingTimeInterval(interval)
    }

    static func nextRefresh(for games: [KyroSportsGame], now: Date) -> Date? {
        games.compactMap { nextRefresh(for: $0, now: now) }.min()
    }
}

/// The account, provider and catalog/guide generations a pregame summary was computed against.
/// Any change makes the entry unreadable; synchronize removes invalid entries explicitly.
struct KyroSportsPregameCacheScope: Codable, Equatable, Sendable {
    let account: String
    let providerID: UUID
    let catalogRevision: Int
    let guideGeneration: Int

    init(account: String, providerID: UUID, catalogRevision: Int, guideGeneration: Int) {
        self.account = String(account.prefix(160))
        self.providerID = providerID
        self.catalogRevision = catalogRevision
        self.guideGeneration = guideGeneration
    }
}

struct KyroSportsPregameCacheEntry: Codable, Equatable, Sendable {
    let scope: KyroSportsPregameCacheScope
    let eventID: String
    let scheduleSignature: String
    let summary: KyroSportsPregameSummary
    let computedAt: Date
    let validUntil: Date
}

/// Bounded persistent summary cache. Entries are scoped by account, provider and catalog/guide
/// revisions, and by the full event schedule/broadcaster signature. No stream URL or channel name
/// is stored, and no entry can authorize playback.
struct KyroSportsPregameCache: Codable, Equatable, Sendable {
    static let currentVersion = 1
    static let capacity = 64

    var version = currentVersion
    private(set) var entries: [String: KyroSportsPregameCacheEntry] = [:]

    init() {}

    var entryCount: Int { entries.count }

    static func key(scope: KyroSportsPregameCacheScope, eventID: String) -> String {
        "\(scope.account)|\(scope.providerID.uuidString)|\(eventID)"
    }

    static func signature(of game: KyroSportsGame) -> String {
        let status: String
        switch game.status {
        case .scheduled: status = "scheduled"
        case .live: status = "live"
        case .final: status = "final"
        case .postponed: status = "postponed"
        case .canceled: status = "canceled"
        case .suspended: status = "suspended"
        case .unknown(let value): status = "unknown:\(value)"
        }
        return KyroSportsPlaybackEligibility.signature(of: game) + "|status:\(status)"
    }

    mutating func synchronize(scope: KyroSportsPregameCacheScope, games: [KyroSportsGame] = [], now: Date) {
        var currentGames: [String: String] = [:]
        for game in games { currentGames[game.id.description] = Self.signature(of: game) }
        entries = entries.filter { _, entry in
            guard entry.scope.account == scope.account else { return false }
            if entry.scope.providerID == scope.providerID {
                guard entry.scope.catalogRevision == scope.catalogRevision,
                      entry.scope.guideGeneration == scope.guideGeneration else { return false }
                if let current = currentGames[entry.eventID], current != entry.scheduleSignature { return false }
            }
            return entry.validUntil > now
        }
        trimToCapacity()
    }

    func entry(for game: KyroSportsGame, scope: KyroSportsPregameCacheScope, now: Date) -> KyroSportsPregameCacheEntry? {
        let key = Self.key(scope: scope, eventID: game.id.description)
        guard let entry = entries[key],
              entry.scope == scope,
              entry.eventID == game.id.description,
              entry.scheduleSignature == Self.signature(of: game),
              entry.computedAt <= now, now < entry.validUntil else { return nil }
        return entry
    }

    func summary(for game: KyroSportsGame, scope: KyroSportsPregameCacheScope, now: Date) -> KyroSportsPregameSummary? {
        entry(for: game, scope: scope, now: now)?.summary
    }

    @discardableResult
    mutating func store(_ summary: KyroSportsPregameSummary, for game: KyroSportsGame,
                        scope: KyroSportsPregameCacheScope, now: Date) -> KyroSportsPregameCacheEntry? {
        guard KyroSportsPregameRefreshPolicy.isCacheable(game),
              let next = KyroSportsPregameRefreshPolicy.nextRefresh(for: game, now: now) else { return nil }
        synchronize(scope: scope, games: [game], now: now)
        let entry = KyroSportsPregameCacheEntry(
            scope: scope, eventID: game.id.description,
            scheduleSignature: Self.signature(of: game), summary: summary,
            computedAt: now, validUntil: max(now.addingTimeInterval(1), next)
        )
        entries[Self.key(scope: scope, eventID: entry.eventID)] = entry
        trimToCapacity()
        return entry
    }

    private mutating func trimToCapacity() {
        while entries.count > Self.capacity {
            guard let oldest = entries.min(by: {
                ($0.value.computedAt, $0.key) < ($1.value.computedAt, $1.key)
            })?.key else { break }
            entries.removeValue(forKey: oldest)
        }
    }
}

/// UserDefaults persistence for the bounded pregame cache. The caller supplies the current scope;
/// all validation stays in `KyroSportsPregameCache`.
final class KyroSportsPregameCacheStore {
    static let defaultsKey = "kyro.sports.pregameCache.v1"
    static let maximumStoredBytes = 512 * 1024
    private let defaults: UserDefaults
    private var cache: KyroSportsPregameCache

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        if let data = defaults.data(forKey: Self.defaultsKey), data.count <= Self.maximumStoredBytes,
           let decoded = try? JSONDecoder().decode(KyroSportsPregameCache.self, from: data),
           decoded.version == KyroSportsPregameCache.currentVersion,
           decoded.entries.count <= KyroSportsPregameCache.capacity {
            cache = decoded
        } else {
            cache = KyroSportsPregameCache()
        }
    }

    var entryCount: Int { cache.entries.count }

    func synchronize(scope: KyroSportsPregameCacheScope, games: [KyroSportsGame] = [], now: Date) {
        cache.synchronize(scope: scope, games: games, now: now)
        save()
    }

    func entry(for game: KyroSportsGame, scope: KyroSportsPregameCacheScope, now: Date) -> KyroSportsPregameCacheEntry? {
        cache.entry(for: game, scope: scope, now: now)
    }

    func summary(for game: KyroSportsGame, scope: KyroSportsPregameCacheScope, now: Date) -> KyroSportsPregameSummary? {
        cache.summary(for: game, scope: scope, now: now)
    }

    @discardableResult
    func store(_ summary: KyroSportsPregameSummary, for game: KyroSportsGame,
               scope: KyroSportsPregameCacheScope, now: Date) -> KyroSportsPregameCacheEntry? {
        let entry = cache.store(summary, for: game, scope: scope, now: now)
        if entry != nil { save() }
        return entry
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(cache), data.count <= Self.maximumStoredBytes else { return }
        defaults.set(data, forKey: Self.defaultsKey)
    }
}
