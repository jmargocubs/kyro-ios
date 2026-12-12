#if KYRO_SPORTS_SQLITE_HOST_TESTS
import Darwin
import Foundation
import SQLite3

/// Host-only: same catalog and XMLTV SQLite engines as the app, synthesized inputs.
enum KyroSportsSQLiteHostBenchmarks {
    private typealias Test = KyroSportsBroadcastRankingHostChecks
    private static let provider = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
    private static let other = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
    private static let hidden: Set<String> = ["Hidden ' Local", "Hidden Sports"]
    private static let now = ISO8601DateFormatter().date(from: "2026-12-10T20:00:00Z")!
    private static let useIntelligence = CommandLine.arguments.contains("--sqlite-intelligence")
    private static let useSelectivePlan = CommandLine.arguments.contains("--sqlite-name-after")
        || CommandLine.arguments.contains(where: { $0.hasPrefix("--sqlite-category-") })
        || CommandLine.arguments.contains("--sqlite-resource") || useIntelligence
    private struct Scenario {
        let name: String
        let game: KyroSportsGame
        let expected: Set<String>
    }

    @MainActor static func run() async throws {
        let originalZone = NSTimeZone.default
        NSTimeZone.default = TimeZone(secondsFromGMT: 0)!
        defer { NSTimeZone.default = originalZone }
        let baseline = CommandLine.arguments.contains("--sqlite-baseline")
        let root = URL(fileURLWithPath: CommandLine.arguments.last!, isDirectory: true)
        let guideURL = root.appendingPathComponent("synthetic-guide.sqlite")
        let catalogURL = root.appendingPathComponent("channels.sqlite")
        let store = try LiveTVChannelCatalogStore(directory: root)
        func ch(_ id: String, _ name: String, _ category: String = "Sports", key: String? = nil,
                artwork: Bool = false, owner: UUID = provider) -> LiveTVChannel {
            LiveTVChannel(id: "\(owner.uuidString):\(id)", guideID: key, name: name, streamURL: URL(string: "https://example.invalid/\(id)")!,
                          logoURL: artwork ? URL(string: "https://example.invalid/logo/\(id).png") : nil,
                          category: category)
        }
        var visible = [
            ch("nfl-home", "NFL 01 Baltimore Ravens @ Buffalo Bills", "NFL"),
            ch("nfl-alt", "NFL 02 BAL @ Buffalo Bills Away Feed", "NFL"),
            ch("nfl-stale", "NFL Baltimore Ravens @ Buffalo Bills 11/01", "NFL"),
            ch("nfl-replay", "NFL Baltimore Ravens @ Buffalo Bills Replay", "NFL"),
            ch("nfl-hidden", "NFL Baltimore Ravens @ Buffalo Bills", "Hidden Sports"),
            ch("regional", "Local East HD", key: "  EAST-HOT  "),
            ch("regional-backup", "Local East SD", key: "east-hot"),
            ch("regional-hidden", "Local East Hidden", "Hidden ' Local", key: "east-hot"),
            ch("regional-wrong", "Local West HD", key: "west-other"),
            ch("nba", "NBA Washington Wizards @ Indiana Pacers", "NBA"),
            ch("nba-other-sport", "Washington Wizards @ Indiana Pacers", "NFL"),
            ch("nba-alternate", "NBA IND vs Washington Wizards 12/11", "NBA"),
            ch("tennis", "ATP 04 Carlos Alcaraz vs Jannik Sinner", "ATP"),
            ch("tennis-false", "WTA 01 Carlos Alcaraz vs Jannik Sinner", "WTA"),
            ch("tennis-old", "ATP 06 Carlos Alcaraz vs Jannik Sinner 2025-12-10", "ATP")
        ]
        #if KYRO_SPORTS_SQLITE_NAME_PLAN_TESTS
        visible += [
            ch("nhl", "NHL 11 Montréal Canadiens @ Boston Bruins", "NHL"),
            ch("nhl-alt", "NHL BOS vs Montréal Canadiens (Away Feed)", "NHL"),
            ch("nhl-replay", "NHL Montréal Canadiens @ Boston Bruins (Replay)", "NHL"),
            ch("nhl-category", "Catalog Event 18", "Montréal Canadiens Boston Bruins"),
            ch("nhl-hidden", "NHL Montréal Canadiens @ Boston Bruins", "Hidden ' Local"),
            ch("nhl-reserve", "NHL Montréal Canadiens @ New York Rangers", "NHL"),
            ch("wta", "WTA 02 Świątek vs Sabalenka", "WTA"),
            ch("wta-old", "WTA Świątek vs Sabalenka 2025-12-10", "WTA"),
            ch("unclear", "VTB 01 Tigers Event", "Sports")
        ]
        #endif
        #if KYRO_SPORTS_SQLITE_CATEGORY_TESTS
        visible += [
            ch("art-none", "Affiliate without a logo", "Local test"),
            ch("art-first", "First logo by ordinal", "Local test", artwork: true),
            ch("art-second", "Later favorite logo", "Local test", artwork: true),
            ch("artless", "Independent without artwork", "Artless test"),
            ch("soccer", "SOCCER Arsenal vs Chelsea 12/10", "Soccer"),
            ch("soccer-replay", "SOCCER Arsenal vs Chelsea (Replay)", "Soccer"),
            ch("soccer-away", "SOCCER Chelsea vs Arsenal (Away Feed)", "Soccer")
        ]
        #endif
        #if KYRO_RESOURCE_SOAK_HOST_TESTS
        visible += [
            ch("mlb", "MLB Tampa Bay Rays @ Baltimore Orioles", "MLB"),
            ch("mlb-alt", "MLB BAL vs Tampa Bay Rays away feed", "MLB"),
            ch("mlb-stale", "MLB Tampa Bay Rays @ Baltimore Orioles 2025-12-10", "MLB"),
            ch("mlb-hidden", "MLB Tampa Bay Rays @ Baltimore Orioles", "Hidden Sports")
        ]
        #endif
        for start in stride(from: 0, to: 100_000, by: 1_000) {
            let chunk = (start..<start + 1_000).map { n in
                let name = n.isMultiple(of: 50) ? "US ESPN Event \(n)" : "US Channel \(n) Regional HD"
                #if KYRO_SPORTS_SQLITE_NAME_PLAN_TESTS
                let markers = (n < 1024 ? " Capexact" : "") + (n < 1025 ? " Capover" : "")
                #else
                let markers = ""
                #endif
                #if KYRO_SPORTS_SQLITE_CATEGORY_TESTS
                let artwork = n.isMultiple(of: 7)
                #else
                let artwork = false
                #endif
                return ch("c\(n)", name + markers, "Category \(n % 73)", key: "c\(n)", artwork: artwork)
            }
            _ = try await store.stage(chunk, providerID: provider, generation: "current", startingOrdinal: start)
        }
        _ = try await store.stage(visible, providerID: provider, generation: "current", startingOrdinal: 100_000)
        try await store.promote(providerID: provider, generation: "current", expectedCount: 100_000 + visible.count)
        _ = try await store.stage([ch("foreign", "NFL Baltimore Ravens @ Buffalo Bills", key: "east-hot", owner: other)],
                                  providerID: other, generation: "other", startingOrdinal: 0)
        try await store.promote(providerID: other, generation: "other", expectedCount: 1)
        _ = try await store.stage([ch("staged", "NFL Baltimore Ravens @ Buffalo Bills", key: "east-hot")],
                                  providerID: provider, generation: "not-active", startingOrdinal: 0)
        #if KYRO_SPORTS_SQLITE_CATEGORY_TESTS
        let updated = ch("other-new", "New generation", "Replacement", artwork: true, owner: other)
        _ = try await store.stage([updated], providerID: other, generation: "replacement", startingOrdinal: 0)
        try await verifyCategories(store, replacement: updated)
        #endif

        let fingerprint = Data([42])
        let programmeStart = "20261210200000 +0000"
        let programmeStop = "20261210230000 +0000"
        let guideRows = (0..<6_000).map { n in
            // 240 matching keys not present in the catalog -> exercise several real IN chunks.
            ("guide-only-\(n)", n < 240 ? "NFL Football: Baltimore Ravens at Buffalo Bills" : "Regional news \(n)")
        } + [("east-hot", "NFL Football: Baltimore Ravens at Buffalo Bills"), ("west-other", "NFL Football: Denver Broncos at Kansas City Chiefs")]
        let channels = guideRows.map { "<channel id=\"\($0.0)\"><display-name>\($0.0)</display-name></channel>" }.joined()
        let programmes = guideRows.map { key, title in
            "<programme channel=\"\(key)\" start=\"\(programmeStart)\" stop=\"\(programmeStop)\"><title>\(title)</title></programme>"
        }.joined()
        let build = try EPGSQLiteBuilder.build(xml: Data("<tv>\(channels)\(programmes)</tv>".utf8), filter: nil,
                                               limits: EPGLimits(), fetchedAt: now, providerID: provider,
                                               fingerprint: fingerprint, destination: guideURL)
        let guide = EPGIndex(sqlite: build.index, statistics: build.statistics)
        let cases = scenarios()
        let request = benchmarkRequest(cases[0].game)
        let lookupKeys = KyroSportsStreamMatcher.guideCandidateKeys(guide: guide, request: request)
        Test.check(guide.isSQLiteBacked && (201...300).contains(lookupKeys.count),
                   "must exercise the SQLite guide and three chunks: got \(lookupKeys.count) keys")
        print("Workload: \(100_000 + visible.count) active channels, 2 out-of-scope rows, \(guide.programCount) SQLite programmes, \(lookupKeys.count) guide keys, zero network requests; selective plan \(useSelectivePlan)")
        try plans(catalogURL, baseline: baseline)
        #if KYRO_SPORTS_SQLITE_NAME_PLAN_TESTS
        await searchParity(store)
        #endif

        var candidateHits = 0, matched = 0, autoMatched = 0, offered = 0, autoOffered = 0, positive = 0
        var positiveEvents = 0, coveredEvents = 0, autoCoveredEvents = 0, falseOffers = 0
        for item in cases {
            let request = benchmarkRequest(item.game)
            let result = await matches(store, guide: guide, request: request)
            let ids = Set(Test.ids(result.ranked).map(label))
            let auto = Set(result.ranked.autoPlayCandidates.map { label($0.channel.id) })
            #if KYRO_SPORTS_SQLITE_CATEGORY_TESTS
            if item.name.hasPrefix("NFL affiliates") {
                let ranked = result.ranked.matches + result.ranked.overflowMatches
                let eligible = ranked.filter(\.isAutoPlayEligible).map { label($0.channel.id) }
                Test.check(eligible.count == 4 && eligible.contains("regional-backup"), "backup is eligible before the retry cap")
                Test.check(auto.count == KyroSportsStreamMatcher.maximumAutoPlayCandidates && !auto.contains("regional-backup"),
                           "available backup stays listed; automatic retry cap is not bypassed")
                print("Auto cap evidence: eligible \(eligible); attempted selection \(auto.sorted())")
            }
            #endif
            let retrieved = Set(result.channels.map { label($0.id) })
            let hits = retrieved.intersection(item.expected)
            let excluded: Set<String> = ["regional-hidden", "nfl-hidden", "nhl-hidden", "mlb-hidden", "foreign", "staged"]
            Test.check(retrieved.isDisjoint(with: excluded), "provider, generation or visibility leak")
            Test.check(hits == item.expected, "\(item.name): retrieve every labeled positive")
            Test.check((useIntelligence ? item.expected.isSubset(of: ids) : ids == item.expected)
                       && auto.isSubset(of: item.expected),
                       "\(item.name) expected \(item.expected.sorted()), got \(ids.sorted()), auto \(auto.sorted())")
            candidateHits += hits.count
            matched += ids.intersection(item.expected).count
            autoMatched += auto.intersection(item.expected).count
            offered += ids.count
            autoOffered += auto.count
            positive += item.expected.count
            if item.expected.isEmpty { if !ids.isEmpty { falseOffers += 1 } }
            else { positiveEvents += 1 }
            if !ids.intersection(item.expected).isEmpty { coveredEvents += 1 }
            if !auto.intersection(item.expected).isEmpty { autoCoveredEvents += 1 }
            print("\(item.name): retrieved \(hits.count)/\(item.expected.count) labeled positives; offered \(ids.sorted()); eligible \(auto.sorted())")
        }
        print("\(Test.count) SQLite checks; \(cases.count) held-out synthetic events: candidate recall \(candidateHits)/\(positive); offered precision \(matched)/\(offered), recall \(matched)/\(positive); eligible precision \(autoMatched)/\(autoOffered), recall \(autoMatched)/\(positive)")
        print("Positive-event coverage listed \(coveredEvents)/\(positiveEvents), eligible \(autoCoveredEvents)/\(positiveEvents); negative offers \(falseOffers)/\(cases.count - positiveEvents)")

        #if KYRO_RESOURCE_SOAK_HOST_TESTS
        try await resourceSoak(store, root: root, request: request, guide: guide)
        return
        #else
        #if KYRO_SPORTS_SQLITE_CATEGORY_TESTS
        let useLegacy = CommandLine.arguments.contains("--sqlite-category-before")
        try await sample("reopen catalog + first category summary (warm OS cache)", n: 40) {
            let fresh = try LiveTVChannelCatalogStore(directory: root)
            let count = await summaries(fresh, legacy: useLegacy).count
            await fresh.close()
            return count
        }
        await sample("warm category summary", n: 100) {
            await summaries(store, legacy: useLegacy).count
        }
        let rows = await summaries(store, legacy: useLegacy)
        await sample("main actor category projection proxy", n: 100) {
            let visible = rows.filter { !hidden.contains($0.name) }
            let counts = Dictionary(uniqueKeysWithValues: visible.map { ($0.name, $0.channelCount) })
            let frequent = visible.enumerated().sorted {
                let lhs = ($0.element.favoriteCount, $0.element.channelCount)
                let rhs = ($1.element.favoriteCount, $1.element.channelCount)
                return lhs == rhs ? $0.offset < $1.offset : lhs > rhs
            }.prefix(4).map(\.element.name)
            return counts.count + frequent.count
        }
        await sample("warm first visible channel page", n: 100) {
            await store.page(providerID: provider, limit: 40, hiddenCategories: hidden).count
        }
        await store.close()
        let attrs = try FileManager.default.attributesOfItem(atPath: catalogURL.path)
        print("Closed SQLite catalog bytes: \(attrs[.size] ?? 0)")
        #else
        try await sample("reopen catalog + guide and first event (warm OS cache)", n: 25) {
            let fresh = try LiveTVChannelCatalogStore(directory: root)
            let index = EPGIndex(sqlite: EPGSQLiteIndex(guide: try EPGSQLiteGuide.open(guideURL, providerID: provider, fingerprint: fingerprint)))
            let result = await matches(fresh, guide: index, request: request)
            await fresh.close()
            return result.ranked.diagnostics.acceptedMatches
        }
        await sample("warm SQLite event path + index + rank", n: 75) {
            await matches(store, guide: guide, request: request).ranked.diagnostics.acceptedMatches
        }
        await sample("warm catalog SQL: normalized guide keys (3 chunks)", n: 100) {
            await store.channels(providerID: provider, guideKeys: lookupKeys, hiddenCategories: hidden).count
        }
        await sample("warm catalog SQL: name pages + dedup", n: 75) {
            await namePages(store, request: request).count
        }
        #if KYRO_SPORTS_SQLITE_NAME_PLAN_TESTS
        for query in ["Buffalo", "ESPN", "Channel"] {
            await sample("warm name page: \(query)", n: 75) {
                await namePage(store, query: query).count
            }
        }
        await sample("navigation proxy: category summary SQL", n: 25) {
            await store.categorySummaries(providerID: provider).count
        }
        #endif
        await sample("extra Sports window read on SQLite guide", n: 75) {
            KyroSportsStreamMatcher.guideCandidateKeys(guide: guide, request: request).count
        }
        await sample("navigation proxy: first visible channel page", n: 100) {
            await store.page(providerID: provider, limit: 40, hiddenCategories: hidden).count
        }
        await sample("search proxy: ESPN candidate extraction + off-main ranking", n: 100) {
            let rows = await store.searchCandidates(providerID: provider, query: "ESPN", limit: 2_100, hiddenCategories: hidden) ?? []
            return await Task.detached {
                LiveTVChannelRelevance.ranked(rows.map {
                    .init(id: $0.id, name: $0.name, category: $0.category, ordinal: $0.ordinal, guideID: $0.guideID)
                }, query: "ESPN").count
            }.value
        }
        let schedule = (0..<1_200).map {
            Test.game(request.game.away.team, at: request.game.home.team, id: "slate-\($0)", start: now)
        }
        await sample("main actor proxy: date schedule aggregate + collapsed rows", n: 100) {
            let games = KyroSportsDaySchedule.aggregate([schedule], on: now, calendar: .current)
            return KyroSportsScheduleLayout.disclosureRows(for: games, order: KyroSportLeague.allCases, expanded: []).count
        }
        await store.close()
        #if KYRO_SPORTS_SQLITE_NAME_PLAN_TESTS
        let attrs = try FileManager.default.attributesOfItem(atPath: catalogURL.path)
        print("Closed SQLite catalog bytes: \(attrs[.size] ?? 0)")
        #endif
        #endif
        #endif
    }

