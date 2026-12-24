#if KYRO_SPORTS_RANKING_HOST_TESTS
import Foundation

/// Pregame matching engine host checks: real scheduled matcher results, tier separation, adaptive
/// refresh, scoped bounded persistent cache, negative cases and a small coverage/cache benchmark.
@MainActor
enum KyroSportsPregameHostChecks {
    private typealias T = KyroSportsBroadcastRankingHostChecks
    private static let now = T.now
    private static let kickoff = now.addingTimeInterval(3_600)

    static func run() {
        classificationAndTiers()
        delayDoubleheaderAndTennis()
        adaptiveRefresh()
        persistentCache()
        benchmark()
    }

    private static func game(_ league: KyroSportLeague, id: String, away: KyroSportsTeam,
                             home: KyroSportsTeam, status: KyroGameStatus = .scheduled,
                             start: Date? = nil, broadcast: String? = nil, note: String? = nil,
                             tournament: String? = nil, isSingles: Bool = false) -> KyroSportsGame {
        KyroSportsGame(id: KyroGameID(provider: "pregame", league: league, rawID: id), league: league,
                       startTime: start, status: status, home: KyroGameTeam(team: home),
                       away: KyroGameTeam(team: away), broadcast: broadcast, note: note,
                       tournament: tournament, isSingles: isSingles)
    }

    private static func guide(_ rows: [(channel: String, title: String)],
                              fetchedAt: Date? = nil) -> EPGIndex {
        let fetchedAt = fetchedAt ?? now
        let ids = Array(Set(rows.map(\.channel))).sorted()
        let programs = rows.map {
            EPGProgram(channelID: $0.channel, start: kickoff, end: kickoff.addingTimeInterval(7_200),
                       title: $0.title)
        }
        let document = EPGDocument(channels: ids.map { EPGChannel(id: $0, displayNames: [$0]) },
                                   programs: programs)
        return try! EPGIndex(document: document, fetchedAt: fetchedAt, now: now, limits: EPGLimits())
    }

    private static func match(_ game: KyroSportsGame, channels: [LiveTVChannel],
                              guide: EPGIndex?) -> KyroSportsStreamMatchResult {
        var request = KyroSportsStreamMatchRequest(game: game, now: now)
        request.useIntelligence = true
        return KyroSportsStreamMatcher.matchSynchronously(request: request, channels: channels, guide: guide)
    }

