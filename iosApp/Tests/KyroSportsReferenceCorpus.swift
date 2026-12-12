#if KYRO_SPORTS_RANKING_HOST_TESTS
import Foundation

/// Synthetic fixture inputs ported from Kyro X tvOS 4711e920. Only the inputs and labels
/// are shared; the evaluation below uses the existing iOS playback queue without tvOS code.
enum KyroSportsReferenceCorpus {
    struct Profile {
        let league: KyroSportLeague
        let home: String
        let away: String
        let short: String
        let alternate: String
        let typo: String
        let neighbor: String
        let other: String
        var tournament: String? = nil

        var category: String {
            switch league {
            case .soccer: "Fútbol"
            case .collegeFootball: "NCAAF"
            default: league.rawValue.uppercased()
            }
        }
        var pair: String { "\(home) vs \(away)" }
        var isTennis: Bool { league == .atp || league == .wta }
        var slot: String { tournament.map { "\($0): \(pair)" } ?? pair }
    }

    static let profiles: [Profile] = [
        .init(league: .nfl, home: "New York Giants", away: "Dallas Cowboys", short: "NYG at DAL",
              alternate: "NY Giants at Cowboys", typo: "Gaints vs Cowbays", neighbor: "Gaints vs Cowbays",
              other: "Philadelphia Eagles"),
        .init(league: .nba, home: "Los Angeles Lakers", away: "Boston Celtics", short: "LAL vs BOS",
              alternate: "LA Lakers vs Celtics", typo: "Lakres vs Celtcis", neighbor: "Bakers vs Celtcis",
              other: "Phoenix Suns"),
        .init(league: .collegeFootball, home: "Jacksonville State", away: "Sam Houston", short: "JXST at SHSU",
              alternate: "Jax State at Sam Houston State", typo: "Jacksnoville vs Houstno", neighbor: "Jacksonvile vs Houstno",
              other: "Liberty"),
        .init(league: .mlb, home: "New York Yankees", away: "Boston Red Sox", short: "NYY at BOS",
              alternate: "NY Yankees at Red Sox", typo: "Yankes vs Red Soxx", neighbor: "Yankes vs Red Soxx",
              other: "Baltimore Orioles"),
        .init(league: .nhl, home: "Los Angeles Kings", away: "New York Rangers", short: "LAK vs NYR",
              alternate: "LA Kings vs NY Rangers", typo: "Kigns vs Rangres", neighbor: "Wings vs Rangres",
              other: "Boston Bruins"),
        .init(league: .atp, home: "Rei Sakamoto", away: "Moïse Kouamé", short: "Sakamoto v Kouame",
              alternate: "Kouame, Moise vs Rei Sakamoto", typo: "Sakmoto vs Koume", neighbor: "Sakmoto vs Koume",
              other: "Gabriel Diallo", tournament: "Next Gen ATP Finals"),
        .init(league: .wta, home: "Iga Świątek", away: "Zheng Qinwen", short: "Swiatek v Qinwen",
              alternate: "Qinwen, Zheng vs Iga Swiatek", typo: "Switek vs Qinwn", neighbor: "Switek vs Qinwn",
              other: "Coco Gauff", tournament: "WTA Finals"),
        .init(league: .soccer, home: "Atlético Madrid", away: "Real Sociedad", short: "ATM vs RSO",
              alternate: "Atletico de Madrid contra Real Sociedad", typo: "Atletco vs Socieded",
              neighbor: "Atletco vs Socieded", other: "Real Betis"),
    ]

    struct Row {
        let label: String
        let matches: Bool
        var title: String = "Arena Live HD"
        var guide: String? = nil
        var summary: String? = nil
        var guideAge: TimeInterval = 0
        var guideOffset: TimeInterval = 0
        var expectedAuto: Bool? = nil
    }