    private static func label(_ id: String) -> String {
        String(id.split(separator: ":", maxSplits: 1).last ?? "")
    }

    @MainActor private static func scenarios() -> [Scenario] {
        let ravens = Test.team("Ravens", "Baltimore", "BAL", .nfl)
        let bills = Test.team("Bills", "Buffalo", "BUF", .nfl)
        let wizards = Test.team("Wizards", "Washington", "WSH", .nba)
        let pacers = Test.team("Pacers", "Indiana", "IND", .nba)
        let alcaraz = Test.team("Carlos Alcaraz", nil, "CAR", .atp)
        let sinner = Test.team("Jannik Sinner", nil, "JAN", .atp)
        let rublev = Test.team("Andrey Rublev", nil, "AND", .atp)
        let dolphins = Test.team("Dolphins", "Miami", "MIA", .nfl)
        var result: [Scenario] = [
            .init(name: "NFL affiliates and reused slots", game: Test.game(ravens, at: bills, broadcast: "CBS", start: now),
                  expected: ["nfl-home", "nfl-alt", "regional", "regional-backup"]),
            .init(name: "NBA overnight alternate and wrong league", game: Test.game(wizards, at: pacers, start: now),
                  expected: ["nba", "nba-alternate"]),
            .init(name: "ATP exact names and wrong tour", game: Test.game(alcaraz, at: sinner, start: now), expected: ["tennis"]),
            .init(name: "ATP one participant only", game: Test.game(rublev, at: sinner, start: now), expected: []),
            .init(name: "NFL wrong matchup on same network", game: Test.game(dolphins, at: bills, broadcast: "CBS", start: now), expected: [])
        ]
        #if KYRO_SPORTS_SQLITE_NAME_PLAN_TESTS
        let montreal = Test.team("Canadiens", "Montréal", "MTL", .nhl)
        let boston = Test.team("Bruins", "Boston", "BOS", .nhl)
        let iga = Test.team("Iga Świątek", nil, "IGA", .wta)
        let aryna = Test.team("Aryna Sabalenka", nil, "ARY", .wta)
        let coco = Test.team("Coco Gauff", nil, "COC", .wta)
        result += [
            .init(name: "NHL diacritics, category-only and wrong opponent", game: Test.game(montreal, at: boston, start: now),
                  expected: ["nhl", "nhl-alt"]),
            .init(name: "WTA surname-only event", game: Test.game(iga, at: aryna, start: now), expected: ["wta"]),
            .init(name: "WTA same surname, wrong opponent", game: Test.game(iga, at: coco, start: now), expected: [])
        ]
        #endif
        #if KYRO_SPORTS_SQLITE_CATEGORY_TESTS
        let arsenal = Test.team("Arsenal", nil, "ARS", .soccer)
        let chelsea = Test.team("Chelsea", nil, "CHE", .soccer)
        let fulham = Test.team("Fulham", nil, "FUL", .soccer)
        result += [
            .init(name: "Soccer reversible home/away feed and replay", game: Test.game(arsenal, at: chelsea, start: now),
                  expected: ["soccer", "soccer-away"]),
            .init(name: "Soccer wrong opponent", game: Test.game(arsenal, at: fulham, start: now), expected: [])
        ]
        #endif
        #if KYRO_RESOURCE_SOAK_HOST_TESTS
        let rays = Test.team("Rays", "Tampa Bay", "TB", .mlb)
        let orioles = Test.team("Orioles", "Baltimore", "BAL", .mlb)
        let yankees = Test.team("Yankees", "New York", "NYY", .mlb)
        result += [
            .init(name: "MLB affiliate abbreviation, stale date and hidden feed", game: Test.game(rays, at: orioles, start: now),
                  expected: ["mlb", "mlb-alt"]),
            .init(name: "MLB same home team, wrong opponent", game: Test.game(yankees, at: orioles, start: now), expected: [])
        ]
        #endif
        return result
    }

