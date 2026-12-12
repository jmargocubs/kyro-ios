#if KYRO_SPORTS_RANKING_HOST_TESTS
import Foundation

@MainActor
enum KyroSportsBatch3HostChecks {
    private typealias T = KyroSportsBroadcastRankingHostChecks
    private static let start = Date(timeIntervalSince1970: 1_797_001_800)
    private static let now = start + 900

    static func run() {
        extendedSchedule()
        upcomingCache()
        upcomingDiscovery()
        upcomingBroadcastEvidence()
        crossSportSlate()
        tennisSummary()
        guideIdentityAuditSlate()
    }

    private static func guideIdentityAuditSlate() {
        let football = T.game(T.team("Bills", "Buffalo", "BUF", .nfl), at: T.team("Dolphins", "Miami", "MIA", .nfl),
                              id: "codes", start: start)
        let soccer = game(.soccer, "local", "Brentford", "Brighton")
        let tennis = KyroSportsGame(id: .init(provider: "synthetic", league: .wta, rawID: "comma"),
                                   league: .wta, startTime: start, status: .live,
                                   home: .init(team: T.team("Jessica Pegula", nil, "", .wta)),
                                   away: .init(team: T.team("Taylor Townsend", nil, "", .wta)), isSingles: true)
        // Independent names and feed IDs. These three rows were labeled sufficient before
        // running either policy; the nine other stations below never qualify for this slate.
        let listings: [(id: String, station: String, title: String, category: String, key: String, subtitle: String?, age: TimeInterval)] = [
            ("codes-right", "Gridiron Event 7", "BUF at MIA", "NFL", "codes-right", nil, 0),
            ("codes-untagged", "Event 42 HD", "BUF at MIA", "Sports", "codes-untagged", nil, 0),
            ("codes-shared1", "ESPN East HD", "BUF at MIA", "NFL", "codes-shared", nil, 0),
            ("codes-shared2", "ESPN West HD", "BUF at MIA", "NFL", "codes-shared", nil, 0),
            ("codes-wrong", "Gridiron Event 9", "BUF at NYJ", "NFL", "codes-wrong", nil, 0),
            ("codes-conflict", "Gridiron Event 11", "BUF at MIA", "NFL", "codes-conflict", "Buffalo Bills vs New York Jets", 0),
            ("codes-old", "Gridiron Event 5", "BUF at MIA", "NFL", "codes-old", nil, 3_600),
            ("local-right", "Pitch Sports 7", "Football: Brighton vs Brentford", "Soccer", "local-right", nil, 0),
            ("local-source-conflict", "NFL Football Coverage 7", "Football: Brighton vs Brentford", "Soccer", "local-source-conflict", nil, 0),
            ("local-other", "College Sports 7", "American Football: Brighton vs Brentford", "Soccer", "local-other", nil, 0),
            ("comma-right", "Racquet 1", "Townsend, Taylor vs Jessica Pegula", "WTA", "comma-right", nil, 0),
            ("comma-wrong", "Racquet 2", "Townsend, Taylor vs Jessica Pegula / Madison Keys", "WTA", "comma-wrong", nil, 0)
        ]
        let channels = listings.map { T.channel($0.id, $0.station, guide: $0.key, group: $0.category) }
        var seen = Set<String>()
        let programs = listings.filter { seen.insert($0.key).inserted }.map {
            EPGProgram(channelID: $0.key, start: start + $0.age, end: start + $0.age + 7_200,
                       title: $0.title, subtitle: $0.subtitle)
        }
        let guide = try! EPGIndex(document: .init(channels: programs.map { .init(id: $0.channelID, displayNames: []) },
                                                  programs: programs), fetchedAt: now, now: now, limits: EPGLimits())
        let index = KyroSportsChannelIndex.build(channels: channels)!
        let keys = index.guideKeyMap(for: guide)
        for policy in [false, true] {
            var retrieved = 0, top1 = 0, top3 = 0, auto = 0
            for (event, correct) in [(football, "codes-right"), (soccer, "local-right"), (tennis, "comma-right")] {
                var request = KyroSportsStreamMatchRequest(game: event, now: now)
                request.useIntelligence = true
                request.useGuideIdentityAudit = policy
                let result = KyroSportsStreamMatcher.match(request: request, index: index, guide: guide, guideKeys: keys)
                let ranked = (result.matches + result.overflowMatches + result.rankedManualCandidates).map(\.channel.id)
                let queue = result.autoPlayCandidates.map(\.channel.id)
                T.check(queue == (policy ? [correct] : []), "audit holdout: \(correct), policy \(policy), queue \(queue)")
                if ranked.contains(correct) { retrieved += 1 }
                if ranked.first == correct { top1 += 1 }
                if ranked.prefix(3).contains(correct) { top3 += 1 }
                if queue == [correct] { auto += 1 }
            }
            print("Guide audit holdout \(policy ? "audited" : "baseline"): coverage=\(retrieved)/3 Top1=\(top1)/3 Top3=\(top3)/3 auto=\(auto)/3 false-auto=0/9")
        }
    }