    private static func classificationAndTiers() {
        let event = game(.nfl, id: "pregame-positive", away: T.broncos, home: T.chiefs,
                         start: kickoff, broadcast: "ESPN")
        let channels = [
            T.channel("verified", "Event Channel 1 HD", guide: "g-verified", group: "NFL"),
            T.channel("alternate", "BUF at KC Away Feed HD", guide: "g-alt", group: "NFL"),
            T.channel("network", "ESPN HD", guide: nil, group: "Sports"),
            T.channel("negative", "Other Sports Talk", guide: nil, group: "Sports")
        ]
        let fresh = guide([("g-verified", "Denver Broncos at Kansas City Chiefs"),
                           ("g-alt", "Denver Broncos at Kansas City Chiefs")], fetchedAt: now)
        let result = match(event, channels: channels, guide: fresh)
        let rows = KyroSportsPregamePolicy.rows(from: result, game: event, now: now)
        let summary = KyroSportsPregamePolicy.summary(for: event, result: result, now: now)
        T.check(summary.listedBroadcasters == ["ESPN"], "scheduled broadcaster comes from the schedule, not a stream guess")
        T.check(rows.contains { $0.match.channel.id == "verified" && $0.evidence == .verifiedAssociation },
                "a fresh scheduled guide association is verified even though the live auto-play gate closes")
        T.check(!result.matches.contains { $0.channel.id == "verified" && $0.isAutoPlayEligible },
                "scheduled candidates never remain auto-play eligible")
        T.check(rows.contains { $0.match.channel.id == "network" && $0.evidence == .likelyCandidate },
                "a listed-broadcaster channel without event evidence is only a likely candidate")
        T.check(!rows.contains { $0.match.channel.id == "negative" },
                "an unrelated channel never becomes a candidate")
        T.check(summary.verifiedCount >= 1 && summary.playback == .notYetPlayable,
                "verified association stays not playable before start")
        T.check(summary.statusLine.contains("not playable yet"), "summary states the pregame playback limit")
        T.check(rows.contains { $0.match.channel.id == "alternate" && $0.isAlternateFeed },
                "an away/alternate feed is labelled separately")
        T.check(summary.alternateFeedCount >= 1, "alternate feeds are counted in the summary")

        let slotChannels = [T.channel("slot", "NFL 03: Denver Broncos at Kansas City Chiefs 01/15 09:00 UTC",
                                      group: "NFL")]
        let slotResult = match(event, channels: slotChannels, guide: nil)
        let slotRows = KyroSportsPregamePolicy.rows(from: slotResult, game: event, now: now)
        T.check(slotRows.contains { $0.match.channel.id == "slot" && $0.evidence == .verifiedAssociation },
                "a dated provider event-slot pattern can be verified without a guide")
        let undatedSlot = [T.channel("slot-undated", "NFL 04: Denver Broncos at Kansas City Chiefs", group: "NFL")]
        let undatedResult = match(event, channels: undatedSlot, guide: nil)
        T.check(KyroSportsPregamePolicy.rows(from: undatedResult, game: event, now: now)
            .allSatisfy { $0.evidence != .verifiedAssociation },
                "an undated provider slot remains a likely candidate, not verified")

        // A stale guide never verifies an association, and never becomes playable.
        let staleEvent = game(.nfl, id: "pregame-stale", away: T.broncos, home: T.chiefs,
                              start: kickoff, broadcast: "ESPN")
        let staleChannels = [T.channel("stale", "Event Channel 2", guide: "g-stale", group: "NFL")]
        let staleGuide = guide([("g-stale", "Denver Broncos at Kansas City Chiefs")],
                               fetchedAt: now.addingTimeInterval(-48 * 3600))
        let staleResult = match(staleEvent, channels: staleChannels, guide: staleGuide)
        let staleRows = KyroSportsPregamePolicy.rows(from: staleResult, game: staleEvent, now: now)
        T.check(staleRows.allSatisfy { $0.evidence != .verifiedAssociation },
                "stale guide evidence is only a likely candidate")
        T.check(KyroSportsPregamePolicy.summary(for: staleEvent, result: staleResult, now: now).playback == .notYetPlayable,
                "stale pregame evidence still cannot authorize playback")

        // Actual playable status is separate from every pregame tier.
        let liveEvent = game(.nfl, id: "live-status", away: T.broncos, home: T.chiefs,
                             status: .live, start: now, broadcast: "ESPN")
        let liveChannel = T.channel("live", "Event Channel 5", group: "NFL")
        let liveMatch = KyroSportsStreamMatch(id: "live", channel: liveChannel, program: nil,
                                              confidence: .high, score: 90, reasons: [], isStale: false,
                                              source: .channelName, isAutoPlayEligible: true)
        var liveResult = KyroSportsStreamMatchResult(confidence: .high, matches: [liveMatch],
                                                     manualSearchQuery: "", guideWasStale: false,
                                                     indexWasCancelled: false)
        liveResult.autoPlayCandidates = [liveMatch]
        let liveSummary = KyroSportsPregamePolicy.summary(for: liveEvent, result: liveResult, now: now)
        T.check(liveSummary.playback == .livePlayable && liveSummary.statusLine.contains("Playable now"),
                "live status reports actual playable status only from strong evidence")
        let liveEmpty = KyroSportsStreamMatchResult(confidence: .low, matches: [], manualSearchQuery: "",
                                                    guideWasStale: false, indexWasCancelled: false)
        T.check(KyroSportsPregamePolicy.summary(for: liveEvent, result: liveEmpty, now: now).playback == .liveNoVerifiedStream,
                "a live event without strong evidence is not called playable")

        // Negative event: no matching channel and no broadcast metadata.
        let quiet = game(.nba, id: "pregame-negative", away: T.celtics, home: T.lakers,
                         start: kickoff, broadcast: nil)
        let quietResult = match(quiet, channels: [T.channel("wrong", "Weather Channel", group: "News")], guide: nil)
        let quietSummary = KyroSportsPregamePolicy.summary(for: quiet, result: quietResult, now: now)
        T.check(quietSummary.verifiedCount == 0 && quietSummary.likelyCount == 0
                && quietSummary.listedBroadcasters.isEmpty,
                "negative event has no broadcaster or channel claim")
    }

