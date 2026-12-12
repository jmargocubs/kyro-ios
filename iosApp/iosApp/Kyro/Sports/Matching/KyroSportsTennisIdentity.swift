import Foundation

// Dedicated-slot identity from Kyro X tvOS Build 17 (4711e920).
extension KyroSportsStreamMatcher {
    /// A current guide summary may support singles only with explicit full-name
    /// sides, tournament, timing and independent station corroboration.
    static func corroboratedTennisSummary(program: EPGProgram, channel: LiveTVChannel,
                                          context: MatchContext, stale: Bool, now: Date) -> KyroSportsStreamMatch? {
        let game = context.game
        guard game.league == .atp || game.league == .wta, game.isSingles, game.status.isLive,
              !game.isStartTimeTBD, let start = game.startTime, !stale, program.isAiring(at: now),
              abs(program.start.timeIntervalSince(start)) <= 30 * 60,
              let tournament = game.tournament, tennisTournamentMatches(tournament, inHeader: program.title, league: game.league),
              KyroSportsCanonicalBroadcasters.matches(channelName: channel.name, broadcast: game.broadcast),
              let summary = program.summary, summary.utf8.count <= 280 else { return nil }
        let sources = [program.title, program.subtitle, program.category, channel.name, channel.category, summary].compactMap { $0 }
        let terms = phraseTokens(sources.joined(separator: " "))
        guard !terms.contains("doubles"), !terms.contains(game.league == .atp ? "wta" : "atp"),
              !sources.contains(where: { analyze($0, context: context).isRejected }) else { return nil }
        let sides = summary.replacingOccurrences(of: #"\s+(?:VS\.?|V\.?|VERSUS)\s+"#, with: "|",
                                                  options: [.regularExpression, .caseInsensitive])
            .split(separator: "|", omittingEmptySubsequences: false).map { phraseTokens(String($0)) }
        let home = phraseTokens(game.home.team.fullName), away = phraseTokens(game.away.team.fullName)
        guard sides.count == 2, home.count >= 2, away.count >= 2, home.last != away.last,
              (sides[0] == home && sides[1] == away) || (sides[0] == away && sides[1] == home) else { return nil }
        return KyroSportsStreamMatch(id: "\(channel.id)|\(program.id)", channel: channel, program: program,
            confidence: .high, score: 85, reasons: ["Full singles names, tournament, kickoff and listed broadcaster agree"],
            isStale: false, source: .guide, isAutoPlayEligible: true)
    }

    /// Exact partner evidence can identify a doubles listing even when the legacy
    /// two-participant matcher does not recognize surnames as composite teams.
    static func tennisGuideCandidate(program: EPGProgram, channel: LiveTVChannel,
                                     context: MatchContext, stale: Bool, now: Date) -> KyroSportsStreamMatch? {
        let game = context.game
        guard game.league == .atp || game.league == .wta, !game.isSingles,
              hasConfirmedDoublesSides(in: program.title, game: game),
              timing(of: program, game: game, now: now) != nil else { return nil }
        let labels = [program.title, program.subtitle, program.category, channel.name, channel.category]
            .compactMap { $0 }.joined(separator: " | ")
        let evidence = analyze(labels, context: context)
        let words = phraseTokens(labels)
        guard !evidence.nonEvent, !evidence.leagueConflict, !words.contains("singles"),
              !words.contains(game.league == .atp ? "wta" : "atp") else { return nil }
        // Exact parsing of the primary title is authoritative for partner identity;
        // an explicitly conflicting match in the subtitle or channel is still a veto.
        let secondary = [program.subtitle, channel.name].compactMap { $0 }
        guard !secondary.contains(where: { analyze($0, context: context).isRejected }) else { return nil }
        let current = !stale && program.isAiring(at: now)
            && (game.startTime.map { abs(program.start.timeIntervalSince($0)) <= 30 * 60 } ?? false)
        return KyroSportsStreamMatch(id: "\(channel.id)|\(program.id)", channel: channel, program: program,
            confidence: current ? .high : .medium, score: 84, reasons: ["Both doubles pairs named in the guide"],
            isStale: stale, source: .guide, isAutoPlayEligible: current)
    }

    enum TennisSlotIdentity: String, Equatable {
        case confirmed, outsideLiveWindow, missingOrConflictingKickoff, missingTournament, ambiguousPlayers, nonEvent
    }