    static func rows(_ p: Profile) -> [Row] {
        let zone = p.isTennis ? "@ 11 Dec 10:10 AM ET" : "12/11 10:10 AM ET"
        let dated = "\(p.slot) \(zone)"
        let stale = dated.replacingOccurrences(of: zone,
            with: p.isTennis ? "@ 10 Dec 10:10 AM ET" : "12/10 10:10 AM ET")
        var rows: [Row] = [
            .init(label: "full-guide", matches: true, guide: p.pair, expectedAuto: true),
            .init(label: "reverse-guide", matches: true, guide: "\(p.away) vs \(p.home)", expectedAuto: true),
            .init(label: "short-guide", matches: true, guide: p.short),
            .init(label: "alternate-guide", matches: true, guide: p.alternate),
            .init(label: "summary-only", matches: true, guide: p.category, summary: p.pair, expectedAuto: false),
            .init(label: "refresh-due-guide", matches: true, guide: p.pair, guideAge: 18 * 3_600, expectedAuto: true),
            .init(label: "expired-guide", matches: true, guide: p.pair, guideAge: 48 * 3_600, expectedAuto: false),
            .init(label: "wrong-opponent", matches: false, guide: "\(p.home) vs \(p.other)", expectedAuto: false),
            .init(label: "replay-guide", matches: false, guide: "\(p.pair) (Replay)", expectedAuto: false),
            .init(label: "late-guide", matches: false, guide: p.pair, guideOffset: 7_200, expectedAuto: false),
            .init(label: "dated-slot", matches: true, title: dated, expectedAuto: true),
            .init(label: "undated-slot", matches: true, title: p.slot, expectedAuto: false),
            .init(label: "previous-day-slot", matches: false, title: stale, expectedAuto: false),
            .init(label: "different-zone", matches: false,
                  title: dated.replacingOccurrences(of: " ET", with: " PT"), expectedAuto: false),
            .init(label: "mixed-timestamps", matches: false,
                  title: "\(p.slot) @ 2026-12-11T15:10:00Z / 12/11 11:10 AM ET", expectedAuto: false),
            .init(label: "contradictory-current-guide", matches: false,
                  title: dated, guide: "\(p.home) vs \(p.other)", expectedAuto: false),
            .init(label: "expired-conflicting-guide", matches: true, title: dated,
                  guide: "\(p.home) vs \(p.other)", guideAge: 48 * 3_600, expectedAuto: true),
            .init(label: "unrelated-current-studio", matches: true,
                  title: dated, guide: "Around the League", expectedAuto: true),
            .init(label: "two-typos", matches: true, title: p.typo, expectedAuto: false),
            // Same surface signal as the typo row, but a different feed. Reports of a near-name
            // collision must count against fuzzy precision even if the scorer cannot disambiguate.
            .init(label: "near-name-negative", matches: false, title: p.neighbor, expectedAuto: false),
        ]
        if p.isTennis {
            rows += [
                .init(label: "24h-zoned-slot", matches: true, title: "\(p.slot) @ 11 Dec 15:10 UTC", expectedAuto: true),
                .init(label: "cet-24h-slot", matches: true, title: "\(p.slot) @ 11 Dec 16:10 CET", expectedAuto: true),
                .init(label: "est-fixed-slot", matches: true, title: "\(p.slot) @ 11 Dec 10:10 AM EST", expectedAuto: true),
                .init(label: "24h-unzoned-slot", matches: true, title: "\(p.slot) @ 11 Dec 15:10", expectedAuto: false),
                .init(label: "24h-conflicting-slot", matches: false,
                      title: "\(p.slot) @ 11 Dec 15:10 UTC / 11 Dec 11:10 AM ET", expectedAuto: false),
                .init(label: "bare-finals", matches: true, title: "Finals: \(p.pair) \(zone)", expectedAuto: false),
                .init(label: "opposite-tour", matches: false,
                      title: "\(p.league == .wta ? "ATP" : "WTA") Finals: \(p.pair) \(zone)", expectedAuto: false),
                .init(label: "doubles", matches: false, guide: "Doubles: \(p.pair)", expectedAuto: false),
                .init(label: "both-initials", matches: true,
                      title: "\(p.tournament!): \(p.home.first!). \(p.home.split(separator: " ").last!) vs \(p.away.first!). \(p.away.split(separator: " ").last!) \(zone)",
                      expectedAuto: false),
            ]
        }
        if p.league == .soccer {
            rows += [
                .init(label: "football-localization", matches: true, guide: "Football: \(p.pair)"),
                .init(label: "soccer-other-code", matches: false, guide: "NFL Football: \(p.pair)", expectedAuto: false),
                .init(label: "multilingual-replay", matches: false,
                      guide: "Fútbol: \(p.pair) (Repetición)", expectedAuto: false),
                .init(label: "french-replay", matches: false,
                      guide: "Football: \(p.pair) (Rediffusion)", expectedAuto: false),
                .init(label: "german-replay", matches: false,
                      guide: "Football: \(p.pair) (Wiederholung)", expectedAuto: false),
            ]
        }
        return rows
    }