    // Mirror the iOS service's store calls, bounds, dedup and off-main ranking; no SwiftUI,
    // favorites sync, real provider readiness, network, playback, or service-state machinery.
    private static func benchmarkRequest(_ game: KyroSportsGame) -> KyroSportsStreamMatchRequest {
        var request = KyroSportsStreamMatchRequest(game: game, now: now)
        request.useIntelligence = useIntelligence
        return request
    }

    private static func namePages(_ store: LiveTVChannelCatalogStore, request: KyroSportsStreamMatchRequest) async -> [LiveTVChannel] {
        var seen = Set<String>()
        var result: [LiveTVChannel] = []
        let bound = KyroSportsChannelIndex.maximumCandidateChannels
        for query in KyroSportsStreamMatcher.candidateSearchTerms(for: request.game, canonical: useIntelligence) {
            if !useIntelligence, await store.count(providerID: provider) == 0 { break }
            let rows = await namePage(store, query: query)
            for row in rows where seen.insert(row.id).inserted { result.append(row) }
            if result.count >= bound { break }
        }
        return Array(result.prefix(bound))
    }

    private static func namePage(_ store: LiveTVChannelCatalogStore, query: String) async -> [LiveTVChannel] {
        #if KYRO_SPORTS_SQLITE_NAME_PLAN_TESTS
        await store.page(providerID: provider, query: query, limit: 200, hiddenCategories: hidden,
                         preferSelectiveSearch: useSelectivePlan)
        #else
        await store.page(providerID: provider, query: query, limit: 200, hiddenCategories: hidden)
        #endif
    }