    private static func delayDoubleheaderAndTennis() {
        let delayed = game(.nfl, id: "delayed", away: T.broncos, home: T.chiefs,
                            start: now.addingTimeInterval(-900), broadcast: "CBS")
        let delayedTiming = KyroSportsPregamePolicy.timing(for: delayed, now: now)
        T.check(delayedTiming == .delayed, "scheduled past kickoff is delayed, not live or final")
        let delayedSummary = KyroSportsPregameSummary(
            listedBroadcasters: ["CBS"], verifiedCount: 0, likelyCount: 1, alternateFeedCount: 0,
            timing: delayedTiming, playback: .notYetPlayable)
        T.check(delayedSummary.statusLine.contains("Delayed") && delayedSummary.statusLine.contains("not playable yet"),
                "delayed status is explicit and still not playable")

        let tennis = game(.atp, id: "tennis-late", away: T.team("Sinner", "Jannik", "SIN", .atp),
                          home: T.team("Alcaraz", "Carlos", "ALC", .atp),
                          start: now.addingTimeInterval(-600), broadcast: "Tennis Channel",
                          tournament: "ATP Finals", isSingles: true)
        T.check(KyroSportsPregamePolicy.timing(for: tennis, now: now) == .tennisNotBefore,
                "tennis past its scheduled time is not-before, not an ordinary delay")
        let tennisFuture = game(.wta, id: "tennis-future", away: T.team("Swiatek", "Iga", "SWI", .wta),
                                home: T.team("Gauff", "Coco", "GAU", .wta),
                                start: kickoff, broadcast: "Tennis Channel",
                                tournament: "WTA Finals", isSingles: true)
        T.check(KyroSportsPregamePolicy.timing(for: tennisFuture, now: now) == .scheduled,
                "future tennis match is scheduled ahead of its not-before time")

        let doubleheader = game(.mlb, id: "doubleheader", away: T.yankees, home: T.royals,
                                start: kickoff, broadcast: "YES Network", note: "Game 1")
        let gameOne = guide([("g-dh", "New York Yankees at Kansas City Royals Game 1")], fetchedAt: now)
        let matchOne = match(doubleheader,
                             channels: [T.channel("dh1", "Event Channel 3", guide: "g-dh", group: "MLB")],
                             guide: gameOne)
        T.check(KyroSportsPregamePolicy.rows(from: matchOne, game: doubleheader, now: now)
            .contains { $0.evidence == .verifiedAssociation },
                "a doubleheader feed with the matching game number can be verified")
        let gameTwo = guide([("g-dh2", "New York Yankees at Kansas City Royals Game 2")], fetchedAt: now)
        let matchTwo = match(doubleheader,
                             channels: [T.channel("dh2", "Event Channel 4", guide: "g-dh2", group: "MLB")],
                             guide: gameTwo)
        T.check(KyroSportsPregamePolicy.rows(from: matchTwo, game: doubleheader, now: now)
            .allSatisfy { $0.evidence != .verifiedAssociation },
                "a conflicting doubleheader game number stays only a likely candidate")
    }