    static let start = Date(timeIntervalSince1970: 1_797_001_800) // 2026-12-11 15:10 UTC
    static let now = start.addingTimeInterval(75 * 60)

    static func event(_ p: Profile) -> KyroSportsGame {
        func side(_ name: String, _ away: Bool) -> KyroGameTeam {
            let abbr = p.short.components(separatedBy: p.short.contains(" at ") ? " at " :
                (p.short.contains(" v ") ? " v " : " vs "))
            let words = name.split(separator: " ")
            let splitName = [.nfl, .nba, .nhl, .mlb].contains(p.league)
            let nicknameLength = p.league == .mlb && away ? 2 : 1
            return .init(team: .init(id: away ? "away" : "home", league: p.league,
                abbreviation: abbr[away ? 1 : 0],
                nickname: splitName ? words.suffix(nicknameLength).joined(separator: " ") : name,
                location: splitName ? words.dropLast(nicknameLength).joined(separator: " ") : nil))
        }
        return .init(id: .init(provider: "fixture", league: p.league, rawID: "identity"), league: p.league,
                     startTime: start, status: .live, home: side(p.home, false), away: side(p.away, true),
                     tournament: p.tournament, isSingles: p.isTennis)
    }

    struct Input {
        let provider: UUID
        let request: KyroSportsStreamMatchRequest
        let channel: LiveTVChannel
        let guide: EPGIndex?
    }

    static func input(_ row: Row, profile: Profile, provider: UUID) throws -> Input {
        let channel = LiveTVChannel(id: provider.uuidString + ":1", guideID: row.guide == nil ? nil : "station",
            name: row.title, streamURL: URL(string: "https://example.invalid/1")!, logoURL: nil,
            category: profile.category, streamID: 1)
        let guide = try row.guide.map { title in
            let program = EPGProgram(channelID: "station", start: start.addingTimeInterval(row.guideOffset),
                end: start.addingTimeInterval(row.guideOffset + 10_800), title: title, summary: row.summary)
            return try EPGIndex(document: .init(channels: [.init(id: "station", displayNames: [row.title])],
                programs: [program]), fetchedAt: now.addingTimeInterval(-row.guideAge), now: now, limits: EPGLimits())
        }
        return .init(provider: provider, request: .init(game: event(profile), now: now), channel: channel, guide: guide)
    }

    // Fixed from fixture inputs, before the audit policy is evaluated. Fresh station-specific
    // guide + scheduled matchup (full names, unambiguous team codes or distinct surnames), or
    // a dedicated exact matchup with agreeing zoned kickoff (and tournament for tennis).
    // An expired/unrelated overlay does not contribute evidence to that dedicated slot.
    static func hasSufficientEvidence(_ row: Row) -> Bool {
        guard row.matches else { return false }
        return ["full-guide", "reverse-guide", "short-guide", "alternate-guide", "refresh-due-guide",
                "football-localization", "dated-slot", "expired-conflicting-guide", "unrelated-current-studio",
                "24h-zoned-slot", "cet-24h-slot", "est-fixed-slot"].contains(row.label)
    }