    /// A dedicated singles slot can establish event identity without an EPG. This rule
    /// deliberately does not use the discovery score, prior play or video quality.
    static func tennisSlotIdentity(_ channel: LiveTVChannel, game: KyroSportsGame, now: Date) -> TennisSlotIdentity {
        guard game.status.isLive, game.isSingles, !game.isStartTimeTBD, let start = game.startTime,
              (-15 * 60...6 * 3_600).contains(now.timeIntervalSince(start)) else { return .outsideLiveWindow }
        let context = MatchContext(game: game)
        let name = analyze(channel.name, context: context)
        let category = analyze(channel.category, context: context)
        let words = Set(phraseTokens(channel.name + " " + channel.category))
        guard !name.isRejected, !category.isRejected, !words.contains("doubles"),
              !words.contains(game.league == .atp ? "wta" : "atp") else { return .nonEvent }
        let kickoff = KyroSportsScheduleEvidence.tennisKickoff(channel.name, at: start)
        guard kickoff.agrees else { return .missingOrConflictingKickoff }
        var pieces = kickoff.prefix.components(separatedBy: ":")
        guard pieces.count >= 2, let pair = pieces.popLast() else { return .missingTournament }
        let header = pieces.joined(separator: " ")
        guard let tournament = game.tournament,
              tennisTournamentMatches(tournament, inHeader: header, league: game.league)
        else { return .missingTournament }
        let sides = pair
            .replacingOccurrences(of: #"\s+(?:VS\.?|V\.?|VERSUS|[-–—])\s+"#, with: "|",
                                  options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: CharacterSet(charactersIn: " @\t"))
            .split(separator: "|", omittingEmptySubsequences: false)
        guard sides.count == 2 else { return .ambiguousPlayers }
        let left = phraseTokens(String(sides[0])), right = phraseTokens(String(sides[1]))
        let home = phraseTokens(game.home.team.fullName), away = phraseTokens(game.away.team.fullName)
        let allowInitial = home.last != away.last
        func strength(_ tokens: [String], for player: [String]) -> Int {
            guard tokens.count >= 2, player.count >= 2, let surname = player.last,
                  let initial = player.first?.first else { return 0 }
            if tokens == player || tokens == [surname] + player.dropLast() { return 2 }
            if allowInitial, (tokens == [String(initial), surname] || tokens == [surname, String(initial)]) { return 1 }
            return 0
        }
        let forward = (strength(left, for: home), strength(right, for: away))
        let reverse = (strength(left, for: away), strength(right, for: home))
        func identifiable(_ sides: (Int, Int)) -> Bool {
            min(sides.0, sides.1) >= 1 && max(sides.0, sides.1) == 2
        }
        guard identifiable(forward) != identifiable(reverse) else { return .ambiguousPlayers }
        return .confirmed
    }

    private static func tennisTournamentMatches(_ name: String, inHeader header: String, league: KyroSportLeague) -> Bool {
        let words = tennisTournamentWords(name)
        let headerWords = tennisTournamentWords(header)
        if words.count >= 2 { return contains(words, in: headerWords) }
        guard words.count == 1 else { return false }
        let tour = league == .atp ? "atp" : "wta"
        guard phraseTokens(name).contains(tour), phraseTokens(header).contains(tour) else { return false }
        return contains(words, in: headerWords)
    }

    static func hasFullTennisName(_ player: [String], in tokens: [String]) -> Bool {
        guard let surname = player.last else { return false }
        return contains(player, in: tokens) || contains([surname] + player.dropLast(), in: tokens)
    }

    private static func tennisTournamentWords(_ text: String) -> [String] {
        phraseTokens(text).filter { !["atp", "wta", "tennis"].contains($0) }
            .map { $0 == "generation" ? "gen" : $0 }
    }

    /// Parses a doubles team string ("Marcelo Arevalo / Mate Pavic" or "Siniakova & Townsend")
    /// into exactly two partner token arrays.
    static func tennisDoublesPartners(_ name: String) -> [[String]]? {
        let split = name
            .replacingOccurrences(of: #"\s+(?:AND|&|\+|/)\s+|\s*[/&+]\s*"#, with: "|",
                                  options: [.regularExpression, .caseInsensitive])
            .split(separator: "|", omittingEmptySubsequences: true)
            .map { phraseTokens(String($0)) }
            .filter { !$0.isEmpty }
        return split.count == 2 ? split : nil
    }

