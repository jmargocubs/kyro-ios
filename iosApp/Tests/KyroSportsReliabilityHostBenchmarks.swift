#if KYRO_SPORTS_RANKING_HOST_TESTS
import Foundation

@MainActor
enum KyroSportsReliabilityHostBenchmarks {
    private typealias Test = KyroSportsBroadcastRankingHostChecks

    struct MatchCase {
        let name: String
        let game: KyroSportsGame
        let channels: [LiveTVChannel]
        // Explicit labels for fixture channels, not predictions from matcher output.
        let expected: Set<String>
        var listings: [(String, String)] = []
        var start: Date { game.startTime! } // Every dated fixture sets a start.

        func guide() -> EPGIndex? {
            guard !listings.isEmpty else { return nil }
            let document = EPGDocument(channels: listings.map { EPGChannel(id: $0.0, displayNames: [$0.0]) },
                                       programs: listings.map {
                EPGProgram(channelID: $0.0, start: start, end: start.addingTimeInterval(7_200), title: $0.1)
            })
            return try! EPGIndex(document: document, fetchedAt: start, now: start, limits: EPGLimits())
        }
    }

    private static func date(_ timestamp: String) -> Date {
        ISO8601DateFormatter().date(from: timestamp)!
    }

    private static func cases() -> [MatchCase] {
        // Participants and times from existing minimized ESPN test responses. IPTV
        // names, categories and negative labels are authored test data; no live
        // provider catalog, guide ID, address, or account went into this corpus.
        let bills = Test.team("Bills", "Buffalo", "BUF", .nfl)
        let ravens = Test.team("Ravens", "Baltimore", "BAL", .nfl)
        let pacers = Test.team("Pacers", "Indiana", "IND", .nba)
        let wizards = Test.team("Wizards", "Washington", "WSH", .nba)
        let leafs = Test.team("Maple Leafs", "Toronto", "TOR", .nhl)
        let avs = Test.team("Avalanche", "Colorado", "COL", .nhl)
        let brewers = Test.team("Brewers", "Milwaukee", "MIL", .mlb)
        let rays = Test.team("Rays", "Tampa Bay", "TB", .mlb)
        let nfl = Test.game(ravens, at: bills, broadcast: "CBS", id: "401873026", start: date("2026-11-01T18:00:00Z"))
        let nba = Test.game(wizards, at: pacers, id: "401909966", start: date("2026-11-12T00:00:00Z"))
        let nhl = Test.game(avs, at: leafs, id: "401892683", start: date("2026-11-11T00:00:00Z"))
        let mlb = Test.game(brewers, at: rays, id: "401908046", start: date("2026-10-29T00:00:00Z"))
        let yearTurn = Test.game(avs, at: leafs, id: "synthetic-year-turn", start: date("2027-01-01T00:15:00Z"))
        let reverseYearTurn = Test.game(wizards, at: pacers, id: "synthetic-europe-year-turn",
                                        start: date("2026-12-31T23:45:00Z"))
        func ch(_ id: String, _ name: String, _ group: String) -> LiveTVChannel {
            Test.channel(id, name, group: group)
        }
        return [
            .init(name: "NFL aliases and alternates", game: nfl, channels: [
                ch("main", "NFL 01: Baltimore Ravens @ Buffalo Bills 2026-11-01", "NFL"),
                ch("alt", "NFL 02: BAL @ Buffalo Bills 11/01 (away feed)", "NFL"),
                ch("replay", "NFL 03: Ravens @ Bills (Replay)", "NFL"),
                ch("national", "CBS East FHD", "Sports")
            ], expected: ["main", "alt"]),
            .init(name: "NBA Eastern date at UTC midnight", game: nba, channels: [
                ch("east", "NBA 12: Washington Wizards @ Indiana Pacers 11/11 7 PM ET", "NBA"),
                ch("regional", "Indiana Pacers @ Washington Wizards 11/12 (Home Feed)", "NBA"),
                ch("stale", "NBA 08: Wizards @ Pacers 11/08", "NBA"),
                ch("cross-sport", "Wizards @ Pacers", "NFL")
            ], expected: ["east", "regional"]),
            .init(name: "NHL league and wrong opponent", game: nhl, channels: [
                ch("exact", "NHL 12: Colorado Avalanche @ Toronto Maple Leafs 2026-11-10", "NHL"),
                ch("wrong", "NHL 13: Colorado Avalanche @ Boston Bruins", "NHL"),
                ch("past-year", "NHL 14: Avalanche @ Maple Leafs 2025-11-10", "NHL")
            ], expected: ["exact"]),
            .init(name: "Ambiguous regional network without a matchup", game: nfl, channels: [
                ch("network", "CBS Sports Network HD", "Sports"), ch("short", "BUF programming", "NFL")
            ], expected: []),
            // Fixed evaluation cases, not fed back into ranking weights. The first
            // uses existing event data; the year-boundary cases shift the start to
            // isolate provider-clock behavior rather than claim these games aired.
            .init(name: "held-out MLB alternate and stale", game: mlb, channels: [
                ch("alternate", "MLB 22: Milwaukee Brewers vs Tampa Bay Rays 28 Oct (Away)", "MLB"),
                ch("stale", "MLB 23: Brewers @ Rays 10/20", "MLB"),
                ch("unrelated", "MLB 24: Tampa Bay Rays @ New York Yankees", "MLB")
            ], expected: ["alternate"]),
            .init(name: "held-out Eastern New Year", game: yearTurn, channels: [
                ch("yearless", "NHL 01: Avalanche @ Maple Leafs Dec 31 7:15 PM ET", "NHL"),
                ch("previous-explicit", "NHL 02: Avalanche @ Maple Leafs 2026-12-31", "NHL"),
                ch("next-explicit", "NHL 03: Avalanche @ Maple Leafs 2027-12-31", "NHL")
            ], expected: ["yearless", "previous-explicit"]),
            .init(name: "held-out European New Year", game: reverseYearTurn, channels: [
                ch("yearless", "NBA 01: Wizards @ Pacers 1 Jan (EU)", "NBA"),
                ch("wrong-year", "NBA 02: Wizards @ Pacers 2026-01-01", "NBA")
            ], expected: ["yearless"]),
            .init(name: "held-out regional guide distinguishes affiliates", game: nfl, channels: [
                Test.channel("local-game", "CBS Region East HD", guide: "regional-east"),
                Test.channel("local-other", "CBS Region West HD", guide: "regional-west")
            ], expected: ["local-game"], listings: [
                ("regional-east", "NFL Football: Baltimore Ravens at Buffalo Bills"),
                ("regional-west", "NFL Football: Denver Broncos at Kansas City Chiefs")
            ])
        ]
    }