    private static func adaptiveRefresh() {
        func scheduled(hours: Double) -> KyroSportsGame {
            game(.nba, id: "refresh-\(hours)", away: T.celtics, home: T.lakers,
                 start: now.addingTimeInterval(hours * 3_600))
        }
        T.check(KyroSportsPregameRefreshPolicy.nextRefresh(for: scheduled(hours: 10), now: now)
            == now.addingTimeInterval(6 * 3_600), "far event refreshes every six hours")
        T.check(KyroSportsPregameRefreshPolicy.nextRefresh(for: scheduled(hours: 4), now: now)
            == now.addingTimeInterval(3_600), "event inside six hours refreshes hourly")
        T.check(KyroSportsPregameRefreshPolicy.nextRefresh(for: scheduled(hours: 0.75), now: now)
            == now.addingTimeInterval(900), "event inside an hour refreshes every 15 minutes")
        T.check(KyroSportsPregameRefreshPolicy.nextRefresh(for: scheduled(hours: 0.08), now: now)
            == now.addingTimeInterval(0.08 * 3_600), "last interval lands at the scheduled start")
        let delayed = game(.nba, id: "refresh-delayed", away: T.celtics, home: T.lakers,
                           start: now.addingTimeInterval(-100))
        T.check(KyroSportsPregameRefreshPolicy.nextRefresh(for: delayed, now: now)
            == now.addingTimeInterval(60), "delayed event checks again each minute")
        let tennis = game(.atp, id: "refresh-tennis", away: T.team("Sinner", "Jannik", "SIN", .atp),
                          home: T.team("Alcaraz", "Carlos", "ALC", .atp),
                          start: now.addingTimeInterval(-100), tournament: "ATP Finals", isSingles: true)
        T.check(KyroSportsPregameRefreshPolicy.nextRefresh(for: tennis, now: now)
            == now.addingTimeInterval(300), "tennis not-before uses a lighter order-of-play refresh")
    }

