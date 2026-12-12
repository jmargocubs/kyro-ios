#if KYRO_SPORTS_RANKING_HOST_TESTS
import Foundation

@MainActor
enum KyroSportsIdentityBatch2HostChecks {
    private typealias T = KyroSportsBroadcastRankingHostChecks
    private static let start = Date(timeIntervalSince1970: 1_797_001_800)
    private static let now = start + 900

    static func run() {
        multiFeedSlate()
        extendedSessions()
    }

    private static func multiFeedSlate() {
        func event(_ league: KyroSportLeague, _ id: String, _ home: String, _ away: String,
                   tournament: String, singles: Bool) -> KyroSportsGame {
            KyroSportsGame(id: .init(provider: "synthetic", league: league, rawID: id), league: league,
                           startTime: start, status: .live, home: .init(team: T.team(home, nil, "", league)),
                           away: .init(team: T.team(away, nil, "", league)), tournament: tournament, isSingles: singles)
        }
        let doubles = event(.wta, "doubles", "Taylor Townsend / Katerina Siniakova", "Su-Wei Hsieh / Elise Mertens",
                            tournament: "WTA Finals", singles: false)
        let sameSurname = event(.atp, "same-surname", "Marco Rivera", "Diego Rivera",
                                tournament: "Harbor City Open", singles: true)
        let singles = event(.wta, "singles", "Coco Gauff", "Aryna Sabalenka", tournament: "WTA Finals", singles: true)
        let absent = event(.atp, "absent", "Alex Linden", "Christian Becker", tournament: "Harbor City Open", singles: true)
        let guideText = "Doubles: Townsend / Siniakova vs Hsieh / Mertens"
        let channels = [
            T.channel("d-actual", "WTA Finals: Doubles: Siniakova / Townsend vs Mertens / Hsieh @ 11 Dec 15:10 UTC", group: "WTA"),
            T.channel("d-guide", "WTA Court Two", guide: "d-guide", group: "WTA"),
            T.channel("d-wrong", "WTA Finals: Townsend / Siniakova vs Hunter / Mertens @ 11 Dec 15:10 UTC", group: "WTA"),
            T.channel("s-actual", "WTA Finals: A. Sabalenka vs Coco Gauff @ 11 Dec 10:10 AM ET", group: "WTA"),
            T.channel("s-replay", "WTA Finals Replay: Coco Gauff vs Aryna Sabalenka @ 11 Dec 10:10 AM ET", group: "WTA"),
            T.channel("s-time", "WTA Finals: Coco Gauff vs Aryna Sabalenka @ 11 Dec 10:10 AM PT", group: "WTA"),
            T.channel("r-actual", "Harbor City Open: Diego Rivera vs Marco Rivera @ 11 Dec 16:10 CET", group: "ATP"),
            T.channel("r-ambiguous", "Harbor City Open: M. Rivera vs D. Rivera @ 11 Dec 16:10 CET", group: "ATP"),
            T.channel("r-conflict", "Harbor City Open: Diego Rivera vs Marco Rivera @ 11 Dec 15:10 UTC / 11 Dec 11:10 AM ET", group: "ATP"),
            T.channel("a-typo", "Harbor City Open: Alex Lindne vs Christian Beckre", group: "ATP"),
            T.channel("noise", "ESPN HD", group: "Sports"),
        ]
        let index = KyroSportsChannelIndex.build(channels: channels)!
        let document = EPGDocument(channels: [.init(id: "d-guide", displayNames: [])],
                                   programs: [.init(channelID: "d-guide", start: start, end: start + 7200, title: guideText)])
        let guide = try! EPGIndex(document: document, fetchedAt: now, now: now, limits: EPGLimits())
        let keys = index.guideKeyMap(for: guide)
        let slate: [(KyroSportsGame, Set<String>)] = [
            (doubles, ["d-actual", "d-guide"]), (sameSurname, ["r-actual"]), (singles, ["s-actual"]), (absent, [])
        ]
        for exact in [false, true] {
            var top1 = 0, top3 = 0, auto = 0, falseAuto = 0, positives = 0
            for (game, expected) in slate {
                var request = KyroSportsStreamMatchRequest(game: game, now: now)
                request.useIntelligence = true
                request.useBatch2Evidence = exact
                let result = KyroSportsStreamMatcher.match(request: request, index: index, guide: guide, guideKeys: keys)
                let automatic = result.autoPlayCandidates.map(\.channel.id)
                var seen = Set<String>()
                let ranked = (automatic + result.matches.map(\.channel.id) + result.rankedManualCandidates.map(\.channel.id))
                    .filter { seen.insert($0).inserted }
                if !expected.isEmpty {
                    positives += 1
                    if let first = ranked.first, expected.contains(first) { top1 += 1 }
                    if !expected.isDisjoint(with: ranked.prefix(3)) { top3 += 1 }
                    if !expected.isDisjoint(with: automatic) { auto += 1 }
                }
                falseAuto += automatic.filter { !expected.contains($0) }.count
                if exact {
                    T.check(Set(automatic) == expected, "only the labeled exact feeds for \(game.id): \(automatic.sorted()) vs \(expected.sorted())")
                }
            }
            print("Independent multi-feed slate Batch \(exact ? 2 : 1): top1=\(top1)/\(positives) top3=\(top3)/\(positives) auto=\(auto)/\(positives) false-auto-feeds=\(falseAuto)")
            if exact { T.check(falseAuto == 0 && top1 == positives, "held-out ranking and automatic gates agree") }
        }
    }