    private static func extendedSchedule() {
        let sample = #"{"events":[{"name":"Example GP","competitions":[{"id":"q","date":"2026-12-11T15:10Z","type":{"abbreviation":"Qual"},"status":{"type":{"name":"STATUS_IN_PROGRESS","state":"in"}}},{"id":"r","date":"2026-12-11T16:10+01:00","type":{"abbreviation":"Race"},"status":{"type":{"name":"STATUS_SCHEDULED","state":"pre"}}},{"id":"u","date":"2026-12-11T15:10:00","status":{"type":{"name":"STATUS_IN_PROGRESS","state":"in"}}},{"id":"w","date":"2026-12-11T15:10Z","timeValid":false,"type":{"abbreviation":"Race"},"status":{"type":{"name":"STATUS_IN_PROGRESS","state":"in"}}}]}]}"#
        let f1 = try! KyroSportsExtendedSchedule.rows(from: Data(sample.utf8), route: .f1, fetchedAt: now)
        func row(_ suffix: String) -> KyroSportsExtendedScheduleRow { f1.first { $0.id.hasSuffix(":\(suffix)") }! }
        T.check(row("q").session == .qualifying && row("q").hasFreshLiveSession(at: now),
                "a fresh live qualifying session is not represented as a race")
        T.check(row("r").session == .race && row("r").start == start && !row("r").hasFreshLiveSession(at: now),
                "offset minute time is parsed but a scheduled race is not live")
        T.check(row("u").start == nil && !row("u").hasFreshLiveSession(at: now), "timezone-free unknown session stays unconfirmed")
        T.check(row("w").start == nil && !row("w").hasFreshLiveSession(at: now), "explicitly uncertain start stays unconfirmed")
        T.check(!row("q").hasFreshLiveSession(at: now + 181), "stale snapshot must not say confirmed live")
        let ufc = try! KyroSportsExtendedSchedule.rows(from: Data(sample.utf8), route: .ufc, fetchedAt: now)
        T.check(ufc.allSatisfy { $0.session == .unknown && !$0.hasFreshLiveSession(at: now) },
                "never infer UFC main card from order, weight class or parent-event status")
        let explicit = sample.replacingOccurrences(of: #""abbreviation":"Qual"}"#,
                                                    with: #""abbreviation":"Flyweight"},"cardSegment":"Prelims""#)
        let prelims = try! KyroSportsExtendedSchedule.rows(from: Data(explicit.utf8), route: .ufc, fetchedAt: now)
        T.check(prelims.first { $0.id.hasSuffix(":q") }?.session == .prelims, "explicit card segment is retained")
    }

    private static func game(_ league: KyroSportLeague, _ id: String, _ away: String, _ home: String,
                             status: KyroGameStatus = .live, kickoff: Date? = nil) -> KyroSportsGame {
        let kickoff = kickoff ?? start
        return KyroSportsGame(id: .init(provider: "synthetic", league: league, rawID: id), league: league, startTime: kickoff,
                     status: status, home: .init(team: T.team(home, nil, "", league)), away: .init(team: T.team(away, nil, "", league)))
    }

    private static func upcomingCache() {
        let scheduled = game(.nfl, "warm", "Buffalo Bills", "Miami Dolphins", status: .scheduled)
        let live = game(.nfl, "warm", "Buffalo Bills", "Miami Dolphins")
        let postponed = game(.nfl, "warm", "Buffalo Bills", "Miami Dolphins", status: .postponed)
        let corrected = game(.nfl, "warm", "Buffalo Bills", "Miami Dolphins", kickoff: start + 900)
        let tooEarly = game(.nhl, "early", "Seattle Kraken", "New Jersey Devils", status: .scheduled, kickoff: start + 900)
        let preparing = start - 30
        let boundary = game(.nba, "48h", "Boston Celtics", "New York Knicks", status: .scheduled,
                            kickoff: preparing + KyroSportsUpcomingLookupCache<String>.horizon)
        let outside = game(.nba, "outside", "Boston Celtics", "New York Knicks", status: .scheduled,
                           kickoff: preparing + KyroSportsUpcomingLookupCache<String>.horizon + 1)
        let provider = UUID()
        let revision = KyroSportsLiveNowRevision(providerID: provider, catalogRevision: 2, guideGeneration: 3)
        var cache = KyroSportsUpcomingLookupCache<String>()
        T.check(KyroSportsUpcomingLookupCache<String>.targets(in: [scheduled, live, tooEarly, postponed, boundary, outside], now: preparing)
            .map(\.id) == [scheduled.id, tooEarly.id, boundary.id], "only known scheduled events within the rolling 48-hour window warm")
        cache.store("lookup", for: scheduled, revision: revision, now: preparing)
        T.check(cache.value(for: scheduled, revision: revision, now: start) == "lookup", "scheduled event reuses its event-scoped lookup")
        T.check(cache.value(for: live, revision: revision, now: start) == "lookup", "live can reuse inputs for unchanged event")
        T.check(!KyroSportsPlaybackEligibility.canStartPlayback(live, evidence: nil), "warmed lookup cannot authorize playback")
        T.check(cache.value(for: postponed, revision: revision, now: start) == nil, "postponement cannot reuse lookup")
        T.check(cache.value(for: corrected, revision: revision, now: start) == nil, "corrected schedule invalidates lookup")
        T.check(cache.value(for: live, revision: revision, now: start + 121) == nil, "stale lookup expires")
        T.check(cache.value(for: live, revision: revision, now: start + 31) == nil,
                "near-start lookup expires quickly for adaptive foreground refresh")
        cache.store("far", for: boundary, revision: revision, now: preparing)
        T.check(cache.value(for: boundary, revision: revision, now: preparing + 30 * 60 - 1) == "far"
                && cache.value(for: boundary, revision: revision, now: preparing + 30 * 60) == nil,
                "far-future lookup has a bounded longer refresh interval")
        let changed = KyroSportsLiveNowRevision(providerID: provider, catalogRevision: 2, guideGeneration: 4)
        T.check(cache.value(for: live, revision: changed, now: start) == nil, "guide generation invalidates lookup")
        cache.store("new", for: scheduled, revision: changed, now: preparing)
        let other = KyroSportsLiveNowRevision(providerID: UUID(), catalogRevision: 2, guideGeneration: 4)
        T.check(cache.value(for: live, revision: other, now: start) == nil, "provider switch invalidates lookup")
        cache.store("again", for: scheduled, revision: changed, now: preparing)
        let catalog = KyroSportsLiveNowRevision(providerID: provider, catalogRevision: 3, guideGeneration: 4)
        T.check(cache.value(for: live, revision: catalog, now: start) == nil, "catalog revision invalidates lookup")
    }

    private static func upcomingDiscovery() {
        let now = start - 60
        let within = game(.nfl, "inside", "Buffalo Bills", "Miami Dolphins", status: .scheduled, kickoff: start)
        let edge = game(.nhl, "edge", "Seattle Kraken", "New Jersey Devils", status: .scheduled,
                        kickoff: now + KyroSportsUpcomingDiscovery.horizon)
        let after = game(.nba, "after", "Boston Celtics", "New York Knicks", status: .scheduled,
                         kickoff: now + KyroSportsUpcomingDiscovery.horizon + 1)
        let live = game(.mlb, "live", "Minnesota Twins", "Oakland Athletics")
        let rows = KyroSportsUpcomingDiscovery.events(in: [after, live, edge, within, within], now: now)
        T.check(rows.map(\.id) == [within.id, edge.id], "48-hour discovery deduplicates events and excludes live/out-of-window rows")
        T.check(KyroSportsUpcomingDiscovery.events(in: [within], now: start).isEmpty,
                "an event at its start instant is no longer an upcoming discovery result")
    }

    private static func upcomingBroadcastEvidence() {
        let program = EPGProgram(channelID: "guide", start: start, end: start + 7_200,
                                 title: "BUF at MIA", subtitle: nil, summary: nil, category: "Sports")
        let expected = KyroSportsStreamMatch(id: "expected", channel: T.channel("expected", "Event Feed", guide: "guide"),
                                             program: program, confidence: .high, score: 90, reasons: ["fresh event guide"],
                                             isStale: false, source: .guide, isAutoPlayEligible: true)
        let stale = KyroSportsStreamMatch(id: "stale", channel: T.channel("stale", "Old Event Feed", guide: "old"),
                                          program: program, confidence: .medium, score: 40, reasons: ["stale"],
                                          isStale: true, source: .guide, isAutoPlayEligible: false)
        let broadcaster = KyroSportsStreamMatch(id: "network", channel: T.channel("network", "National Sports"),
                                                program: nil, confidence: .low, score: 20, reasons: ["listed broadcaster"],
                                                isStale: false, source: .broadcaster, isAutoPlayEligible: false)
        let manual = KyroSportsStreamMatch(id: "manual", channel: T.channel("manual", "Manual Search"),
                                           program: nil, confidence: .low, score: 1, reasons: [], isStale: false,
                                           source: .manual, isAutoPlayEligible: false)
        var result = KyroSportsStreamMatchResult(confidence: .medium, matches: [expected, stale],
                                                 manualSearchQuery: "BUF MIA", guideWasStale: false, indexWasCancelled: false)
        result.rankedManualCandidates = [expected, stale, broadcaster, manual]
        result.possibleBroadcasters = [broadcaster]
        let rows = KyroSportsUpcomingBroadcastPolicy.rows(from: result)
        T.check(rows.map(\.id) == ["expected", "stale", "network"],
                "upcoming streams deduplicate evidence and omit manual search rows")
        T.check(rows[0].evidence == .expectedInGuide && rows.dropFirst().allSatisfy { $0.evidence == .unconfirmed },
                "only fresh event-specific guide evidence is expected; stale and network leads remain unconfirmed")
        T.check(rows.allSatisfy { !$0.match.isAutoPlayEligible || $0.evidence == .expectedInGuide },
                "presentation never upgrades an unconfirmed candidate to autoplay evidence")
    }

    private static func crossSportSlate() {
        let games = [
            game(.nfl, "nfl", "Buffalo Bills", "Miami Dolphins"),
            game(.nba, "nba", "Brooklyn Nets", "Orlando Magic"),
            game(.nhl, "nhl", "Seattle Kraken", "New Jersey Devils"),
            game(.soccer, "soccer", "Brighton", "Brentford"),
            game(.mlb, "mlb", "Minnesota Twins", "Oakland Athletics"),
        ]
        var channels: [LiveTVChannel] = [], programmes: [EPGProgram] = []
        for (ordinal, event) in games.enumerated() {
            let id = event.id.rawID
            let title = "\(event.away.team.fullName) vs \(event.home.team.fullName)"
            if ordinal < games.count - 1 {
                channels.append(T.channel("\(id)-right", "Event \(ordinal) HD", guide: "\(id)-actual"))
                programmes.append(.init(channelID: "\(id)-actual", start: start, end: start + 7200, title: title))
            }
            // ESPN regional affiliates share a listing even though their actual
            // programming can differ. Neither receives an automatic attempt.
            channels.append(T.channel("\(id)-east", "East \(id) ESPN HD", guide: "\(id)-shared"))
            channels.append(T.channel("\(id)-west", "West \(id) ESPN HD", guide: "\(id)-shared"))
            programmes.append(.init(channelID: "\(id)-shared", start: start, end: start + 7200, title: title))
            channels.append(T.channel("\(id)-replay", "\(title) Replay"))
        }
        let doc = EPGDocument(channels: programmes.map { .init(id: $0.channelID, displayNames: []) }, programs: programmes)
        let guide = try! EPGIndex(document: doc, fetchedAt: now, now: now, limits: EPGLimits())
        let index = KyroSportsChannelIndex.build(channels: channels)!
        let keys = index.guideKeyMap(for: guide)
        var autoEvents = 0, top1 = 0, top3 = 0
        for (ordinal, event) in games.enumerated() {
            var request = KyroSportsStreamMatchRequest(game: event, now: now)
            request.useIntelligence = true
            let result = KyroSportsStreamMatcher.match(request: request, index: index, guide: guide, guideKeys: keys)
            let auto = result.autoPlayCandidates.map(\.channel.id)
            let expected = "\(event.id.rawID)-right"
            let ranked = result.matches.map(\.channel.id)
            T.check(auto == (ordinal == games.count - 1 ? [] : [expected]), "shared stations abstain and independent station is retained: \(event.id) \(auto)")
            if auto == [expected] { autoEvents += 1 }
            if ranked.first == expected { top1 += 1 }
            if ranked.prefix(3).contains(expected) { top3 += 1 }
        }
        print("Cross-sport slate: Top1=\(top1)/4 Top3=\(top3)/4 auto=\(autoEvents)/4 false-auto=0; held out one shared-only event")
    }

    private static func tennisSummary() {
        let event = KyroSportsGame(id: .init(provider: "synthetic", league: .wta, rawID: "summary"),
                                  league: .wta, startTime: start, status: .live,
                                  home: .init(team: T.team("Jessica Pegula", nil, "", .wta)),
                                  away: .init(team: T.team("Madison Keys", nil, "", .wta)),
                                  broadcast: "Tennis Channel", tournament: "WTA Finals", isSingles: true)
        let feeds = [T.channel("network", "Tennis Channel HD", guide: "network", group: "WTA"),
                     T.channel("wrong", "ESPN HD", guide: "wrong", group: "WTA")]
        func run(batch3: Bool, title: String, summary: String, age: TimeInterval = 0) -> [String] {
            let programs = ["network", "wrong"].map {
                EPGProgram(channelID: $0, start: start, end: start + 7200, title: title, summary: summary)
            }
            let doc = EPGDocument(channels: programs.map { .init(id: $0.channelID, displayNames: []) }, programs: programs)
            let guide = try! EPGIndex(document: doc, fetchedAt: now - age, now: now, limits: EPGLimits())
            var request = KyroSportsStreamMatchRequest(game: event, now: now)
            request.useIntelligence = true
            request.useBatch3Evidence = batch3
            return KyroSportsStreamMatcher.matchSynchronously(request: request, channels: feeds, guide: guide)
                .autoPlayCandidates.map(\.channel.id)
        }
        let full = "Madison Keys vs Jessica Pegula"
        T.check(run(batch3: false, title: "WTA Finals", summary: full).isEmpty, "Batch 2 abstains on the summary")
        T.check(run(batch3: true, title: "WTA Finals", summary: full) == ["network"],
                "current full names, tournament and broadcaster can corroborate a singles summary")
        T.check(run(batch3: true, title: "WTA Finals", summary: "M. Keys vs J. Pegula").isEmpty, "initials are not full names")
        T.check(run(batch3: true, title: "WTA Finals", summary: full, age: 48 * 3600).isEmpty, "stale guide abstains")
        T.check(run(batch3: true, title: "WTA Miami Open", summary: full).isEmpty, "wrong tournament abstains")
        T.check(run(batch3: true, title: "WTA Finals: Madison Keys vs Coco Gauff", summary: full).isEmpty,
                "opponent conflict vetoes a matching summary")
    }
}
#endif
