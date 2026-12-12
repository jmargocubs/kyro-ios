import Foundation

// Pure NCAAB, combat and race/session evidence adapted from tvOS Build 17 (4711e920).
// No routes are added to the iOS schedule by these classifiers.
enum KyroSportsExtendedDiscipline: String, Sendable, CaseIterable {
    case ncaab
    case combat
    case motorsports
}

struct KyroSportsExtendedEvent: Sendable {
    let discipline: KyroSportsExtendedDiscipline
    let title: String
    /// Head-to-head sides (NCAAB teams or Combat fighters). Empty for single-event motorsports races.
    let participants: [[String]]
    /// Series/event keywords required for motorsports or numbered combat cards (e.g. "formula 1", "ufc 312").
    let seriesTokens: [String]
    /// Distinctive event/circuit phrase for motorsports (e.g. "abu dhabi grand prix", "daytona 500").
    let eventPhrase: [String]
    let startTime: Date
    let broadcast: String?
    let isMainCard: Bool
}

enum KyroSportsExtendedAdapter {
    enum Verdict: Equatable {
        case verified
        case uncertain
        case rejected(String)
    }

    private static let replayTokens: Set<String> = [
        "replay", "replays", "rebroadcast", "encore", "highlights", "highlight", "recap", "preview",
        "pregame", "postgame", "countdown", "rewind", "condensed", "repeticion", "diferido",
        "rediffusion", "wiederholung", "replica", "reprise", "resumen"
    ]

    static func assess(
        channel: LiveTVChannel,
        program: EPGProgram?,
        guideIsStale: Bool,
        event: KyroSportsExtendedEvent,
        now: Date
    ) -> Verdict {
        let combinedText = [channel.name, channel.category, program?.title, program?.summary]
            .compactMap { $0 }.joined(separator: " ")
        let allTokens = KyroSportsStreamMatcher.phraseTokens(combinedText)
        let tokenSet = Set(allTokens)
        if !tokenSet.isDisjoint(with: replayTokens) { return .rejected("replay") }

        let matchesBroadcaster = KyroSportsCanonicalBroadcasters.matches(channelName: channel.name, broadcast: event.broadcast)
        let inLiveWindow = (-15 * 60...6 * 3_600).contains(now.timeIntervalSince(event.startTime))
        let hasFreshGuide = inLiveWindow && !guideIsStale && (program.map {
            $0.isAiring(at: now) && abs($0.start.timeIntervalSince(event.startTime)) <= 30 * 60
        } ?? false)
        let hasDatedKickoff = inLiveWindow && (KyroSportsScheduleEvidence.zonedKickoffDelta(channel.name, from: event.startTime)
            .map { $0 <= 30 * 60 } ?? false)

        switch event.discipline {
        case .ncaab:
            let conflictTokens: Set<String> = ["nfl", "ncaaf", "cfb", "football", "hockey", "baseball", "soccer", "tennis"]
            if !tokenSet.isDisjoint(with: conflictTokens) { return .rejected("otherSport") }
            guard event.participants.count == 2 else { return .rejected("malformedEvent") }
            let primaryText = program?.title ?? channel.name
            let primaryTokens = KyroSportsStreamMatcher.phraseTokens(primaryText)
            let homeHit = KyroSportsStreamMatcher.contains(event.participants[0], in: primaryTokens)
            let awayHit = KyroSportsStreamMatcher.contains(event.participants[1], in: primaryTokens)
            let leagueTokens: Set<String> = ["ncaab", "cbb", "basketball", "ncaa", "march"]
            let hasLeague = !tokenSet.isDisjoint(with: leagueTokens)
            if homeHit && awayHit {
                if hasFreshGuide || (hasDatedKickoff && hasLeague) { return .verified }
                return .uncertain
            }
            if let summary = program?.summary, hasFreshGuide, matchesBroadcaster, hasLeague {
                let sumTokens = KyroSportsStreamMatcher.phraseTokens(summary)
                if KyroSportsStreamMatcher.contains(event.participants[0], in: sumTokens)
                    && KyroSportsStreamMatcher.contains(event.participants[1], in: sumTokens) {
                    return .verified
                }
            }
            return .rejected("missingParticipants")

        case .combat:
            let nonMainTokens: Set<String> = ["weigh", "embedded", "press", "conference"]
            if !tokenSet.isDisjoint(with: nonMainTokens) { return .rejected("nonMainEvent") }
            if event.isMainCard && tokenSet.contains("prelims") { return .rejected("prelimsNotMainCard") }
            if !event.isMainCard && KyroSportsStreamMatcher.contains(["main", "card"], in: allTokens) {
                return .rejected("mainCardNotPrelims")
            }
            let conflictSports: Set<String> = ["football", "basketball", "hockey", "baseball", "soccer", "tennis", "golf"]
            if !tokenSet.isDisjoint(with: conflictSports) { return .rejected("otherSport") }
            guard event.participants.count == 2 else { return .rejected("malformedEvent") }
            let primaryText = program?.title ?? channel.name
            let primaryTokens = KyroSportsStreamMatcher.phraseTokens(primaryText)
            let f1 = KyroSportsStreamMatcher.contains(event.participants[0], in: primaryTokens)
            let f2 = KyroSportsStreamMatcher.contains(event.participants[1], in: primaryTokens)
            let hasSeries = event.seriesTokens.isEmpty || KyroSportsStreamMatcher.contains(event.seriesTokens, in: allTokens)
            if f1 && f2 && hasSeries {
                if hasFreshGuide || hasDatedKickoff {
                    return .verified
                }
                return .uncertain
            }
            return .rejected("missingFighters")

        case .motorsports:
            let nonRaceTokens: Set<String> = ["practice", "fp1", "fp2", "fp3", "qualifying", "quali", "shootout", "grid"]
            if !tokenSet.isDisjoint(with: nonRaceTokens) { return .rejected("nonRaceSession") }
            let conflictSports: Set<String> = ["football", "basketball", "hockey", "baseball", "soccer", "tennis", "boxing", "ufc"]
            if !tokenSet.isDisjoint(with: conflictSports) { return .rejected("otherSport") }
            guard !event.seriesTokens.isEmpty, !event.eventPhrase.isEmpty else { return .rejected("malformedEvent") }
            let hasSeries = KyroSportsStreamMatcher.contains(event.seriesTokens, in: allTokens)
            let hasEvent = KyroSportsStreamMatcher.contains(event.eventPhrase, in: allTokens)
            guard hasSeries && hasEvent else { return .rejected("missingRaceIdentity") }
            if hasFreshGuide || hasDatedKickoff {
                return .verified
            }
            return .uncertain
        }
    }
}