    private static func extendedSessions() {
        func classify(_ event: KyroSportsExtendedEvent, _ title: String, guide: EPGProgram? = nil) -> KyroSportsExtendedAdapter.Verdict {
            KyroSportsExtendedAdapter.assess(channel: T.channel("fixture", title), program: guide,
                                            guideIsStale: false, event: event, now: now)
        }
        let ufc = KyroSportsExtendedEvent(discipline: .combat, title: "UFC 312", participants: [["luis", "ortiz"], ["dan", "cook"]],
                                         seriesTokens: ["ufc", "312"], eventPhrase: [], startTime: start, broadcast: "ESPN+", isMainCard: true)
        T.check(classify(ufc, "UFC 312 Prelims: Luis Ortiz vs Dan Cook 12/11 10:10 AM ET") == .rejected("prelimsNotMainCard"),
                "prelims do not identify the main card")
        T.check(classify(ufc, "UFC 312 Main Card: Luis Ortiz vs Dan Cook 12/11 10:10 AM ET") == .verified, "dated UFC main card")
        T.check(classify(ufc, "ESPN+ UFC 312 Main Card: Luis Ortiz vs Dan Cook") == .uncertain, "network alone does not corroborate time")
        for (series, race) in [(["formula", "1"], ["abu", "dhabi", "grand", "prix"]), (["nascar"], ["daytona", "500"])] {
            let event = KyroSportsExtendedEvent(discipline: .motorsports, title: race.joined(separator: " "), participants: [],
                                                seriesTokens: series, eventPhrase: race, startTime: start, broadcast: "FOX", isMainCard: false)
            let name = (series + race).joined(separator: " ")
            T.check(classify(event, "\(name) Qualifying 12/11 10:10 AM ET") == .rejected("nonRaceSession"), "reject qualifying")
            T.check(classify(event, "\(name) Race 12/11 10:10 AM ET") == .verified, "verify dated race")
            T.check(classify(event, "\(name) Race 12/11 10:10 AM PT") == .uncertain, "wrong zone does not corroborate the race")
        }
        let cbb = KyroSportsExtendedEvent(discipline: .ncaab, title: "College Basketball", participants: [["duke"], ["virginia"]],
                                         seriesTokens: [], eventPhrase: [], startTime: start, broadcast: nil, isMainCard: false)
        T.check(classify(cbb, "NCAAF Duke vs Virginia 12/11 10:10 AM ET") == .rejected("otherSport"), "NCAA sport code veto")
        T.check(classify(cbb, "NCAAB Duke vs Virginia 12/11 10:10 AM ET") == .verified, "dated college basketball")
    }
}
#endif