    /// Verifies that a doubles title names two distinct sides, each naming both expected partners
    /// (in either side order and either partner order), rejecting wrong partners, singles feeds,
    /// and shared-surname ambiguities.
    static func hasConfirmedDoublesSides(in text: String, game: KyroSportsGame) -> Bool {
        guard let homePartners = tennisDoublesPartners(game.home.team.fullName),
              let awayPartners = tennisDoublesPartners(game.away.team.fullName) else { return false }
        let cleaned = text
            .replacingOccurrences(of: #"(?<=\p{L}),\s+(?=\p{L})"#, with: " ", options: .regularExpression)
            .replacingOccurrences(of: #"\b(?:doubles|atp|wta|tennis|live)\b"#, with: " ",
                                  options: [.regularExpression, .caseInsensitive])
        let matchupPiece = cleaned.components(separatedBy: ":").last ?? cleaned
        let sides = matchupPiece
            .replacingOccurrences(of: #"\s+(?:VS\.?|V\.?|VERSUS|CONTRA|[-–—])\s+"#, with: "|",
                                  options: [.regularExpression, .caseInsensitive])
            .trimmingCharacters(in: CharacterSet(charactersIn: " @\t"))
            .split(separator: "|", omittingEmptySubsequences: false)
        guard sides.count == 2 else { return false }
        let allSurnames = (homePartners + awayPartners).compactMap(\.last)
        let duplicateSurnames = Set(allSurnames.filter { s in allSurnames.filter { $0 == s }.count > 1 })
        func partnerMatches(_ candidate: [String], expected: [String]) -> Bool {
            guard !candidate.isEmpty, let surname = expected.last, surname.count >= 3 else { return false }
            if duplicateSurnames.contains(surname) {
                guard expected.count >= 2 else { return false }
                return candidate == expected || candidate == [surname] + expected.dropLast()
            }
            if candidate == [surname] { return true }
            if expected.count >= 2 {
                if candidate == expected || candidate == [surname] + expected.dropLast() { return true }
                if let initial = expected.first?.first,
                   candidate == [String(initial), surname] || candidate == [surname, String(initial)] { return true }
            }
            return false
        }
        func sideMatches(_ rawSide: Substring, expectedPair: [[String]]) -> Bool {
            guard let parsed = tennisDoublesPartners(String(rawSide)) else { return false }
            let direct = partnerMatches(parsed[0], expected: expectedPair[0])
                && partnerMatches(parsed[1], expected: expectedPair[1])
            let swapped = partnerMatches(parsed[0], expected: expectedPair[1])
                && partnerMatches(parsed[1], expected: expectedPair[0])
            return direct || swapped
        }
        let forward = sideMatches(sides[0], expectedPair: homePartners) && sideMatches(sides[1], expectedPair: awayPartners)
        let reverse = sideMatches(sides[0], expectedPair: awayPartners) && sideMatches(sides[1], expectedPair: homePartners)
        return forward != reverse
    }

    /// Strict no-EPG identity check for dedicated live tennis doubles slots.
    static func tennisDoublesSlotIdentity(_ channel: LiveTVChannel, game: KyroSportsGame, now: Date) -> TennisSlotIdentity {
        guard game.status.isLive, !game.isSingles, !game.isStartTimeTBD, let start = game.startTime,
              (-15 * 60...6 * 3_600).contains(now.timeIntervalSince(start)) else { return .outsideLiveWindow }
        let context = MatchContext(game: game)
        let name = analyze(channel.name, context: context)
        let category = analyze(channel.category, context: context)
        let words = Set(phraseTokens(channel.name + " " + channel.category))
        // The legacy analyzer sees each side as a single composite name. It can
        // report a matchup conflict for reversed partners or valid surname-only
        // pairs. The exact two-by-two parser below decides identity instead.
        guard !name.nonEvent, !name.leagueConflict, !category.isRejected, !words.contains("singles"),
              !words.contains(game.league == .atp ? "wta" : "atp") else { return .nonEvent }
        let kickoff = KyroSportsScheduleEvidence.tennisKickoff(channel.name, at: start)
        guard kickoff.agrees else { return .missingOrConflictingKickoff }
        var pieces = kickoff.prefix.components(separatedBy: ":")
        guard pieces.count >= 2, let pair = pieces.popLast() else { return .missingTournament }
        let header = pieces.joined(separator: " ")
        guard let tournament = game.tournament,
              tennisTournamentMatches(tournament, inHeader: header, league: game.league)
        else { return .missingTournament }
        guard hasConfirmedDoublesSides(in: pair, game: game) else { return .ambiguousPlayers }
        return .confirmed
    }
}