    static func compare() {
        let provider = UUID()
        var positives = 0, negatives = 0
        let empty = Array(repeating: 0, count: 5)
        var found = empty, autos = empty, falseAutos = empty, falseLeads = empty, sufficientAuto = empty
        var top = empty, top3 = empty, misses: [String: Int] = [:], manualErrors: [String: Int] = [:]
        let denominator = profiles.flatMap { rows($0) }.filter(hasSufficientEvidence).count
        for profile in profiles {
            for row in rows(profile) {
                let input = try! input(row, profile: profile, provider: provider)
                let index = KyroSportsChannelIndex.build(channels: [input.channel])!
                let keys = input.guide.flatMap { index.guideKeyMap(for: $0) }
                if row.matches { positives += 1 } else { negatives += 1 }
                for engine in 0...4 {
                    var request = input.request
                    request.useIntelligence = engine > 0
                    request.useBatch2Evidence = engine >= 2
                    request.useBatch3Evidence = engine >= 3
                    request.useGuideIdentityAudit = engine == 4
                    let result = KyroSportsStreamMatcher.match(request: request, index: index, guide: input.guide, guideKeys: keys)
                    let leads = result.matches + result.overflowMatches + result.rankedManualCandidates
                    if leads.contains(where: { $0.channel.id == input.channel.id }) {
                        if row.matches { found[engine] += 1 } else {
                            falseLeads[engine] += 1
                            if engine == 3 { manualErrors[row.label, default: 0] += 1 }
                        }
                    }
                    if row.matches, leads.first?.channel.id == input.channel.id { top[engine] += 1 }
                    if row.matches, leads.prefix(3).contains(where: { $0.channel.id == input.channel.id }) { top3[engine] += 1 }
                    if result.autoPlayCandidates.contains(where: { $0.channel.id == input.channel.id }) {
                        if row.matches { autos[engine] += 1 } else { falseAutos[engine] += 1 }
                        if hasSufficientEvidence(row) { sufficientAuto[engine] += 1 }
                    } else if row.matches, engine == 3 {
                        misses[row.label, default: 0] += 1
                    }
                    if engine == 3 && ((row.matches && result.autoPlayCandidates.isEmpty) ||
                                       (!row.matches && !leads.isEmpty)) {
                        let outcome = !row.matches ? "false-lead" : leads.isEmpty ? "uncovered" : "covered-manual"
                        let source = leads.first.map { String(describing: $0.source) } ?? "none"
                        let hints = leads.first?.reasons.joined(separator: "; ") ?? "no accepted candidate"
                        let p = input.request.game
                        let evidence = KyroSportsStreamMatcher.analyze(row.guide ?? row.title,
                            context: KyroSportsStreamMatcher.MatchContext(game: p))
                        print("AUDIT|\(profile.league.rawValue)|\(row.label)|\(outcome)|\(source)|strong=\(evidence.strongSides),both=\(evidence.bothSides),matchup=\(evidence.matchup),veto=\(evidence.isRejected)|\(hints)")
                    }
                }
            }
        }
        for (engine, label) in ["legacy", "Batch 1", "Batch 2", "Batch 3/4", "Audited"].enumerated() {
            print("tvOS reference labels on iOS \(label): coverage \(found[engine])/\(positives), one-channel top-1 \(top[engine])/\(positives), top-3 \(top3[engine])/\(positives), auto \(autos[engine])/\(positives), sufficient auto \(sufficientAuto[engine])/\(denominator), false-auto \(falseAutos[engine])/\(negatives), false-leads \(falseLeads[engine])/\(negatives)")
        }
        print("Batch 3 auto abstentions: \(misses.sorted { $0.key < $1.key })")
        print("Batch 3 negative manual leads: \(manualErrors.sorted { $0.key < $1.key })")
        precondition(falseAutos[2] == 0 && found[2] >= found[1] && autos[2] > autos[1] && falseLeads[2] < falseLeads[1],
                     "reference corpus: improve automatic coverage without a false automatic selection or lost coverage")
        precondition(falseAutos[3] == 0 && found[3] >= found[2] && autos[3] >= autos[2] && falseLeads[3] < falseLeads[2],
                     "Batch 3 keeps coverage and automatic precision while suppressing conflicting manual leads")
        precondition(denominator == 71 && found[3] == 106 && autos[3] == 64 && falseLeads[3] == 8,
                     "frozen labels and baseline are unchanged")
        precondition(falseAutos[4] == 0 && found[4] >= found[3] && sufficientAuto[4] > sufficientAuto[3]
                     && sufficientAuto[4] == autos[4] && falseLeads[4] <= falseLeads[3],
                     "audit recovers supported identities without promoting incomplete evidence")
    }
}
#endif