    #if KYRO_SPORTS_SQLITE_NAME_PLAN_TESTS
    @MainActor private static func searchParity(_ store: LiveTVChannelCatalogStore) async {
        for term in ["Buffalo", "Baltimore Buff", "Montreal", "  Montréal  ", "SWIATEK", "ESPN+", "Channel", "Capexact",
                     "Capover", "Category 17", "Hidden", "???", "", "no-such-phrase"] {
            let old = await store.page(providerID: provider, query: term, limit: 200, hiddenCategories: hidden)
            let new = await store.page(providerID: provider, query: term, limit: 200, hiddenCategories: hidden,
                                       preferSelectiveSearch: true)
            Test.check(old == new, "same ordered first page for \(term.debugDescription)")
            if !term.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                let candidates = await store.searchCandidates(providerID: provider, query: term, limit: 200,
                                                               hiddenCategories: hidden) ?? []
                Test.check(candidates.map(\.id) == old.map(\.id),
                           "ranked-search projection preserves ordered scope for \(term.debugDescription)")
            }
        }
        // Explicit scope/exclusion checks, not only differential comparisons.
        let montreal = await store.page(providerID: provider, query: "Montreal", hiddenCategories: hidden, preferSelectiveSearch: true)
        let labels = Set(montreal.map { label($0.id) })
        Test.check(labels.contains("nhl-category") && !labels.contains("nhl-hidden"), "FTS still searches category text and filters hidden rows")
        let selected = await store.page(providerID: provider, query: "Buffalo", hiddenCategories: hidden, preferSelectiveSearch: true)
        Test.check(Set(selected.map { label($0.id) }).isDisjoint(with: ["staged", "foreign", "nfl-hidden"]), "FTS still scopes active generation, provider and visibility")
        let oldOffset = await store.page(providerID: provider, query: "Capexact", category: "Category 17", offset: 3, limit: 4)
        let newOffset = await store.page(providerID: provider, query: "Capexact", category: "Category 17", offset: 3, limit: 4,
                                         preferSelectiveSearch: true)
        Test.check(oldOffset == newOffset && newOffset.count == 4, "offset/limit follows provider order for selective category query")
    }
    #endif

    #if KYRO_RESOURCE_SOAK_HOST_TESTS
    @MainActor private static func resourceSoak(_ store: LiveTVChannelCatalogStore, root: URL,
                                              request: KyroSportsStreamMatchRequest, guide: EPGIndex) async throws {
        // SQLite catalog part of the iOS restore route: no legacy blob or live network.
        try await sample("reopen SQLite + active count + category names + first channel page", n: 30) {
            let reopened = try LiveTVChannelCatalogStore(directory: root)
            let count = await reopened.count(providerID: provider)
            let groups = await reopened.categories(providerID: provider).count
            let first = await reopened.page(providerID: provider, limit: 40, hiddenCategories: hidden).count
            await reopened.close()
            return count + groups + first
        }
        var lap = 0
        var stages: [String: [Double]] = [:]
        let initial = footprintMiB()
        var samples: [Double] = [initial]
        await sample("warm navigation/search lap", n: 160) {
            // Sequential visible route switch with one intentionally abandoned search each lap.
            let abandoned = Task { await store.searchCandidates(providerID: provider, query: "Channel", limit: 10_001) }
            abandoned.cancel()
            let categoriesStarted = DispatchTime.now().uptimeNanoseconds
            let categories = await store.categorySummaries(providerID: provider)
            let pageStarted = DispatchTime.now().uptimeNanoseconds
            let channels = await store.page(providerID: provider, limit: 40, hiddenCategories: hidden)
            let term = lap.isMultiple(of: 4) ? "ESPN" : "Buffalo"
            let searchStarted = DispatchTime.now().uptimeNanoseconds
            let rows = await store.searchCandidates(providerID: provider, query: term, limit: 2_100, hiddenCategories: hidden) ?? []
            let rankingStarted = DispatchTime.now().uptimeNanoseconds
            let rankedCount = await Task.detached {
                LiveTVChannelRelevance.ranked(rows.map {
                    .init(id: $0.id, name: $0.name, category: $0.category, ordinal: $0.ordinal, guideID: $0.guideID)
                }, query: term).count
            }.value
            let rankingFinished = DispatchTime.now().uptimeNanoseconds
            let stale = await abandoned.value
            if stale != nil || channels.count != 40 || categories.isEmpty || rankedCount != rows.count {
                preconditionFailure("bad navigation projection or cancelled result was returned")
            }
            for (name, elapsed) in [
                ("category summaries", pageStarted - categoriesStarted),
                ("first channel page", searchStarted - pageStarted),
                ("\(term) candidate SQL + actor wait", rankingStarted - searchStarted),
                ("\(term) ranking + task scheduling", rankingFinished - rankingStarted)
            ] {
                stages[name, default: []].append(Double(elapsed) / 1_000_000)
            }
            if lap.isMultiple(of: 10) { samples.append(footprintMiB()) }
            lap += 1
            return categories.count + rankedCount + channels.count
        }
        for (name, observations) in stages.sorted(by: { $0.key < $1.key }) {
            printSample("Navigation stage: \(name)", observations: observations)
        }
        samples.append(footprintMiB())
        print("Navigation soak: 160 cancelled searches returned no rows; physical footprint MiB start/max/end \(initial)/\(samples.max()!)/\(samples.last!)")

        // This is the legacy in-memory search index, not the regular 100k SQLite iOS route.
        let legacy = (0..<20_000).map { i in
            LiveTVChannel(id: "legacy-\(i)", guideID: nil, name: "Legacy Stage \(i)",
                          streamURL: URL(string: "https://example.invalid/\(i)")!, logoURL: nil, category: "Test")
        }
        let index = LiveTVChannelSearchIndexStore()
        let built = await index.replaceCatalog(providerID: provider, catalogRevision: 1, channels: legacy)
        Test.check(built, "legacy index fixture builds")
        let staleTask = Task { await index.search(query: "Stage", providerID: provider, catalogRevision: 1) }
        staleTask.cancel()
        let cancelled = await staleTask.value
        Test.check(cancelled == nil, "cancelled legacy work does not return a list")
        let replaced = await index.replaceCatalog(providerID: other, catalogRevision: 2, channels: Array(legacy.prefix(20)))
        let oldResult = await index.search(query: "Stage", providerID: provider, catalogRevision: 1)
        let newResult = await index.search(query: "Stage", providerID: other, catalogRevision: 2)
        Test.check(replaced && oldResult == nil && newResult?.count == 20, "legacy provider/revision change rejects old view results")
        let sports = await matches(store, guide: guide, request: request)
        Test.check(sports.ranked.diagnostics.acceptedMatches == 4, "sports re-entry after soak keeps four verified choices")
        for item in scenarios() {
            let probe = KyroSportsStreamMatchRequest(game: item.game, now: now)
            let old = await matches(store, guide: guide, request: probe).ranked
            let new = await matches(store, guide: guide, request: probe, reuseGuide: true).ranked
            Test.check(Test.ids(old) == Test.ids(new)
                       && old.autoPlayCandidates.map(\.id) == new.autoPlayCandidates.map(\.id)
                       && old.diagnostics.guideRows == new.diagnostics.guideRows
                       && old.diagnostics.weakGuideRows == new.diagnostics.weakGuideRows
                       && old.diagnostics.strongGuideRows == new.diagnostics.strongGuideRows,
                       "reused guide preserves ordered evidence for \(item.name)")
        }
        await sample("duplicate guide read + match", n: 60) {
            await matches(store, guide: guide, request: request).ranked.diagnostics.acceptedMatches
        }
        await sample("shared guide read + match", n: 60) {
            await matches(store, guide: guide, request: request, reuseGuide: true).ranked.diagnostics.acceptedMatches
        }
        await store.close()
    }

    private static func footprintMiB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<integer_t>.size)
        let status = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        precondition(status == KERN_SUCCESS)
        return Double(info.phys_footprint) / 1_048_576
    }
    #endif

    #if KYRO_SPORTS_SQLITE_CATEGORY_TESTS
    private static func summaries(_ store: LiveTVChannelCatalogStore, legacy: Bool) async -> [LiveTVChannelCatalogStore.CategorySummary] {
        if legacy { return await store.legacyCategorySummaries(providerID: provider) }
        return await store.categorySummaries(providerID: provider)
    }

    @MainActor private static func verifyCategories(_ store: LiveTVChannelCatalogStore, replacement: LiveTVChannel) async throws {
        let favoriteIDs = ["c8", "c10", "art-second", "artless", "nfl-hidden", "staged", "missing"].map { "\(provider.uuidString):\($0)" }
        try await store.replaceFavorites(Set(favoriteIDs), providerID: provider)
        try await store.setFavorite(true, channelID: replacement.id, providerID: other)
        let counts = await store.categorySummaries(providerID: provider)
        let old = await store.legacyCategorySummaries(providerID: provider)
        Test.check(counts == old, "all categories, order, counters and artwork equal legacy read")
        Test.check(counts.first?.name == "Category 0", "ordered by first appearance, not by category alphabet")
        let local = counts.first { $0.name == "Local test" }
        Test.check(local?.channelCount == 3 && local?.favoriteCount == 1 && local?.artworkChannel.map { label($0.id) } == "art-first",
                   "first actual logo wins even if a later row is a favorite")
        Test.check(counts.first { $0.name == "Artless test" }?.artworkChannel == nil, "category without artwork has no inferred logo")
        Test.check(counts.first { $0.name == "Hidden Sports" }?.favoriteCount == 1,
                   "directory still includes hidden categories for management")
        let visible = await store.page(providerID: provider, query: "Baltimore", hiddenCategories: hidden)
        Test.check(visible.allSatisfy { !hidden.contains($0.category) }, "discovery continues to exclude hidden categories")
        Test.check(counts.reduce(0) { $0 + $1.favoriteCount } == 5, "ignore orphan, inactive-generation and foreign favorites")

        let foreignOld = await store.categorySummaries(providerID: other)
        Test.check(foreignOld.first?.favoriteCount == 0, "staged favorite not reflected in active generation")
        try await store.promote(providerID: other, generation: "replacement", expectedCount: 1)
        let foreignNew = await store.categorySummaries(providerID: other)
        Test.check(foreignNew.count == 1 && foreignNew[0].name == "Replacement" && foreignNew[0].favoriteCount == 1,
                   "promotion changes summary without cache invalidation")
        try await store.restoreActiveGeneration(providerID: other, generation: "other")
        let restored = await store.categorySummaries(providerID: other)
        Test.check(restored == foreignOld, "rollback restores original category data")
        let missing = await store.categorySummaries(providerID: UUID())
        Test.check(missing.isEmpty, "no categories for an inactive provider")
    }
    #endif

    private static func matches(_ store: LiveTVChannelCatalogStore, guide: EPGIndex,
                                request: KyroSportsStreamMatchRequest, reuseGuide: Bool = false) async -> (channels: [LiveTVChannel], ranked: KyroSportsStreamMatchResult) {
        var candidates = await namePages(store, request: request)
        var ids = Set(candidates.map(\.id))
        let (keys, prepared) = await Task.detached { () -> ([String], KyroSportsStreamMatcher.GuideRows?) in
            let rows = KyroSportsStreamMatcher.prepareGuideRows(guide: guide, request: request)
            return (KyroSportsStreamMatcher.guideCandidateKeys(in: rows), reuseGuide || useIntelligence ? rows : nil)
        }.value
        let rows = await store.channels(providerID: provider, guideKeys: keys, hiddenCategories: hidden)
        candidates += rows.filter { ids.insert($0.id).inserted }
        let playable = candidates.filter { ["http", "https"].contains($0.streamURL.scheme?.lowercased() ?? "") }
        let ranked = await Task.detached {
            let index = KyroSportsChannelIndex.build(channels: playable)!
            return KyroSportsStreamMatcher.match(request: request, index: index, guide: guide,
                                                 guideKeys: index.guideKeyMap(for: guide), preparedGuideRows: prepared)
        }.value
        return (playable, ranked)
    }

    @MainActor private static func sample(_ name: String, n: Int, body: () async throws -> Int) async rethrows {
        var checksum = 0
        var observations: [Double] = []
        for _ in 0..<n {
            let start = DispatchTime.now().uptimeNanoseconds
            checksum += try await body()
            observations.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
        }
        printSample(name, observations: observations, checksum: checksum)
    }

    private static func printSample(_ name: String, observations: [Double], checksum: Int? = nil) {
        let sorted = observations.sorted()
        let n = sorted.count
        func p(_ quantile: Double) -> Double { sorted[Int(ceil(Double(n) * quantile)) - 1] }
        let timing = String(format: "%@ n=%d p50=%.3f p95=%.3f p99=%.3f ms", name, n, p(0.50), p(0.95), p(0.99))
        print(timing + (checksum.map { " checksum=\($0)" } ?? ""))
    }

    private enum PlanError: Error { case sqlite }

    private static func plans(_ url: URL, baseline: Bool) throws {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { throw PlanError.sqlite }
        let prefix = "SELECT i.id,i.guide_id,i.name,i.category,i.stream_url,i.logo_url,i.stream_id FROM channel_items i"
        let join = "JOIN channel_active a ON i.provider=a.provider AND i.generation=a.generation WHERE i.provider=?"
        let filter = LiveTVCategoryVisibility.sqlExclusion(hidden)
        let marks = Array(repeating: "?", count: 100).joined(separator: ",")
        let guideIndex = baseline ? "" : " INDEXED BY channel_guide_normalized"
        var queries = [
            ("guide", "\(prefix)\(guideIndex) \(join) AND lower(trim(i.guide_id)) IN (\(marks))\(filter) ORDER BY i.ordinal LIMIT ?"),
            ("name", "\(prefix) \(join) AND i.rowid IN (SELECT rowid FROM channel_search WHERE channel_search MATCH ?)\(filter) ORDER BY i.ordinal LIMIT ? OFFSET ?"),
            ("first page", "\(prefix) \(join)\(filter) ORDER BY i.ordinal LIMIT ? OFFSET ?")
        ]
        #if KYRO_SPORTS_SQLITE_NAME_PLAN_TESTS
        let projection = prefix.replacingOccurrences(of: "FROM channel_items i", with: "FROM channel_search")
        queries.append(("selective name", "\(projection) CROSS JOIN channel_items i ON i.rowid=channel_search.rowid CROSS \(join) AND channel_search MATCH ?\(filter) ORDER BY i.ordinal LIMIT ? OFFSET ?"))
        #endif
        #if KYRO_SPORTS_SQLITE_CATEGORY_TESTS
        queries += [("category legacy", LiveTVChannelCatalogStore.legacyCategorySummarySQL),
                    ("category optimized", LiveTVChannelCatalogStore.categorySummarySQL)]
        #endif
        for (name, sql) in queries {
            var statement: OpaquePointer?
            defer { sqlite3_finalize(statement) }
            guard sqlite3_prepare_v2(db, "EXPLAIN QUERY PLAN \(sql)", -1, &statement, nil) == SQLITE_OK else { throw PlanError.sqlite }
            while sqlite3_step(statement) == SQLITE_ROW {
                if let detail = sqlite3_column_text(statement, 3) { print("Plan \(name): \(String(cString: detail))") }
            }
        }
    }
}
#endif