    static func run(measure: Bool, baseline: Bool) {
        let originalZone = NSTimeZone.default
        NSTimeZone.default = TimeZone(secondsFromGMT: 0)!
        defer { NSTimeZone.default = originalZone }
        let labeled = cases()
        for (name, subset) in [("development", Array(labeled.prefix(4))), ("held-out", Array(labeled.dropFirst(4)))] {
            var tp = 0, fp = 0, fn = 0, covered = 0, offeredEvents = 0
            var autoTP = 0, autoFP = 0, autoFN = 0, autoCovered = 0, autoOffered = 0, negativeOffers = 0
            for item in subset {
                let result = KyroSportsStreamMatcher.matchSynchronously(
                    request: .init(game: item.game, now: item.start), channels: item.channels, guide: item.guide())
                let actual = Set(Test.ids(result))
                let auto = Set(result.autoPlayCandidates.map(\.channel.id))
                let matches = actual.intersection(item.expected)
                let autoMatches = auto.intersection(item.expected)
                tp += matches.count
                fp += actual.subtracting(item.expected).count
                fn += item.expected.subtracting(actual).count
                autoTP += autoMatches.count
                autoFP += auto.subtracting(item.expected).count
                autoFN += item.expected.subtracting(auto).count
                if !matches.isEmpty { covered += 1 }
                if !actual.isEmpty { offeredEvents += 1 }
                if !autoMatches.isEmpty { autoCovered += 1 }
                if !auto.isEmpty { autoOffered += 1 }
                if item.expected.isEmpty, !actual.isEmpty { negativeOffers += 1 }
                if item.expected.isEmpty || !item.listings.isEmpty || (!baseline && item.name.contains("New Year")) {
                    Test.check(actual == item.expected, item.name)
                    Test.check(auto.isSubset(of: item.expected), "\(item.name): no false automatic candidate")
                }
                if actual != item.expected {
                    print("\(item.name): missing=\(item.expected.subtracting(actual).sorted()) false=\(actual.subtracting(item.expected).sorted())")
                }
            }
            let available = subset.filter { !$0.expected.isEmpty }.count
            func fraction(_ numerator: Int, _ denominator: Int) -> String {
                denominator == 0 ? "n/a" : "\(numerator)/\(denominator)"
            }
            print("\(name) listed: precision=\(fraction(tp, tp + fp)) recall=\(fraction(tp, tp + fn)) positive-event coverage=\(covered)/\(available) offers=\(offeredEvents)/\(subset.count) negative-offers=\(negativeOffers)/\(subset.count - available)")
            print("\(name) auto: precision=\(fraction(autoTP, autoTP + autoFP)) recall=\(fraction(autoTP, autoTP + autoFN)) positive-event coverage=\(autoCovered)/\(available) offers=\(autoOffered)/\(subset.count)")
        }
        if measure { benchmark(workload: labeled[0]) }
    }