    private static func persistentCache() {
        let provider = UUID()
        let account = "server-a|profile-a"
        let scope = KyroSportsPregameCacheScope(account: account, providerID: provider,
                                                catalogRevision: 7, guideGeneration: 3)
        let otherAccount = KyroSportsPregameCacheScope(account: "server-a|profile-b", providerID: provider,
                                                       catalogRevision: 7, guideGeneration: 3)
        let catalogChanged = KyroSportsPregameCacheScope(account: account, providerID: provider,
                                                         catalogRevision: 8, guideGeneration: 3)
        let guideChanged = KyroSportsPregameCacheScope(account: account, providerID: provider,
                                                       catalogRevision: 7, guideGeneration: 4)
        let event = game(.nfl, id: "cache-event", away: T.broncos, home: T.chiefs,
                         start: kickoff, broadcast: "ESPN")
        let summary = KyroSportsPregameSummary(listedBroadcasters: ["ESPN"], verifiedCount: 1,
                                               likelyCount: 2, alternateFeedCount: 1,
                                               timing: .scheduled, playback: .notYetPlayable)
        var cache = KyroSportsPregameCache()
        let entry = cache.store(summary, for: event, scope: scope, now: now)
        T.check(entry != nil && cache.entryCount == 1, "cache stores one scheduled summary")
        T.check(cache.summary(for: event, scope: scope, now: now) == summary, "cache hit returns the scoped summary")
        T.check(cache.summary(for: event, scope: otherAccount, now: now) == nil,
                "another account cannot read the summary")
        T.check(cache.summary(for: event, scope: catalogChanged, now: now) == nil,
                "a catalog revision change invalidates the summary")
        T.check(cache.summary(for: event, scope: guideChanged, now: now) == nil,
                "a guide generation change invalidates the summary")
        let corrected = game(.nfl, id: "cache-event", away: T.broncos, home: T.chiefs,
                             start: kickoff.addingTimeInterval(600), broadcast: "ESPN")
        T.check(cache.summary(for: corrected, scope: scope, now: now) == nil,
                "a schedule correction invalidates the summary")
        cache.synchronize(scope: catalogChanged, games: [event], now: now)
        T.check(cache.entryCount == 0, "synchronize explicitly drops a changed catalog/guide scope")
        cache.store(summary, for: event, scope: otherAccount, now: now)
        T.check(cache.summary(for: event, scope: otherAccount, now: now) == summary, "stored for another account")
        cache.synchronize(scope: scope, games: [event], now: now)
        T.check(cache.summary(for: event, scope: otherAccount, now: now) == nil,
                "changing the active account removes the other account's entries")
        let expiry = now.addingTimeInterval(6 * 3_600)
        cache.store(summary, for: event, scope: scope, now: now)
        T.check(cache.summary(for: event, scope: scope, now: expiry) == nil,
                "entry expires at its adaptive refresh boundary")
        T.check(cache.summary(for: event, scope: scope, now: now.addingTimeInterval(-1)) == nil,
                "a future-computed entry is not trusted before its compute time")

        // Bounded capacity.
        var bounded = KyroSportsPregameCache()
        for index in 0..<100 {
            let next = game(.nfl, id: "cache-cap-\(index)", away: T.broncos, home: T.chiefs,
                            start: kickoff.addingTimeInterval(Double(index) * 60))
            bounded.store(summary, for: next, scope: scope, now: now.addingTimeInterval(Double(index)))
        }
        T.check(bounded.entryCount == KyroSportsPregameCache.capacity, "persistent cache is bounded at capacity")

        // Real persistence through UserDefaults, including expired/invalid payload rejection.
        let suite = "kyro.sports.pregame.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let firstStore = KyroSportsPregameCacheStore(defaults: defaults)
        firstStore.store(summary, for: event, scope: scope, now: now)
        let reloaded = KyroSportsPregameCacheStore(defaults: defaults)
        T.check(reloaded.summary(for: event, scope: scope, now: now.addingTimeInterval(1)) == summary,
                "reload preserves a valid scoped summary")
        defaults.set(Data(repeating: 0xFF, count: 128), forKey: KyroSportsPregameCacheStore.defaultsKey)
        let rejected = KyroSportsPregameCacheStore(defaults: defaults)
        T.check(rejected.entryCount == 0, "malformed persisted cache bytes are ignored")
    }

    private static func benchmark() {
        // Build a mixed 48-event slate using real scheduled matcher fixtures. Each event has
        // distinct participants so a guide row cannot legitimately match a neighbour's event.
        var channels: [LiveTVChannel] = []
        var programs: [EPGProgram] = []
        var events: [KyroSportsGame] = []
        let positiveCount = 24
        let likelyOnlyCount = 8
        let negativeCount = 16
        for index in 0..<(positiveCount + likelyOnlyCount + negativeCount) {
            let start = now.addingTimeInterval(3_600 + Double(index) * 300)
            let id = "slate-\(index)"
            let awayTeam = T.team("Away\(index)", "CityA\(index)", "A\(index)", .nfl)
            let homeTeam = T.team("Home\(index)", "CityH\(index)", "H\(index)", .nfl)
            let event = game(.nfl, id: id, away: awayTeam, home: homeTeam,
                             start: start, broadcast: index < positiveCount + likelyOnlyCount ? "ESPN" : nil)
            events.append(event)
            if index < positiveCount {
                let channelID = "ev-\(index)"
                let guideID = "guide-\(index)"
                channels.append(T.channel(channelID, "Event Feed \(index) HD", guide: guideID, group: "NFL"))
                programs.append(EPGProgram(channelID: guideID, start: start, end: start.addingTimeInterval(7_200),
                                           title: "\(awayTeam.fullName) at \(homeTeam.fullName)"))
            } else if index < positiveCount + likelyOnlyCount {
                channels.append(T.channel("espn-\(index)", "ESPN \(index) HD", guide: nil, group: "Sports"))
            } else {
                channels.append(T.channel("neg-\(index)", "Weather Channel \(index)", guide: nil, group: "News"))
            }
        }
        let document = EPGDocument(channels: channels.map { EPGChannel(id: $0.guideID ?? "g-\($0.id)", displayNames: []) },
                                   programs: programs)
        let fixtureGuide = try! EPGIndex(document: document, fetchedAt: now, now: now, limits: EPGLimits())
        let index = KyroSportsChannelIndex.build(channels: channels)!
        let guideKeys = index.guideKeyMap(for: fixtureGuide)!
        var verifiedCorrect = 0, verifiedFalse = 0, likelyCovered = 0
        var classifyTimes: [Double] = []
        for (position, event) in events.enumerated() {
            var request = KyroSportsStreamMatchRequest(game: event, now: now)
            request.useIntelligence = true
            let result = KyroSportsStreamMatcher.match(request: request, index: index, guide: fixtureGuide,
                                                       guideKeys: guideKeys)
            let started = DispatchTime.now().uptimeNanoseconds
            let summary = KyroSportsPregamePolicy.summary(for: event, result: result, now: now)
            classifyTimes.append(Double(DispatchTime.now().uptimeNanoseconds - started) / 1_000_000)
            if position < positiveCount {
                if summary.verifiedCount > 0 { verifiedCorrect += 1 }
                if summary.alternateFeedCount > 0 { /* no-op: alternate fixture coverage varies */ }
            } else if position < positiveCount + likelyOnlyCount {
                if summary.verifiedCount == 0 && summary.likelyCount > 0 { likelyCovered += 1 }
            } else if summary.verifiedCount > 0 { verifiedFalse += 1 }
        }
        let cacheScope = KyroSportsPregameCacheScope(account: "benchmark", providerID: UUID(),
                                                     catalogRevision: 1, guideGeneration: 1)
        var cache = KyroSportsPregameCache()
        let summary = KyroSportsPregameSummary(listedBroadcasters: ["ESPN"], verifiedCount: 1, likelyCount: 0,
                                               alternateFeedCount: 0, timing: .scheduled, playback: .notYetPlayable)
        for event in events { cache.store(summary, for: event, scope: cacheScope, now: now) }
        let cacheStarted = DispatchTime.now().uptimeNanoseconds
        var cacheHits = 0
        for _ in 0..<100 {
            for event in events where cache.summary(for: event, scope: cacheScope, now: now) != nil { cacheHits += 1 }
        }
        let cacheMilliseconds = Double(DispatchTime.now().uptimeNanoseconds - cacheStarted) / 1_000_000
        let sorted = classifyTimes.sorted()
        let p50 = sorted[sorted.count / 2]
        let p95 = sorted[min(sorted.count - 1, Int(Double(sorted.count - 1) * 0.95))]
        T.check(verifiedCorrect == positiveCount && verifiedFalse == 0,
                "pregame benchmark verifies every positive guide slate and no negative event (\(verifiedCorrect)/\(positiveCount), false=\(verifiedFalse))")
        T.check(likelyCovered == likelyOnlyCount,
                "pregame benchmark keeps broadcaster-only positives as likely candidates (\(likelyCovered)/\(likelyOnlyCount))")
        T.check(cacheHits == events.count * 100, "benchmark cache hit count is exact")
        print(String(format: "Pregame benchmark: events=%d verified=%d/%d likely=%d/%d false_verified=%d cache_hits=%d/%d cache_ms=%.3f classify_p50_ms=%.4f classify_p95_ms=%.4f",
                     events.count, verifiedCorrect, positiveCount, likelyCovered, likelyOnlyCount, verifiedFalse,
                     cacheHits, events.count * 100, cacheMilliseconds, p50, p95))
    }
}
#endif