    private static func benchmark(workload: MatchCase) {
        let game = workload.game
        let start = workload.start
        let request = KyroSportsStreamMatchRequest(game: game, now: start)
        let background = (0..<39_800).map {
            Test.channel("catalog-\($0)", "US News \($0 % 997) Region \($0 % 73) FHD",
                         group: "\(["News", "Local", "Entertainment", "International"][$0 % 4]) \($0 % 17)")
        }
        // Reused event slots and affiliates create naturally hot postings.
        let slots = (0..<120).map {
            Test.channel("slot-\($0)", "NFL \($0): Baltimore Ravens @ Buffalo Bills 10/20 8 PM ET", group: "NFL")
        }
        let affiliates = (0..<80).map { Test.channel("region-\($0)", "CBS Region \($0) HD", group: "Sports") }
        let channels = background + slots + affiliates + workload.channels
        let index = KyroSportsChannelIndex.build(channels: channels)!
        let listings = (0..<2_000).map { i in
            EPGProgram(channelID: "catalog-\(i)", start: start, end: start.addingTimeInterval(10_800),
                       title: i.isMultiple(of: 5) ? "Baltimore Ravens @ Buffalo Bills" : "Regional news \(i)")
        }
        let document = EPGDocument(channels: listings.map { EPGChannel(id: $0.channelID, displayNames: [$0.channelID]) },
                                   programs: listings)
        let guide = try! EPGIndex(document: document, fetchedAt: start, now: start, limits: EPGLimits())
        let guideKeys = index.guideKeyMap(for: guide)!
        let warm = KyroSportsStreamMatcher.match(request: request, index: index, guide: nil, guideKeys: nil)
        let events = (0..<1_200).map { Test.game(game.away.team, at: game.home.team, id: "slate-\($0)", start: game.startTime) }
        let order = KyroSportLeague.allCases
        print("Workload: \(channels.count) catalog channels; \(listings.count) synthetic guide programs; \(warm.diagnostics.nameCandidates) name candidates; \(events.count) fixture schedule rows; zero network requests")
        sample("fresh local index (warm process)", n: 25) { KyroSportsChannelIndex.build(channels: channels)!.tokenCount }
        sample("warm name match", n: 150) {
            KyroSportsStreamMatcher.match(request: request, index: index, guide: nil, guideKeys: nil).diagnostics.acceptedMatches
        }
        sample("warm guide + name match", n: 100) {
            KyroSportsStreamMatcher.match(request: request, index: index, guide: guide, guideKeys: guideKeys).diagnostics.guideRows
        }
        sample("additional guide candidate pass (in-memory proxy)", n: 100) {
            KyroSportsStreamMatcher.guideCandidateKeys(guide: guide, request: request).count
        }
        sample("main actor schedule aggregation + collapsed rows", n: 125) {
            let schedule = KyroSportsDaySchedule.aggregate([events], on: start, calendar: .current)
            return KyroSportsScheduleLayout.disclosureRows(for: schedule, order: order, expanded: []).count
        }
        let calendar = Calendar(identifier: .gregorian)
        sample("date parser batch of 120 reused slots", n: 150) {
            slots.filter { KyroSportsEventNameDate.check($0.name, event: game.startTime, calendar: calendar) == .conflicts }.count
        }
    }

    private static func sample(_ name: String, n: Int, body: () -> Int) {
        for _ in 0..<5 { _ = body() }
        var checksum = 0
        let observations = (0..<n).map { _ in
            let started = DispatchTime.now().uptimeNanoseconds
            checksum += body()
            return Double(DispatchTime.now().uptimeNanoseconds - started) / 1_000_000
        }.sorted()
        func percentile(_ p: Double) -> Double { observations[Int(ceil(Double(n) * p)) - 1] }
        print(String(format: "%@ n=%d ms p50=%.3f p95=%.3f p99=%.3f checksum=%d",
                     name, n, percentile(0.50), percentile(0.95), percentile(0.99), checksum))
    }
}
#endif
