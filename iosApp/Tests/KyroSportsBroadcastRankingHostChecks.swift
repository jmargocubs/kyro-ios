#if KYRO_SPORTS_RANKING_HOST_TESTS
import Foundation

// Sports Hub broadcast ranking: event accuracy, quality, reliability and preferences against
// lineups shaped like common IPTV providers (synthetic names, no real provider data). The
// ranking digest is independent of the iPhone-only schedule presentation checks.

@main @MainActor
enum KyroSportsBroadcastRankingHostChecks {
    nonisolated(unsafe) static var count = 0
    nonisolated(unsafe) static var digest: [String] = []
    nonisolated static let now = Date(timeIntervalSince1970: 1_800_000_000)

    static func check(_ valid: Bool, _ message: String) {
        if !valid { FileHandle.standardError.write(Data("FAILED: \(message)\n".utf8)) }
        precondition(valid, message)
        count += 1
    }

    static func main() async {
        #if KYRO_SPORTS_SQLITE_HOST_TESTS
        try! await KyroSportsSQLiteHostBenchmarks.run()
        return
        #else
        qualityParsing()
        broadcastKinds()
        dedicatedBeatsLocalAffiliates()
        dedicatedFHDBeatsGenericAndNationalNetworks()
        simultaneousGamesAndWrongTeams()
        currentScheduleGuideSlates()
        abbreviationsReplaysAndMissingGuide()
        homeAwayRegionalAndInternational()
        qualityPreferences()
        reliabilityAndMislabeledQuality()
        duplicatesAndRememberedPicks()
        rowLabels()
        coordinatorRecordsPassiveHistory()
        unstableHighResolution()
        otherFeedsLimit()
        exactOtherFeeds()
        await liveNowRefreshEvidence()
        scheduleDisclosures()
        #if !KYRO_SPORTS_LEGACY_INDEX
        intelligenceParity(measure: CommandLine.arguments.contains("--benchmark"))
        KyroSportsReferenceCorpus.compare()
        KyroSportsIdentityBatch2HostChecks.run()
        KyroSportsBatch3HostChecks.run()
        KyroSportsPregameHostChecks.run()
        scopedManualLearning()
        #endif
        KyroSportsReliabilityHostBenchmarks.run(measure: CommandLine.arguments.contains("--benchmark"),
                                                baseline: CommandLine.arguments.contains("--baseline"))
        print("Sports broadcast ranking: \(count) checks passed.")
        print("Ranking digest: \(digest.joined(separator: ";").hashValueStable)")
        #endif
    }

#if false // Retained only as an offline prototype; authenticated provider access is intentionally disabled.
    /// Runs the production matcher over a one-shot in-memory snapshot. Input comes from a local
    /// authenticated query pipeline; only aggregate, non-identifying metrics leave this process.
    static func liveProviderAudit() {
        struct Input {
            let root: [String: Any]
            let now: Date
            let channels: [LiveTVChannel]
            let guide: EPGIndex
            let events: [[String: Any]]
            let labels: [String: [String: Set<String>]]
        }
        func number(_ value: Any?) -> Double? { (value as? NSNumber)?.doubleValue }
        let raw = FileHandle.standardInput.readDataToEndOfFile()
        guard let root = (try? JSONSerialization.jsonObject(with: raw)) as? [String: Any],
              let nowSeconds = number(root["now"]),
              let channelRows = root["channels"] as? [[String: Any]],
              let eventRows = root["events"] as? [[String: Any]],
              let programRows = root["programs"] as? [[String: Any]] else {
            print("live_provider_audit invalid_bounded_input")
            return
        }
        let now = Date(timeIntervalSince1970: nowSeconds)
        let channels: [LiveTVChannel] = channelRows.compactMap { row in
            guard let id = row["id"] as? String, let name = row["name"] as? String,
                  let category = row["category"] as? String else { return nil }
            return LiveTVChannel(id: id, guideID: row["guideID"] as? String, name: name,
                                 streamURL: URL(string: "https://audit.invalid/\(id)")!,
                                 logoURL: nil, category: category)
        }
        var guideChannels: [EPGChannel] = []
        var seenGuideIDs = Set<String>()
        let programs: [EPGProgram] = programRows.compactMap { row in
            guard let channelID = row["channelID"] as? String,
                  let start = number(row["start"]), let end = number(row["end"]),
                  let title = row["title"] as? String, start < end else { return nil }
            if seenGuideIDs.insert(channelID).inserted {
                guideChannels.append(EPGChannel(id: channelID, displayNames: [channelID]))
            }
            return EPGProgram(channelID: channelID, start: Date(timeIntervalSince1970: start),
                              end: Date(timeIntervalSince1970: end), title: title,
                              subtitle: row["subtitle"] as? String, summary: row["summary"] as? String,
                              category: row["programCategory"] as? String)
        }
        let document = EPGDocument(channels: guideChannels, programs: programs)
        guard let guide = try? EPGIndex(document: document, fetchedAt: now, now: now, limits: EPGLimits()),
              let index = KyroSportsChannelIndex.build(channels: channels),
              let guideKeys = index.guideKeyMap(for: guide) else {
            print("live_provider_audit snapshot_index_failed")
            return
        }
        var labels: [String: [String: Set<String>]] = [:]
        if let rawLabels = root["labels"] as? [String: [String: [String]]] {
            for (eventID, categories) in rawLabels {
                labels[eventID] = categories.mapValues(Set.init)
            }
        }
        var positiveEvents = 0, livePositiveEvents = 0, upcomingPositiveEvents = 0
        var top1 = 0, top3 = 0, top1Live = 0, top3Live = 0, top1Upcoming = 0, top3Upcoming = 0
        var correctLiveAuto = 0, explicitNegativeAuto = 0, explicitNegativeLabels = 0
        var unverifiedLiveAuto = 0, scheduledAuto = 0, retrievalMiss = 0, gatedManual = 0
        var noLabelEvents = 0, catalogNamedEvents = 0
        var positiveLabelFeeds = 0, fullReturnedPositiveFeeds = 0
        var isolatedRecoveredFeeds = 0, baselineRecoveredFeeds = 0, matcherLabelDisagreements = 0
        var matcherMS: [Double] = []
        var channelMetrics: [String: [String: Any]] = [:]
        if let rows = root["candidateMetrics"] as? [String: [String: Any]] { channelMetrics = rows }
        for row in eventRows {
            guard let eventID = row["id"] as? String,
                  let leagueRaw = row["league"] as? String, let league = KyroSportLeague(rawValue: leagueRaw),
                  let start = number(row["start"]), let statusRaw = row["status"] as? String,
                  let homeRow = row["home"] as? [String: Any], let awayRow = row["away"] as? [String: Any] else { continue }
            func team(_ value: [String: Any], side: String) -> KyroSportsTeam? {
                guard let abbreviation = value["abbreviation"] as? String,
                      let nickname = value["nickname"] as? String else { return nil }
                return KyroSportsTeam(id: "public-schedule.\(eventID).\(side)", league: league,
                                      abbreviation: abbreviation, nickname: nickname,
                                      location: value["location"] as? String,
                                      alternateNames: value["alternateNames"] as? [String] ?? [])
            }
            guard let home = team(homeRow, side: "home"), let away = team(awayRow, side: "away") else { continue }
            let gameStatus: KyroGameStatus = statusRaw == "in" ? .live : .scheduled
            let game = KyroSportsGame(id: KyroGameID(provider: "public-schedule", league: league, rawID: eventID),
                                      league: league, startTime: Date(timeIntervalSince1970: start), status: gameStatus,
                                      home: KyroGameTeam(team: home), away: KyroGameTeam(team: away),
                                      broadcast: row["broadcast"] as? String,
                                      note: row["note"] as? String,
                                      tournament: row["tournament"] as? String,
                                      round: row["round"] as? String,
                                      isSingles: row["isSingles"] as? Bool ?? false,
                                      competitionKey: row["competitionKey"] as? String)
            var request = KyroSportsStreamMatchRequest(game: game, now: now, ranking: .standard)
            request.useIntelligence = true
            let result = KyroSportsStreamMatcher.match(request: request, index: index, guide: guide,
                                                       guideKeys: guideKeys)
            matcherMS.append(result.diagnostics.matchDuration * 1_000)
            let eventLabels = labels[eventID] ?? [:]
            let positives = eventLabels["positive"] ?? []
            let negatives = eventLabels["negative"] ?? []
            positiveLabelFeeds += positives.count
            let rankedIDs = (result.matches + result.overflowMatches).map { $0.channel.id }
            fullReturnedPositiveFeeds += rankedIDs.filter(positives.contains).count
            if statusRaw == "in" { explicitNegativeLabels += negatives.count }
            if positives.isEmpty { noLabelEvents += 1 } else {
                positiveEvents += 1
                if statusRaw == "in" { livePositiveEvents += 1 } else { upcomingPositiveEvents += 1 }
                let ranked = rankedIDs
                if ranked.first.map(positives.contains) == true {
                    top1 += 1
                    if statusRaw == "in" { top1Live += 1 } else { top1Upcoming += 1 }
                }
                if ranked.prefix(3).contains(where: positives.contains) {
                    top3 += 1
                    if statusRaw == "in" { top3Live += 1 } else { top3Upcoming += 1 }
                }
                if !ranked.contains(where: positives.contains) { retrievalMiss += 1 }
                for positiveID in positives where !ranked.contains(positiveID) {
                    guard let positiveChannel = index.channel(id: positiveID),
                          let isolatedIndex = KyroSportsChannelIndex.build(channels: [positiveChannel]),
                          let isolatedKeys = isolatedIndex.guideKeyMap(for: guide) else { continue }
                    let isolated = KyroSportsStreamMatcher.match(request: request, index: isolatedIndex,
                                                                  guide: guide, guideKeys: isolatedKeys)
                    let isolatedFound = (isolated.matches + isolated.overflowMatches).contains { $0.channel.id == positiveID }
                    if isolatedFound { isolatedRecoveredFeeds += 1 } else { matcherLabelDisagreements += 1 }
                    var legacyRequest = request
                    legacyRequest.useIntelligence = false
                    let legacy = KyroSportsStreamMatcher.match(request: legacyRequest, index: isolatedIndex,
                                                                guide: guide, guideKeys: isolatedKeys)
                    if (legacy.matches + legacy.overflowMatches).contains(where: { $0.channel.id == positiveID }) {
                        baselineRecoveredFeeds += 1
                    }
                }
                let automatic = result.autoPlayCandidates.map { $0.channel.id }
                if statusRaw == "in" {
                    if automatic.contains(where: positives.contains) { correctLiveAuto += 1 }
                    if ranked.contains(where: positives.contains) && !automatic.contains(where: positives.contains) { gatedManual += 1 }
                } else if !automatic.isEmpty {
                    scheduledAuto += automatic.count
                }
            }
            for automatic in result.autoPlayCandidates.map({ $0.channel.id }) {
                if statusRaw == "in" {
                    if negatives.contains(automatic) { explicitNegativeAuto += 1 }
                    else if !positives.contains(automatic) { unverifiedLiveAuto += 1 }
                } else if negatives.contains(automatic) {
                    explicitNegativeAuto += 1
                }
            }
            let metrics = channelMetrics[eventID] ?? [:]
            let namedCandidates = Int(number(metrics["namedCandidates"]) ?? 0)
            let queryableGuides = Int(number(metrics["queryableGuides"]) ?? 0)
            let categoryGuides = Int(number(metrics["categoryGuides"]) ?? 0)
            let queriedGuides = Int(number(metrics["queriedGuides"]) ?? 0)
            let unqueriedGuides = Int(number(metrics["unqueriedGuides"]) ?? 0)
            let unqueriedCategoryGuides = Int(number(metrics["unqueriedCategoryGuides"]) ?? 0)
            if namedCandidates > 0 { catalogNamedEvents += 1 }
            let evidenceClass: String
            if !positives.isEmpty { evidenceClass = "labeled_event_feed" }
            else if unqueriedGuides > 0 { evidenceClass = "candidate_not_queried" }
            else if queryableGuides > 0 { evidenceClass = "event_candidates_queried_no_positive_guide" }
            else if categoryGuides > 0 && unqueriedCategoryGuides > 0 { evidenceClass = "broad_category_sample_incomplete" }
            else if categoryGuides > 0 { evidenceClass = "category_candidates_no_positive_guide" }
            else { evidenceClass = "no_catalog_candidate_from_observed_names" }
            print("event \(eventID) status=\(statusRaw) evidence=\(evidenceClass) named_candidates=\(namedCandidates) event_guide_candidates=\(queryableGuides) category_guide_candidates=\(categoryGuides) queried_guides=\(queriedGuides) unqueried_event_guides=\(unqueriedGuides) unqueried_category_guides=\(unqueriedCategoryGuides) labeled_feeds=\(positives.count) explicit_negatives=\(negatives.count) guide_rows=\(result.diagnostics.guideRows) name_candidates=\(result.diagnostics.nameCandidates) accepted=\(result.diagnostics.acceptedMatches) ranked=\(result.matches.count + result.overflowMatches.count) auto=\(result.autoPlayCandidates.count) truncated=\(result.diagnostics.guideRowsTruncated) duration_ms=\(String(format: "%.3f", result.diagnostics.matchDuration * 1_000))")
        }
        matcherMS.sort()
        let p50 = matcherMS.isEmpty ? 0 : matcherMS[matcherMS.count / 2]
        let p95 = matcherMS.isEmpty ? 0 : matcherMS[min(matcherMS.count - 1, Int(Double(matcherMS.count - 1) * 0.95))]
        let timing = root["timing"] as? [String: Any] ?? [:]
        let catalogMs = number(timing["catalogMs"]) ?? 0
        let scheduleMs = number(timing["scheduleMs"]) ?? 0
        let epgMs = number(timing["epgMs"]) ?? 0
        let epgOK = Int(number(timing["epgQueriesSuccessful"]) ?? 0)
        let epgFailed = Int(number(timing["epgQueriesFailed"]) ?? 0)
        print("live_provider_audit catalog=\(channels.count) indexed_candidates=\(index.channels.count) guide_rows=\(guide.programCount) events=\(eventRows.count) metadata_positive_events=\(positiveEvents) positive_live_events=\(livePositiveEvents) positive_upcoming_events=\(upcomingPositiveEvents) positive_feed_labels=\(positiveLabelFeeds) full_matcher_positive_feeds=\(fullReturnedPositiveFeeds) isolated_recovered_after_full_miss=\(isolatedRecoveredFeeds) legacy_recovered_after_intelligence_miss=\(baselineRecoveredFeeds) label_vs_isolated_matcher_disagreement=\(matcherLabelDisagreements) no_positive_label_events=\(noLabelEvents) catalog_named_events=\(catalogNamedEvents) top1=\(top1)/\(positiveEvents) top3=\(top3)/\(positiveEvents) top1_live=\(top1Live)/\(livePositiveEvents) top3_live=\(top3Live)/\(livePositiveEvents) top1_upcoming=\(top1Upcoming)/\(upcomingPositiveEvents) top3_upcoming=\(top3Upcoming)/\(upcomingPositiveEvents) live_correct_auto=\(correctLiveAuto)/\(livePositiveEvents) live_false_auto=\(explicitNegativeAuto)/\(explicitNegativeLabels) live_unverified_auto=\(unverifiedLiveAuto) scheduled_auto_candidates=\(scheduledAuto) retrieval_miss=\(retrievalMiss) live_ranked_positive_blocked_by_gate=\(gatedManual) index_build_ms=\(String(format: "%.3f", index.buildDuration * 1_000)) matcher_p50_ms=\(String(format: "%.3f", p50)) matcher_p95_ms=\(String(format: "%.3f", p95)) catalog_fetch_ms=\(String(format: "%.1f", catalogMs)) schedule_fetch_ms=\(String(format: "%.1f", scheduleMs)) epg_fetch_ms=\(String(format: "%.1f", epgMs)) epg_requests_ok=\(epgOK) epg_requests_failed=\(epgFailed)")
    }
#endif

    static func scopedManualLearning() {
        let suite = "kyro.sports-learning.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let instant = Date.now
        let learning = KyroSportsManualLearning(defaults: defaults)
        let provider = UUID()
        let event = game(broncos, at: chiefs)
        let other = game(broncos, at: chiefs, id: "different")
        let updated = game(broncos, at: chiefs, start: now + 3600)
        let first = KyroSportsStreamMatch(id: "first", channel: channel("first", "first source"), program: nil,
                                          confidence: .low, score: 30, reasons: [], isStale: true, source: .channelName)
        let selected = KyroSportsStreamMatch(id: "secret-channel-label", channel: channel("private-id", "private hostname"),
                                             program: nil, confidence: .low, score: 10, reasons: [], isStale: true,
                                             source: .channelName)
        var verified = first
        verified.isAutoPlayEligible = true
        var result = KyroSportsStreamMatchResult(confidence: .high, matches: [verified], manualSearchQuery: "",
                                                 guideWasStale: true, indexWasCancelled: false)
        result.autoPlayCandidates = [verified]
        result.rankedManualCandidates = [first, selected]
        let revision = KyroSportsLiveNowRevision(providerID: provider, catalogRevision: 1, guideGeneration: 1)
        result.associationRevision = revision
        let driver = RankingDriver()
        driver.sportsAssociationRevision = revision
        let coordinator = KyroSportsPlaybackCoordinator(scheduler: RankingScheduler())
        coordinator.driver = driver
        let token = coordinator.beginSearching(event)
        coordinator.start(result, for: event, token: token, allowsAutomaticPlayback: true)
        driver.state = .playing
        coordinator.sessionDidChange()
        check(coordinator.phase == .presented, "a verified feed opens the existing player")
        driver.sportsAssociationRevision = .init(providerID: provider, catalogRevision: 1, guideGeneration: 2)
        check(!coordinator.switchTo(selected) && driver.channelID == first.channel.id, "a stale advisory selection cannot retune")
        driver.sportsAssociationRevision = revision
        check(coordinator.switchTo(selected) && driver.channelID == selected.channel.id, "manual selection uses the existing retune")
        check(learning.counts(now: instant).isEmpty, "retuning does not confirm or record feedback")
        learning.confirm(verified, game: event, provider: provider, gap: .missingGuide, now: instant)
        check(learning.counts(now: instant).isEmpty, "verified rows are not learned")
        learning.confirm(selected, game: event, provider: provider, gap: .missingGuide, now: instant)
        check(learning.rank([first, selected], game: event, provider: provider, now: instant) == [selected, first],
              "explicit feedback reorders existing manual leads only")
        check(!learning.isConfirmed(selected, game: other, provider: provider, now: instant)
              && !learning.isConfirmed(selected, game: updated, provider: provider, now: instant)
              && !learning.isConfirmed(selected, game: event, provider: UUID(), now: instant),
              "event, schedule signature and provider are independently scoped")
        check(!learning.isConfirmed(selected, game: event, provider: provider, now: instant + KyroSportsManualLearning.lifetime),
              "confirmation expires at its privacy boundary")
        let persisted = defaults.string(forKey: KyroSportsManualLearning.defaultsKey) ??
            defaults.data(forKey: KyroSportsManualLearning.defaultsKey).map { String(decoding: $0, as: UTF8.self) } ?? ""
        check(persisted.contains("missingGuide") && !["private", "https", "Broncos", provider.uuidString].contains { persisted.contains($0) },
              "only salted digest and a structural evidence code persist")
        let reloaded = KyroSportsManualLearning(defaults: defaults)
        check(reloaded.isConfirmed(selected, game: event, provider: provider, now: instant + 1), "reload preserves scoped feedback")
        reloaded.forget(selected, game: event, provider: provider)
        check(reloaded.counts(now: instant + 1).isEmpty, "forget reverses feedback and its evidence bit")
        for idx in 0...KyroSportsManualLearning.capacity {
            let next = game(broncos, at: chiefs, id: "cap-\(idx)")
            reloaded.confirm(selected, game: next, provider: provider, gap: .staleGuide, now: instant + Double(idx))
        }
        check(reloaded.counts(now: instant + 60)[.staleGuide] == KyroSportsManualLearning.capacity, "feedback persistence is capped")
        reloaded.clear()
        check(defaults.data(forKey: KyroSportsManualLearning.defaultsKey) == nil, "clear erases confirmation and telemetry bytes")
        check(KyroSportsStreamRowModel.explicitFeedLabels("US Boston Regional").isEmpty
              && KyroSportsStreamRowModel.explicitFeedLabels("Home Feed Español") == ["Home feed", "Spanish · listed"],
              "feed labels require explicit listing evidence")
    }

    static func intelligenceParity(measure: Bool) {
        check(KyroSportsCanonicalBroadcasters.ids(in: "ESPN+ / TNT Sports") == ["espn_plus", "tnt_sports_uk"],
              "streaming and international aliases do not inherit the shorter network identity")
        check(!KyroSportsCanonicalBroadcasters.matches(channelName: "CBS Sports Network HD", broadcast: "CBS"),
              "a network affiliate variant is not the main channel for corroboration")
        let event = game(broncos, at: chiefs, broadcast: "ESPN+")
        let verified = channel("proper", "ESPN Plus HD", guide: "proper")
        let wrongNetwork = channel("wrong", "ESPN HD", guide: "wrong", group: "ESPN Plus")
        let uncertain = channel("spelling", "NFL Broncso vs Chifes")
        let classic = channel("classic", "NFL Classics: Broncos vs Chiefs", guide: "classic")
        func guideData(summary: String = "Denver Broncos vs Kansas City Chiefs", old: Bool = false,
                       conflict: Bool = false) -> EPGIndex {
            let programmes = ["proper", "wrong", "classic"].map { id in
                EPGProgram(channelID: id, start: now - 300, end: now + 7_200,
                           title: id == "classic" ? "NFL Classics" : "NFL Football",
                           subtitle: conflict ? "Denver Broncos vs Buffalo Bills" : nil, summary: summary)
            }
            return try! EPGIndex(document: EPGDocument(channels: programmes.map { .init(id: $0.channelID, displayNames: []) },
                                                       programs: programmes), fetchedAt: old ? now - 172_800 : now,
                                 now: now, limits: EPGLimits())
        }
        func request(_ on: Bool) -> KyroSportsStreamMatchRequest {
            var value = KyroSportsStreamMatchRequest(game: event, now: now)
            value.useIntelligence = on
            return value
        }
        let feeds = [wrongNetwork, verified, uncertain, classic]
        let baseline = KyroSportsStreamMatcher.matchSynchronously(request: request(false), channels: feeds, guide: guideData())
        let updated = KyroSportsStreamMatcher.matchSynchronously(request: request(true), channels: feeds, guide: guideData())
        check(baseline.autoPlayCandidates.isEmpty, "v1 does not autoplay a description-only match")
        check(updated.autoPlayCandidates.map(\.channel.id) == ["proper"],
              "only the accurate fresh description plus exact broadcaster enters the unchanged playback queue")
        check(updated.availability == .verified && updated.rankedManualCandidates.contains { $0.channel.id == "spelling" },
              "verified feeds do not hide advisory spelling leads")
        check(updated.rankedManualCandidates.allSatisfy { !$0.isAutoPlayEligible }, "rank never creates autoplay")
        var inPlayer = KyroSportsPlaybackContext(game: event, alternatives: updated.matches,
                                                 broadcasters: updated.possibleBroadcasters,
                                                 rankedManualCandidates: updated.rankedManualCandidates)
        inPlayer.currentChannelID = "proper"
        check(inPlayer.manualSwitchRows.contains { $0.channel.id == "spelling" } &&
              inPlayer.manualSwitchRows.allSatisfy { !$0.isAutoPlayEligible && $0.source != .broadcaster },
              "the player separates cached uncertain feeds from confirmed alternatives and broadcaster-only leads")
        inPlayer.currentChannelID = "spelling"
        check(!inPlayer.manualSwitchRows.contains { $0.channel.id == "spelling" }, "a selected manual feed stops being an alternate")
        let alias = channel("hd", "USA | ESPN Plus FHD", guide: "proper")
        let affiliate = channel("affiliate", "ESPN Plus Milwaukee", guide: "proper")
        let variants = KyroSportsStreamMatcher.matchSynchronously(
            request: request(true), channels: [verified, alias], guide: guideData())
        check(!variants.autoPlayCandidates.isEmpty, "quality variants of one station may use the same listing")
        let shared = KyroSportsStreamMatcher.matchSynchronously(
            request: request(true), channels: [verified, affiliate], guide: guideData())
        check(shared.autoPlayCandidates.isEmpty && shared.matches.count == 2,
              "a listing shared with a different station supports manual selection only")
        for source in [guideData(old: true), guideData(conflict: true), guideData(summary: "Denver Broncos vs Buffalo Bills")] {
            let result = KyroSportsStreamMatcher.matchSynchronously(request: request(true), channels: feeds, guide: source)
            check(result.autoPlayCandidates.isEmpty, "stale guide or conflicting opponent cannot be corroborated")
        }
        let noGuide = KyroSportsStreamMatcher.matchSynchronously(request: request(true), channels: [uncertain, verified], guide: nil)
        check(noGuide.availability == .uncertain && noGuide.autoPlayCandidates.isEmpty,
              "missing guide keeps candidates visible without inferring autoplay")
        let noCandidate = KyroSportsStreamMatcher.matchSynchronously(request: request(true),
                                                                     channels: [channel("unrelated", "News International")], guide: nil)
        check(noCandidate.availability == .noCandidate, "empty candidate set is not a catalog outage")

        var cache = KyroSportsAssociationCache()
        let provider = UUID()
        let scope = KyroSportsLiveNowRevision(providerID: provider, catalogRevision: 3, guideGeneration: 8)
        cache.store(updated, game: event, scope: scope, ranking: .standard, now: now)
        check(cache.read(event, scope: scope, ranking: .standard, now: now + 1) == updated, "proactive association read")
        check(cache.read(event, scope: scope, ranking: .standard, now: now + 30) == nil, "queue cache expires")
        let revised = game(broncos, at: chiefs, broadcast: "ESPN+", start: now + 3_600)
        check(cache.read(revised, scope: scope, ranking: .standard, now: now + 1) == nil, "corrected kickoff invalidates cache")
        let newGuide = KyroSportsLiveNowRevision(providerID: provider, catalogRevision: 3, guideGeneration: 9)
        check(cache.read(event, scope: newGuide, ranking: .standard, now: now + 1) == nil, "fresh guide generation invalidates cache")

        guard measure else { return }
        let guide = guideData()
        for size in [5_000, 10_000, 20_000, 40_000] {
            let catalogue = feeds + (0..<(size - feeds.count)).map {
                channel("noise-\($0)", "US News Group \($0) \(["Prairie", "Bayview", "Lakeside", "Pioneer", "Windsor"][$0 % 5])")
            }
            let index = KyroSportsChannelIndex.build(channels: catalogue)!
            let guideKeys = index.guideKeyMap(for: guide)
            var before = request(true)
            before.useGuideIdentityAudit = false
            let after = request(true)
            func sample(_ policy: KyroSportsStreamMatchRequest) -> Double {
                let start = DispatchTime.now().uptimeNanoseconds
                let result = KyroSportsStreamMatcher.match(request: policy, index: index, guide: guide, guideKeys: guideKeys)
                precondition(result.autoPlayCandidates.count == 1)
                return Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000
            }
            var one: [Double] = [], two: [Double] = []
            for iteration in 0..<40 {
                if iteration.isMultiple(of: 2) { one.append(sample(before)); two.append(sample(after)) }
                else { two.append(sample(after)); one.append(sample(before)) }
            }
            one.sort(); two.sort()
            print(String(format: "Sports v2 %d channels: index %.2f ms; warm p50/p95 Batch4 %.3f/%.3f ms, audited %.3f/%.3f ms",
                         size, index.buildDuration * 1_000, one[19], one[37], two[19], two[37]))
        }
    }

    static func scheduleDisclosures() {
        let football = game(broncos, at: chiefs, id: "playing")
        let upcomingFootball = game(broncos, at: chiefs, id: "late", status: .scheduled)
        let unmatchedBasketball = game(celtics, at: lakers, id: "unmatched")
        let finalBasketball = game(knicks, at: heat, id: "result", status: .final)
        let games = [football, unmatchedBasketball, upcomingFootball, finalBasketball]
        let order: [KyroSportLeague] = [.nba, .nfl, .mlb]
        func rows(_ expanded: Set<KyroSportLeague>) -> [KyroSportsScheduleRow] {
            KyroSportsScheduleLayout.disclosureRows(for: games, order: order, expanded: expanded)
        }
        check(rows([]) == [.sportHeader(.nba, gameCount: 2), .sportHeader(.nfl, gameCount: 2)],
              "all schedule cards are collapsed, including live-only leagues")
        check(rows([.nba]) == [.sportHeader(.nba, gameCount: 2), .game(unmatchedBasketball),
                              .game(finalBasketball), .sportHeader(.nfl, gameCount: 2)],
              "live events with no verified stream remain visible inside their expanded league")
        check(rows([.nba, .nfl]) == [.sportHeader(.nba, gameCount: 2), .game(unmatchedBasketball), .game(finalBasketball),
                                   .sportHeader(.nfl, gameCount: 2), .game(football), .game(upcomingFootball)],
              "independent expansion preserves every game's identity, live status and order")

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: now)!
        let later = game(celtics, at: lakers, id: "tomorrow", status: .scheduled, start: tomorrow)
        let selectedDay = KyroSportsDaySchedule.aggregate([[football, unmatchedBasketball, later], [football]],
                                                         on: now, calendar: calendar)
        let selectedRows = KyroSportsScheduleLayout.disclosureRows(for: selectedDay, order: order, expanded: [.nba, .nfl])
        check(selectedRows.filter { !$0.isSportHeader } == [.game(unmatchedBasketball), .game(football)],
              "date-filtered schedule neither duplicates the same event identity nor pulls in other days")
        let nextDay = KyroSportsDaySchedule.aggregate([[football, unmatchedBasketball, later]], on: tomorrow, calendar: calendar)
        check(KyroSportsScheduleLayout.disclosureRows(for: nextDay, order: order, expanded: []) == [.sportHeader(.nba, gameCount: 1)],
              "changing dates recalculates the collapsed league counts from that day's events")
    }

    // MARK: Intelligent playback, cycle 3

    /// A healthy 1080p feed leads a 4K feed that keeps failing or stalling; the penalty is about
    /// one quality step, needs recent evidence, and lifts again on recovery.
    static func unstableHighResolution() {
        let game = game(broncos, at: chiefs)
        let feeds = [channel("uhd", "NFL 01: Broncos @ Chiefs 4K"), channel("fhd", "NFL 02: Broncos @ Chiefs FHD"),
                     channel("hd", "NFL 03: Broncos @ Chiefs 720p")]
        func order(_ health: KyroSportsStreamHealthSnapshot, _ preference: KyroSportsBroadcastPreference = .bestAvailable,
                   at date: Date = now) -> [String] {
            ids(KyroSportsStreamMatcher.matchSynchronously(
                request: .init(game: game, now: date, ranking: .init(preference: preference, health: health)),
                channels: feeds, guide: nil))
        }
        check(order(.empty) == ["uhd", "fhd", "hd"], "cold start: unknown history keeps quality order")

        var stalling = KyroSportsStreamHealthSnapshot()
        stalling.channels["uhd"] = health {
            $0.recordSuccess(at: now.addingTimeInterval(-3_000), startup: 1, video: nil)
            $0.recordStall(at: now.addingTimeInterval(-2_000))
            $0.recordStall(at: now.addingTimeInterval(-600))
        }
        check(order(stalling) == ["fhd", "uhd", "hd"], "a 4K feed that stalled twice follows a healthy 1080p feed")
        check(order(stalling, .prefer1080p) == ["fhd", "hd", "uhd"], "1080p Preferred: the unstable 4K feed drops one step in its own order (FHD, 4K, 720p)")
        check(order(stalling, .lowestBandwidth) == order(.empty, .lowestBandwidth), "Lowest Bandwidth ignores the penalty")

        var oneStall = KyroSportsStreamHealthSnapshot()
        oneStall.channels["uhd"] = health { $0.recordStall(at: now.addingTimeInterval(-600)) }
        check(order(oneStall).first == "uhd", "one stall is not evidence of instability")

        var flaky = KyroSportsStreamHealthSnapshot()
        flaky.channels["uhd"] = health {
            $0.recordFailure(at: now.addingTimeInterval(-4 * 3_600), unavailableAtSource: false)
            $0.recordSuccess(at: now.addingTimeInterval(-3 * 3_600), startup: 2, video: nil)
            $0.recordFailure(at: now.addingTimeInterval(-1_200), unavailableAtSource: false)
        }
        check(!(flaky.channels["uhd"]?.isFailing(at: now) ?? true), "fixture: one failure since its success is not 'failing'")
        check(order(flaky) == ["fhd", "uhd", "hd"], "failures between successes still mark the 4K feed unstable")

        var unstableHDOnly = KyroSportsStreamHealthSnapshot()
        unstableHDOnly.channels["uhd"] = stalling.channels["uhd"]
        unstableHDOnly.channels["fhd"] = stalling.channels["uhd"]
        check(order(unstableHDOnly).filter { $0 != "hd" } == ["uhd", "fhd"],
              "two unstable feeds keep their quality order between themselves")
        let pair = [feeds[0], feeds[2]]
        let bounded = ids(rank(game, pair, nil, .init(preference: .bestAvailable, health: stalling)))
        check(bounded == ["uhd", "hd"], "bounded: an unstable 4K feed still leads a healthy 720p feed")

        var recovered = stalling
        recovered.channels["uhd"]?.recordSuccess(at: now.addingTimeInterval(-300), startup: 1, video: nil)
        check(order(recovered).first == "fhd", "one clean start is not yet a recovery")
        recovered.channels["uhd"]?.recordSuccess(at: now.addingTimeInterval(-60), startup: 1, video: nil)
        check(order(recovered).first == "uhd", "two clean starts since the last stall restore 4K first")
        check(order(stalling, at: now.addingTimeInterval(3 * 3_600)).first == "uhd", "stalls older than two hours age out")

        // The row says why a higher-quality feed sits lower; a healthy or failing feed does not say it.
        func detail(_ id: String, _ health: KyroSportsStreamHealthSnapshot) -> String {
            let result = rank(game, feeds, nil, .init(preference: .bestAvailable, health: health))
            guard let match = (result.matches + result.overflowMatches).first(where: { $0.channel.id == id }) else { return "" }
            return KyroSportsStreamRowModel(match: match, status: .untested, isCurrent: false).broadcastDetail ?? ""
        }
        check(detail("uhd", stalling).hasSuffix(" · Unstable recently"), "an unstable feed says so: \(detail("uhd", stalling))")
        check(!detail("fhd", stalling).contains("Unstable") && !detail("uhd", .empty).contains("Unstable"),
              "healthy and unknown feeds carry no reason")
        check(!detail("uhd", recovered).contains("Unstable"), "a recovered feed loses the reason")
        var failing = KyroSportsStreamHealthSnapshot()
        failing.channels["uhd"] = health {
            $0.recordFailure(at: now.addingTimeInterval(-1_200), unavailableAtSource: false)
            $0.recordFailure(at: now.addingTimeInterval(-600), unavailableAtSource: false)
        }
        check(detail("uhd", failing).hasSuffix(" · Failed recently") && !detail("uhd", failing).contains("Unstable"),
              "a failing feed shows one reason, not both: \(detail("uhd", failing))")

        // The event gate is untouched: a confirmed but unstable 4K match still leads an uncertain one.
        let gate = rank(game, [channel("conf", "NFL 10: Broncos @ Chiefs 4K"), channel("maybe", "Broncos Chiefs FHD", guide: "x")],
                        guide([("x", "Football: Broncos at Chiefs")], fetchedAt: now.addingTimeInterval(-3 * 24 * 3600)),
                        .init(preference: .bestAvailable, health: { var h = stalling; h.channels["conf"] = stalling.channels["uhd"]; return h }()))
        check(gate.matches.first?.channel.id == "conf", "instability never lets an uncertain match lead a confirmed one")
    }

    /// The player's Other Feeds list honours the 5 / 10 limit; the stream on screen and network
    /// channels are outside it.
    static func otherFeedsLimit() {
        let game = game(broncos, at: chiefs, broadcast: "CBS")
        let feeds = (1...12).map { channel("f\($0)", String(format: "NFL %02d: Broncos @ Chiefs", $0)) }
        let result = rank(game, feeds, nil)
        let network = [channel("cbs", "US| CBS 4 Denver (KCNC)")]
        let networkMatches = rank(game, feeds + network, nil).possibleBroadcasters
        let sections = KyroSportsStreamSection.prioritizedForSwitching(KyroSportsStreamSection.make(
            matches: result.matches, overflow: result.overflowMatches, broadcasters: networkMatches,
            status: { _ in .untested }, currentChannelID: result.matches.first?.channel.id))
        func otherFeedIDs(_ capped: [KyroSportsStreamSection]) -> [String] {
            capped.filter { $0.kind != .nowPlaying && $0.kind != .networkChannels }.flatMap(\.rows).map(\.id)
        }
        let all = otherFeedIDs(sections)
        check(all.count == 11, "fixture: eleven other feeds of the event (\(all.count))")
        let five = KyroSportsStreamSection.cappedFeeds(sections, limit: KyroSportsOtherFeedsLimit.top5.count)
        check(otherFeedIDs(five) == Array(all.prefix(5)), "Top 5: the first five other feeds, in order")
        check(five.first?.kind == .nowPlaying && five.first?.rows.count == 1, "the stream on screen always stays")
        func networkIDs(_ list: [KyroSportsStreamSection]) -> [String] {
            list.filter { $0.kind == .networkChannels }.flatMap(\.rows).map(\.id)
        }
        check(!networkIDs(sections).isEmpty && networkIDs(five) == networkIDs(sections),
              "channels are listed separately and not counted")
        let ten = KyroSportsStreamSection.cappedFeeds(sections, limit: KyroSportsOtherFeedsLimit.top10.count)
        check(otherFeedIDs(ten) == Array(all.prefix(10)), "Top 10: the first ten other feeds")
        check(KyroSportsStreamSection.cappedFeeds(sections, limit: 0).allSatisfy { $0.kind == .nowPlaying || $0.kind == .networkChannels },
              "a zero limit leaves only the current stream and channels")

        let defaults = UserDefaults(suiteName: "kyro.feeds.\(UUID())")!
        check(KyroSportsOtherFeedsLimit.load(from: defaults) == .top5, "Top 5 is the default")
        KyroSportsOtherFeedsLimit.top10.save(to: defaults)
        check(KyroSportsOtherFeedsLimit.load(from: defaults) == .top10, "Top 10 persists")
        KyroSportsOtherFeedsLimit.top5.save(to: defaults)
        check(defaults.object(forKey: KyroSportsOtherFeedsLimit.defaultsKey) == nil, "the default is stored as absent")
        defaults.set("7", forKey: KyroSportsOtherFeedsLimit.defaultsKey)
        check(KyroSportsOtherFeedsLimit.load(from: defaults) == .top5, "an unknown stored value falls back to Top 5")
    }

    static func exactOtherFeeds() {
        let event = game(broncos, at: chiefs, broadcast: "CBS")
        let matched = rank(event, [
            channel("exact", "NFL 01: Broncos @ Chiefs"),
            channel("overflow", "NFL 02: Broncos @ Chiefs"),
            channel("manual", "NFL 03: Broncos @ Chiefs"),
            channel("uncertain", "NFL 04: Broncos @ Chiefs"),
            channel("network", "US| CBS 4 Denver (KCNC)")
        ], nil)
        let exact = matched.matches.first { $0.channel.id == "exact" }!
        let overflow = matched.matches.first { $0.channel.id == "overflow" }!
        var manual = matched.matches.first { $0.channel.id == "manual" }!
        manual.source = .manual
        var uncertain = matched.matches.first { $0.channel.id == "uncertain" }!
        uncertain.isAutoPlayEligible = false
        var context = KyroSportsPlaybackContext(game: event, alternatives: [exact, manual],
                                               overflow: [overflow, uncertain],
                                               broadcasters: matched.possibleBroadcasters)
        context.currentChannelID = "exact"
        check(context.eventAlternatives.map(\.channel.id) == ["overflow"],
              "an exact overflow feed alone enables switching; manual and weak feeds don't")
        check(context.eventSwitchRows.map(\.channel.id) == ["exact", "overflow"],
              "network-only channels never appear as feeds of the current game")
        context.currentChannelID = "manual"
        check(context.eventSwitchRows.map(\.channel.id) == ["manual", "exact", "overflow"],
              "keep a manually selected stream visible without upgrading its evidence")
    }

    final class LiveNowSource: KyroSportsLiveNowSource {
        var liveNowAvailability: KyroSportsLiveNowAvailability
        var result: KyroSportsStreamMatchResult

        init(_ revision: KyroSportsLiveNowRevision, _ result: KyroSportsStreamMatchResult) {
            liveNowAvailability = .ready(revision)
            self.result = result
        }

        func liveNowMatches(for game: KyroSportsGame, now: Date) async -> KyroSportsStreamMatchResult? { result }
    }

    static func liveNowRefreshEvidence() async {
        let event = game(broncos, at: chiefs, broadcast: "CBS")
        let corrected = game(broncos, at: chiefs, broadcast: "ESPN")
        let feed = channel("exact", "NFL 01: Broncos @ Chiefs")
        let provider = UUID()
        let revision = KyroSportsLiveNowRevision(providerID: provider, catalogRevision: 1, guideGeneration: 1)
        let source = LiveNowSource(revision, rank(event, [feed], nil))
        let model = KyroSportsLiveNowModel(source: source)
        model.update(games: [event], now: now)
        await model.settle()
        check(model.canPlay(event), "a live event with current strong evidence can play")
        let collapsed = KyroSportsScheduleLayout.disclosureRows(for: [event], order: [.nfl], expanded: [])
        let open = KyroSportsScheduleLayout.disclosureRows(for: [event], order: [.nfl], expanded: [.nfl])
        check(model.items.map(\.id) == [event.id] && collapsed == [.sportHeader(.nfl, gameCount: 1)]
              && open == [.sportHeader(.nfl, gameCount: 1), .game(event)],
              "a matched Live Now event is not a standalone schedule card, but remains in its league on demand")
        check(!model.canPlay(corrected), "an event with corrected metadata cannot reuse the old match")
        source.liveNowAvailability = .ready(.init(providerID: provider, catalogRevision: 2, guideGeneration: 1))
        model.update(games: [event], now: now)
        check(!model.items.isEmpty && !model.canPlay(event), "stale catalog evidence may keep a card but cannot unlock playback")
        model.update(games: [corrected], now: now)
        await model.settle()
        check(model.canPlay(corrected) && !model.canPlay(event),
              "a correction supersedes in-flight evidence even if the event ID and catalog revision have not changed")
        model.update(games: [corrected], now: now.addingTimeInterval(KyroSportsLiveNowModel.evidenceLifetime))
        check(!model.canPlay(corrected), "expired evidence is informational until refreshed")
        await model.settle()
        check(model.canPlay(corrected), "fresh evidence unlocks playback again")
    }

    // MARK: Fixtures

    static func team(_ nickname: String, _ location: String?, _ abbreviation: String, _ league: KyroSportLeague) -> KyroSportsTeam {
        KyroSportsTeam(id: abbreviation, league: league, abbreviation: abbreviation, nickname: nickname, location: location)
    }

    static func game(_ away: KyroSportsTeam, at home: KyroSportsTeam, broadcast: String? = nil,
                     id: String = "g1", status: KyroGameStatus = .live, start: Date? = nil) -> KyroSportsGame {
        KyroSportsGame(id: KyroGameID(provider: "espn", league: home.league, rawID: id), league: home.league,
                       startTime: start ?? now, status: status, home: KyroGameTeam(team: home), away: KyroGameTeam(team: away),
                       broadcast: broadcast)
    }

    static func channel(_ id: String, _ name: String, guide: String? = nil, group: String = "Sports",
                        url: String? = nil) -> LiveTVChannel {
        LiveTVChannel(id: id, guideID: guide, name: name,
                      streamURL: URL(string: url ?? "https://iptv.example.invalid/live/\(id).ts")!,
                      logoURL: nil, category: group)
    }

    static func guide(_ listings: [(channel: String, title: String)], fetchedAt: Date? = nil) -> EPGIndex {
        let ids = Array(Set(listings.map(\.channel))).sorted()
        let document = EPGDocument(channels: ids.map { EPGChannel(id: $0, displayNames: [$0]) }, programs: listings.map {
            EPGProgram(channelID: $0.channel, start: now.addingTimeInterval(-10 * 60), end: now.addingTimeInterval(3 * 60 * 60),
                       title: $0.title)
        })
        return try! EPGIndex(document: document, fetchedAt: fetchedAt ?? now, now: now, limits: EPGLimits())
    }

    static func rank(_ game: KyroSportsGame, _ channels: [LiveTVChannel], _ guide: EPGIndex?,
                     _ input: KyroSportsRankingInput = .standard) -> KyroSportsStreamMatchResult {
        KyroSportsStreamMatcher.matchSynchronously(request: .init(game: game, now: now, ranking: input),
                                                   channels: channels, guide: guide)
    }

    static func ids(_ result: KyroSportsStreamMatchResult) -> [String] {
        (result.matches + result.overflowMatches).map(\.channel.id)
    }

    /// The pre-change order: matcher score, then guide confirmation, then channel ID.
    static func before(_ result: KyroSportsStreamMatchResult) -> [String] {
        (result.matches + result.overflowMatches).sorted(by: KyroSportsStreamMatcher.rankedBefore).map(\.channel.id)
    }

    static func report(_ title: String, _ result: KyroSportsStreamMatchResult) {
        defer { fflush(stdout) }
        let rows = result.matches + result.overflowMatches
        func name(_ id: String) -> String { rows.first { $0.channel.id == id }?.channel.name ?? id }
        print("\n\(title)")
        print("  Before: " + before(result).map(name).joined(separator: "  >  "))
        print("  After:  " + ids(result).map(name).joined(separator: "  >  "))
        digest.append(title + ":" + ids(result).joined(separator: ","))
    }

    static func health(_ edit: (inout KyroSportsStreamHealth) -> Void) -> KyroSportsStreamHealth {
        var value = KyroSportsStreamHealth()
        edit(&value)
        return value
    }

    // Teams
    static let broncos = team("Broncos", "Denver", "DEN", .nfl)
    static let chiefs = team("Chiefs", "Kansas City", "KC", .nfl)
    static let celtics = team("Celtics", "Boston", "BOS", .nba)
    static let lakers = team("Lakers", "Los Angeles", "LAL", .nba)
    static let knicks = team("Knicks", "New York", "NY", .nba)
    static let heat = team("Heat", "Miami", "MIA", .nba)
    static let royals = team("Royals", "Kansas City", "KC", .mlb)
    static let yankees = team("Yankees", "New York", "NYY", .mlb)
    static let bruins = team("Bruins", "Boston", "BOS", .nhl)
    static let rangers = team("Rangers", "New York", "NYR", .nhl)
    static let arsenal = team("Arsenal", nil, "ARS", .soccer)
    static let chelsea = team("Chelsea", nil, "CHE", .soccer)

    // MARK: Parsing and classification

    static func qualityParsing() {
        func q(_ name: String) -> KyroSportsAdvertisedQuality { .parse(name) }
        check(q("US| NFL 03 4K").resolution == .uhd && q("NBC4K").resolution == .uhd && q("FOX UHD").resolution == .uhd
              && q("Event 2160p").resolution == .uhd, "4K, UHD, 2160p and glued NBC4K read as 4K")
        check(q("ESPN FHD").resolution == .fhd && q("ESPN 1080p").resolution == .fhd && !q("ESPN 1080p").interlaced,
              "FHD and 1080p read as 1080p")
        check(q("CBS 1080i").resolution == .fhd && q("CBS 1080i").interlaced, "1080i is 1080 lines, interlaced")
        check(q("ABC HD").resolution == .hd && q("ABC 720p").resolution == .hd && q("ESPNHD").resolution == .hd, "HD and 720p")
        check(q("Sky Sports HDR").resolution == .unknown && q("Sky Sports HDR").dynamicRange == .hdr,
              "HDR alone does not establish 4K")
        check(q("NBC 4K HDR10").dynamicRange == .hdr10 && q("BBC UHD HLG").dynamicRange == .hlg
              && q("Event 4K Dolby Vision").dynamicRange == .dolbyVision && q("Event 4K DV").dynamicRange == .dolbyVision,
              "HDR10, HLG and Dolby Vision are told apart")
        check(q("NFL 01 1080p 60fps").frameRate == 60 && q("EPL 50p").frameRate == 50 && q("ESPN 1080p").frameRate == nil,
              "frame-rate tags, not resolutions")
        check(q("Sports Plus").resolution == .unknown, "no label, no claim")
    }

    static func broadcastKinds() {
        func kind(_ name: String, group: String = "Sports", source: KyroSportsStreamMatch.Source = .guide) -> KyroSportsBroadcastKind {
            KyroSportsBroadcastRanking.kind(of: KyroSportsStreamMatch(
                id: name, channel: channel(name, name, group: group), program: nil, confidence: .medium, score: 0,
                reasons: [], isStale: false, source: source))
        }
        check(kind("NFL 03: Broncos @ Chiefs", source: .channelName) == .dedicated, "an event channel is dedicated")
        check(kind("ESPN+ 07") == .dedicated && kind("USA | NFL 03") == .dedicated && kind("NBA League Pass 5 FHD") == .dedicated
              && kind("Live Match 4", group: "PPV Events") == .dedicated, "event slots are dedicated")
        check(kind("FOX 5 Atlanta") == .local && kind("US| CBS 4 Denver (KCNC)") == .local && kind("WNBC") == .local
              && kind("ABC 7 Boston WCVB HD") == .local, "stations are local affiliates")
        check(kind("USA | FOX UHD") == .national && kind("NBC4K") == .national && kind("CBS") == .national
              && kind("ESPN 4K") == .national && kind("ES | NBC") == .national && kind("CBS Sports Network HD") == .national && kind("UK| Sky Sports Main Event FHD") == .national,
              "network feeds are national")
        check(kind("NBC Sports Chicago HD") == .regional && kind("NESN") == .regional && kind("YES Network HD") == .regional
              && kind("FanDuel Sports Kansas City") == .regional, "regional sports networks")
        check(kind("Sports Plus 4K") == .alternate, "anything else is an alternate broadcast")
    }

    // MARK: Ranking scenarios

    /// The reported problem: local CBS stations outranked a dedicated game feed.
    static func dedicatedBeatsLocalAffiliates() {
        let game = game(broncos, at: chiefs, broadcast: "CBS")
        let title = "NFL Football: Denver Broncos at Kansas City Chiefs"
        let channels = [
            channel("cbs-den", "US| CBS 4 Denver (KCNC)", guide: "kcnc"),
            channel("cbs-mil", "US| CBS 58 Milwaukee HD", guide: "wdjt"),
            channel("cbs-4k", "US| CBS 4K", guide: "cbs4k"),
            channel("nfl-03", "NFL 03: Broncos @ Chiefs 4K UHD", group: "USA | NFL Game Pass"),
            channel("nfl-07", "NFL 07: Denver Broncos vs Kansas City Chiefs FHD", group: "USA | NFL Game Pass"),
            channel("espn", "ESPN HD", guide: "espn"),
        ]
        let epg = guide([("kcnc", title), ("wdjt", title), ("cbs4k", title), ("espn", "SportsCenter")])
        let result = rank(game, channels, epg)
        report("NFL Broncos at Chiefs (CBS)", result)
        check(before(result).first == "cbs-4k" || before(result).first == "cbs-den", "before: a CBS channel led")
        check(ids(result) == ["nfl-03", "nfl-07", "cbs-4k", "cbs-mil", "cbs-den"],
              "dedicated 4K, dedicated FHD, national 4K, then local affiliates")
        check(result.autoPlayCandidates.first?.channel.id == "nfl-03", "automatic playback tries the recommended feed first")
        check(!ids(result).contains("espn"), "a generic sports channel without evidence is never matched")
        check(result.matches.first?.broadcast?.isRecommended == true
              && result.matches.dropFirst().allSatisfy { $0.broadcast?.isRecommended == false }, "one recommendation")
    }

    static func dedicatedFHDBeatsGenericAndNationalNetworks() {
        let game = game(celtics, at: lakers, broadcast: "ESPN")
        let channels = [
            channel("lp-05", "NBA League Pass 05 FHD", guide: "lp05"),
            channel("espn-4k", "ESPN 4K", guide: "espn4k"),
            channel("generic-4k", "Sports Plus 4K", guide: "sp4k"),
            channel("tnt-4k", "TNT 4K", guide: "tnt"),
        ]
        let epg = guide([("lp05", "Boston Celtics at Los Angeles Lakers"), ("espn4k", "NBA Basketball: Celtics at Lakers"),
                         ("sp4k", "NBA Today"), ("tnt", "Inside the NBA")])
        let result = rank(game, channels, epg)
        report("NBA Celtics at Lakers (ESPN)", result)
        check(ids(result) == ["lp-05", "espn-4k"], "dedicated FHD before national 4K; unrelated 4K channels never appear")
    }

    static func simultaneousGamesAndWrongTeams() {
        let celticsLakers = game(celtics, at: lakers)
        let channels = [
            channel("nba-01", "NBA 01: Celtics @ Lakers HD"),
            channel("nba-02", "NBA 02: Knicks @ Heat 4K"),
            channel("nba-03", "NBA 03: Boston Celtics vs Miami Heat 4K"),
        ]
        let result = rank(celticsLakers, channels, nil)
        report("NBA simultaneous games", result)
        check(ids(result) == ["nba-01"], "another game at the same time, even in 4K, is never offered")
        let other = rank(game(knicks, at: heat, id: "g2"), channels, nil)
        check(ids(other) == ["nba-02"], "each game gets its own channel")

        // Same nickname, other sport: NFL Giants vs MLB Giants.
        let nyg = team("Giants", "New York", "NYG", .nfl)
        let dal = team("Cowboys", "Dallas", "DAL", .nfl)
        let wrong = rank(game(dal, at: nyg, id: "g3"), [
            channel("mlb-04", "MLB 04: SF Giants @ Dallas Cowboys Stadium Tour 4K"),
            channel("mlb-05", "MLB 05: Giants vs Dodgers 4K"),
            channel("nfl-09", "NFL 09: Cowboys @ Giants FHD"),
        ], nil)
        check(ids(wrong) == ["nfl-09"], "a different league's Giants is rejected")
    }

    /// Sanitized fixtures based on independently listed current pro matchups. No provider IDs,
    /// channel labels, or raw account guide titles are retained in the test corpus.
    static func currentScheduleGuideSlates() {
        let flames = team("Flames", "Calgary", "CGY", .nhl)
        let flyers = team("Flyers", "Philadelphia", "PHI", .nhl)
        let hockey = game(flames, at: flyers, id: "schedule-nhl")
        let hockeyChannels = [
            channel("guide-good", "Regional Sports HD", guide: "guide-good", group: "Hockey"),
            channel("guide-wrong", "Sports Network HD", guide: "guide-wrong", group: "Hockey"),
            channel("guide-replay", "League Replay HD", guide: "guide-replay", group: "Hockey"),
            channel("guide-generic", "League Channel HD", guide: "guide-generic", group: "Hockey")
        ]
        let hockeyGuide = guide([
            ("guide-good", "NHL Hockey: Calgary Flames at Philadelphia Flyers"),
            ("guide-wrong", "NHL Hockey: Calgary Flames at Los Angeles Kings"),
            ("guide-replay", "NHL Hockey: Calgary Flames at Philadelphia Flyers (Replay)"),
            ("guide-generic", "NHL Tonight")
        ])
        let hockeyResult = rank(hockey, hockeyChannels, hockeyGuide)
        check(ids(hockeyResult) == ["guide-good"] && hockeyResult.autoPlayCandidates.map(\.channel.id) == ["guide-good"],
              "current NHL event title is offered while wrong-opponent, replay and generic guide rows remain excluded")

        let spurs = team("Spurs", "San Antonio", "SAS", .nba)
        let celtics = team("Celtics", "Boston", "BOS", .nba)
        let basketball = game(spurs, at: celtics, id: "schedule-nba")
        let basketballResult = rank(basketball,
                                    [channel("guide-nba", "National Sports HD", guide: "guide-nba", group: "Basketball")],
                                    guide([("guide-nba", "NBA: San Antonio Spurs vs Boston Celtics")]))
        check(ids(basketballResult) == ["guide-nba"] && basketballResult.autoPlayCandidates.count == 1,
              "current NBA full-name event title is recognized without relying on a provider channel label")
    }

    static func abbreviationsReplaysAndMissingGuide() {
        let game = game(broncos, at: chiefs)
        let channels = [
            channel("abbr-1", "NFL 01: DEN @ Chiefs"),
            channel("abbr-2", "NFL 02: DEN @ KC 4K"),
            channel("replay", "NFL 04: Broncos @ Chiefs (Replay) 4K"),
            channel("hl", "NFL 05: Broncos vs Chiefs Highlights 4K"),
            channel("pre", "NFL 06: Broncos @ Chiefs Pregame 4K"),
        ]
        let result = rank(game, channels, nil)
        report("NFL abbreviations, replays and no guide", result)
        check(ids(result) == ["abbr-1"], "one full name plus an abbreviation matches; two bare abbreviations, replays, highlights and pregame do not")
        check(result.matches.first?.isAutoPlayEligible == true, "\"DEN @ Chiefs\" under NFL is a confirmed match")
        // Replay listed in the guide on a dedicated slot.
        let epg = guide([("slot", "Broncos at Chiefs (Replay)")])
        check(ids(rank(game, [channel("slot", "ESPN+ 09 4K", guide: "slot")], epg)).isEmpty, "replay guide listings are rejected")
    }

    static func homeAwayRegionalAndInternational() {
        let mlb = game(royals, at: yankees, broadcast: "YES")
        let title = "MLB Baseball: Kansas City Royals at New York Yankees"
        let channels = [
            channel("yes", "YES Network HD", guide: "yes"),
            channel("fdsn-kc", "FanDuel Sports Kansas City HD", guide: "fdkc"),
            channel("mlb-05", "MLB 05: Royals @ Yankees (Home Feed) FHD"),
            channel("mlb-06", "MLB 06: Royals @ Yankees (Away Feed) FHD"),
        ]
        let result = rank(mlb, channels, guide([("yes", title), ("fdkc", title)]))
        report("MLB Royals at Yankees (home and away feeds)", result)
        let feeds = Dictionary(uniqueKeysWithValues: (result.matches + result.overflowMatches).compactMap { match in
            match.broadcast?.feed.map { (match.channel.id, $0) }
        })
        check(feeds["yes"] == nil && feeds["fdsn-kc"] == .away && feeds["mlb-05"] == .home && feeds["mlb-06"] == .away,
              "home and away feeds are identified where a name says so (YES names no team, so no guess)")
        check(Set(ids(result).prefix(2)) == ["mlb-05", "mlb-06"] && Set(ids(result).suffix(2)) == ["yes", "fdsn-kc"],
              "both dedicated feeds stay, ahead of the regional networks")

        let nhl = game(rangers, at: bruins, broadcast: "ABC")
        let nhlTitle = "NHL Hockey: New York Rangers at Boston Bruins"
        let regional = rank(nhl, [
            channel("wcvb", "US| ABC 5 Boston (WCVB) HD", guide: "wcvb"),
            channel("nesn", "NESN HD", guide: "nesn"),
            channel("abc-uhd", "USA | ABC UHD", guide: "abcuhd"),
        ], guide([("wcvb", nhlTitle), ("nesn", nhlTitle), ("abcuhd", nhlTitle)]))
        report("NHL Rangers at Bruins (ABC)", regional)
        check(ids(regional) == ["abc-uhd", "nesn", "wcvb"], "national 4K, regional sports network, then local affiliate")

        let soccer = game(chelsea, at: arsenal, broadcast: "USA Net/Peacock")
        let epl = "Premier League: Arsenal v Chelsea"
        let intl = rank(soccer, [
            channel("tele", "US| Telemundo 47 (WNJU)", guide: "wnju"),
            channel("sky", "UK| Sky Sports Main Event FHD", guide: "skyme"),
            channel("peacock", "US| Peacock Event 12", guide: "pk12"),
            channel("usa", "USA Network HD", guide: "usa"),
            channel("dazn", "DAZN 2 4K", guide: "dazn2"),
        ], guide([("wnju", "Futbol: Arsenal vs Chelsea"), ("skyme", epl), ("pk12", epl), ("usa", epl), ("dazn2", "Serie A: Inter v Milan")]))
        report("EPL Chelsea at Arsenal (international lineup)", intl)
        check(ids(intl) == ["peacock", "sky", "usa", "tele"],
              "dedicated event slot, then national networks by quality, then the local station; another match on DAZN is excluded")
    }

    static func qualityPreferences() {
        let game = game(broncos, at: chiefs)
        let channels = [
            channel("uhd", "NFL 01: Broncos @ Chiefs 4K"),
            channel("fhd", "NFL 02: Broncos @ Chiefs FHD"),
            channel("hd", "NFL 03: Broncos @ Chiefs 720p"),
            channel("plain", "NFL 04: Broncos @ Chiefs"),
        ]
        func order(_ preference: KyroSportsBroadcastPreference, health: KyroSportsStreamHealthSnapshot = .empty) -> [String] {
            ids(rank(game, channels, nil, .init(preference: preference, health: health)))
        }
        check(order(.bestAvailable) == ["uhd", "fhd", "hd", "plain"], "Best Available: 4K first")
        check(order(.prefer1080p) == ["fhd", "uhd", "hd", "plain"], "1080p Preferred: FHD first")
        check(order(.lowestBandwidth) == ["hd", "plain", "fhd", "uhd"], "Lowest Bandwidth: 720p first")
        var snapshot = KyroSportsStreamHealthSnapshot()
        snapshot.channels["hd"] = health { $0.recordSuccess(at: now.addingTimeInterval(-3_600), startup: 1.2, video: nil) }
        check(order(.mostReliable, health: snapshot).first == "hd", "Most Reliable: the stream that just played well")
        for preference in KyroSportsBroadcastPreference.allCases {
            let local = channel("local", "US| CBS 4 Denver (KCNC) 4K", guide: "kcnc")
            let mixed = rank(game, [local, channel("poss", "NFL 09: DEN @ KC 720p")] + channels.prefix(1), guide([("kcnc", "Broncos at Chiefs")]),
                             .init(preference: preference))
            check(mixed.matches.first?.isAutoPlayEligible == true, "\(preference.title) never puts weaker evidence first")
        }
        // Intelligent playback, cycle 1: equal quality is decided by this device's history.
        let twins = [channel("fhdA", "NFL 05: Broncos @ Chiefs FHD"), channel("fhdB", "NFL 06: Broncos @ Chiefs FHD"),
                     channel("fhdC", "NFL 07: Broncos @ Chiefs FHD")]
        func twinOrder(_ preference: KyroSportsBroadcastPreference, _ health: KyroSportsStreamHealthSnapshot) -> [String] {
            ids(rank(game, twins, nil, .init(preference: preference, health: health)))
        }
        check(twinOrder(.bestAvailable, .empty) == ["fhdA", "fhdB", "fhdC"], "no history: provider order (baseline)")
        var history = KyroSportsStreamHealthSnapshot()
        history.channels["fhdC"] = health { $0.recordSuccess(at: now.addingTimeInterval(-1_800), startup: 1.5, video: nil) }
        history.channels["fhdB"] = health { $0.recordSuccess(at: now.addingTimeInterval(-1_800), startup: 11, video: nil) }
        check(twinOrder(.bestAvailable, history) == ["fhdC", "fhdB", "fhdA"],
              "Best Available: a stream that played and starts fast leads streams of the same quality")
        check(twinOrder(.prefer1080p, history).first == "fhdC", "1080p Preferred uses the same history")
        history.channels["fhdB"] = health { $0.recordSuccess(at: now.addingTimeInterval(-1_800), startup: 1.2, video: nil) }
        history.channels["fhdC"]?.recordFailure(at: now.addingTimeInterval(-60), unavailableAtSource: false)
        check(twinOrder(.bestAvailable, history) == ["fhdB", "fhdC", "fhdA"],
              "a failure after the last success drops a stream below one that has not failed since")
        var slowKnown = KyroSportsStreamHealthSnapshot()
        slowKnown.channels["fhdA"] = health { $0.recordSuccess(at: now.addingTimeInterval(-1_800), startup: 3, video: nil) }
        check(twinOrder(.bestAvailable, slowKnown).first == "fhdA", "a recent success leads unknown streams")
        // History never outranks quality or evidence.
        var played720 = KyroSportsStreamHealthSnapshot()
        played720.channels["hd"] = health { $0.recordSuccess(at: now.addingTimeInterval(-600), startup: 0.8, video: nil) }
        check(order(.bestAvailable, health: played720) == ["uhd", "fhd", "hd", "plain"],
              "a fast 720p stream still follows 4K and FHD under Best Available")
        let defaults = UserDefaults(suiteName: "kyro.ranking.\(UUID())")!
        check(KyroSportsBroadcastPreference.load(from: defaults) == .bestAvailable, "Best Available is the default")
        KyroSportsBroadcastPreference.prefer1080p.save(to: defaults)
        check(KyroSportsBroadcastPreference.load(from: defaults) == .prefer1080p, "the preference persists")
        KyroSportsBroadcastPreference.bestAvailable.save(to: defaults)
        check(defaults.object(forKey: KyroSportsBroadcastPreference.defaultsKey) == nil, "the default is stored as absent")

        // Accuracy before quality: a confirmed 1080p match beats a possible 4K one.
        let accuracy = rank(game, [channel("conf", "NFL 10: Broncos @ Chiefs FHD"), channel("maybe", "Broncos Chiefs 4K", guide: "x")],
                            guide([("x", "Football: Broncos at Chiefs")], fetchedAt: now.addingTimeInterval(-3 * 24 * 3600)))
        check(accuracy.matches.first?.channel.id == "conf", "a confirmed 1080p broadcast outranks an uncertain 4K one")
    }

    static func reliabilityAndMislabeledQuality() {
        let game = game(broncos, at: chiefs)
        let channels = [channel("uhd", "NFL 01: Broncos @ Chiefs 4K"), channel("fhd", "NFL 02: Broncos @ Chiefs FHD"),
                        channel("uhd2", "NFL 03: Broncos @ Chiefs UHD")]
        var snapshot = KyroSportsStreamHealthSnapshot()
        snapshot.channels["uhd"] = health {
            $0.recordFailure(at: now.addingTimeInterval(-40 * 60), unavailableAtSource: false)
            $0.recordFailure(at: now.addingTimeInterval(-10 * 60), unavailableAtSource: false)
        }
        snapshot.channels["uhd2"] = health { $0.recordFailure(at: now.addingTimeInterval(-20 * 60), unavailableAtSource: true) }
        let failing = rank(game, channels, nil, .init(health: snapshot))
        report("NFL with a repeatedly failing 4K feed", failing)
        check(ids(failing) == ["fhd", "uhd", "uhd2"], "a reliable FHD feed outranks failing and off-air 4K feeds")
        check(failing.matches.first { $0.channel.id == "uhd" }?.broadcast?.isFailing == true, "failing streams are marked")

        let later = KyroSportsStreamMatcher.matchSynchronously(
            request: .init(game: game, now: now.addingTimeInterval(7 * 3600), ranking: .init(health: snapshot)),
            channels: channels, guide: nil)
        check(ids(later).first == "uhd", "an outage stops counting after a few hours")

        var recovered = snapshot
        recovered.channels["uhd"]?.recordSuccess(at: now.addingTimeInterval(-60), startup: 2, video: nil)
        // Cycle 3 (owner-approved): one success clears "failing", but a 4K feed that failed twice
        // within the hour stays one quality step down until a second clean start.
        let once = rank(game, channels, nil, .init(health: recovered))
        check(once.matches.first { $0.channel.id == "uhd" }?.broadcast?.isFailing == false
              && ids(once) == ["fhd", "uhd", "uhd2"], "one success clears failing; still unstable: \(ids(once))")
        recovered.channels["uhd"]?.recordSuccess(at: now.addingTimeInterval(-30), startup: 2, video: nil)
        check(ids(rank(game, channels, nil, .init(health: recovered))).first == "uhd", "a second clean start restores it")

        // A "4K" channel the player measured at 1080 lines is a 1080p channel.
        var measured = KyroSportsStreamHealthSnapshot()
        measured.channels["uhd"] = health { $0.recordSuccess(at: now.addingTimeInterval(-86_400), startup: 3,
                                                                 video: .init(height: 1080, frameRate: 59.94, dynamicRange: nil)) }
        let relabeled = rank(game, channels, nil, .init(health: measured))
        check(ids(relabeled) == ["uhd2", "uhd", "fhd"], "a mislabeled 4K stream ranks as 1080p, measured before listed")
        let label = relabeled.matches.first { $0.channel.id == "uhd" }?.broadcast?.qualityLabel
        check(label == "1080p 60 fps · measured", "measured quality is labeled as measured: \(label ?? "nil")")
        check(relabeled.matches.first?.broadcast?.qualityLabel == "4K · listed", "listed quality says so")
    }

    static func duplicatesAndRememberedPicks() {
        let game = game(broncos, at: chiefs, broadcast: "CBS")
        let shared = "https://iptv.example.invalid/live/same.ts"
        let channels = [
            channel("a", "NFL 01: Broncos @ Chiefs FHD", url: shared),
            channel("b", "NFL 01: Broncos @ Chiefs FHD", group: "NFL Backup", url: shared),
            channel("c", "NFL 02: Broncos @ Chiefs FHD Alt"),
            channel("kcnc", "US| CBS 4 Denver (KCNC)", guide: "kcnc"),
        ]
        let epg = guide([("kcnc", "Broncos at Chiefs")])
        let result = rank(game, channels, epg)
        check(ids(result) == ["a", "c", "kcnc"], "the same stream listed twice appears once; an alternate feed stays")

        var picks = KyroSportsStreamHealthSnapshot()
        picks.picks[game.id.description] = "kcnc"
        picks.channels["kcnc"] = health { $0.recordSuccess(at: now.addingTimeInterval(-600), startup: nil, video: nil) }
        let remembered = rank(game, channels, epg, .init(health: picks))
        check(ids(remembered).first == "kcnc" && remembered.matches.first?.broadcast?.isRememberedPick == true,
              "the stream the viewer picked and watched for this event comes first")
        let otherGame = rank(KyroSportsGame(id: KyroGameID(provider: "espn", league: .nfl, rawID: "other"), league: .nfl,
                                            startTime: now, status: .live, home: KyroGameTeam(team: chiefs),
                                            away: KyroGameTeam(team: broncos)), channels, epg, .init(health: picks))
        check(ids(otherGame).first == "a", "a pick applies to its own event only")
    }

    static func rowLabels() {
        let game = game(broncos, at: chiefs)
        let result = rank(game, [channel("uhd", "NFL 01: Broncos @ Chiefs 4K HDR10 (Home Feed)")], nil)
        let row = KyroSportsStreamRowModel(match: result.matches[0], status: .untested, isCurrent: false)
        check(row.recommendation == "Recommended", "a confirmed best match is recommended")
        check(row.broadcastDetail == "Game feed · 4K HDR10 · listed · Home feed", "detail: \(row.broadcastDetail ?? "nil")")

        let possible = rank(game, [channel("p", "NFL 05: DEN @ Chiefs 4K", group: "Movies")], nil)
        if let match = possible.matches.first {
            let row = KyroSportsStreamRowModel(match: match, status: .untested, isCurrent: false)
            check(match.isAutoPlayEligible || row.recommendation == "Best possible match",
                  "an uncertain match is never called recommended")
        }
        let stale = rank(game, [channel("s", "Broncos Chiefs", guide: "s")],
                         guide([("s", "Football: Broncos at Chiefs")], fetchedAt: now.addingTimeInterval(-3 * 24 * 3600)))
        if let match = stale.matches.first {
            let row = KyroSportsStreamRowModel(match: match, status: .untested, isCurrent: false)
            check(row.recommendation == "Best possible match" && row.status == .possibleMatch,
                  "an uncertain match is labeled possible, not recommended")
        }
    }

    // MARK: Telemetry

    static func coordinatorRecordsPassiveHistory() {
        let defaults = UserDefaults(suiteName: "kyro.health.\(UUID())")!
        var clock = now
        let store = KyroSportsStreamHealthStore(defaults: defaults, now: { clock })
        let scheduler = RankingScheduler()
        let driver = RankingDriver()
        let coordinator = KyroSportsPlaybackCoordinator(scheduler: scheduler)
        coordinator.driver = driver
        coordinator.health = store
        let game = game(broncos, at: chiefs)
        let result = rank(game, [channel("a", "NFL 01: Broncos @ Chiefs 4K"), channel("b", "NFL 02: Broncos @ Chiefs FHD")], nil)
        driver.failing = ["a"]
        let token = coordinator.beginSearching(game)
        coordinator.start(result, for: game, token: token, allowsAutomaticPlayback: true)
        scheduler.advance(2)
        driver.state = .playing
        coordinator.sessionDidChange()
        check(driver.starts == ["a", "b"] && driver.maximumSessions == 1, "automatic playback still tries one stream at a time")
        let snapshot = store.snapshot()
        #if KYRO_SPORTS_SOURCE_404
        // Branches with Build 162's not-found handling also record the provider's 404.
        check(snapshot.channels["a"]?.failures.count == 1 && snapshot.channels["a"]?.unavailable.count == 1,
              "the refused stream is recorded as off the air")
        #else
        check(snapshot.channels["a"]?.failures.count == 1, "the refused stream is recorded as a failure")
        #endif
        check(snapshot.channels["b"]?.successes.count == 1 && snapshot.channels["b"]?.medianStartupMilliseconds == 2_000
              && snapshot.channels["b"]?.measured(at: now)?.height == 1080, "the stream that played, its startup time and measured height")
        check(snapshot.picks.isEmpty, "automatic playback is not a viewer's pick")
        let reloaded = KyroSportsStreamHealthStore(defaults: defaults, now: { clock }).snapshot()
        check(reloaded == snapshot, "history survives a relaunch")

        // A stream the viewer switches to in Other Streams and watches is remembered for the event.
        guard let other = coordinator.context?.match(for: "a") else { return check(false, "context keeps alternatives") }
        driver.failing = []
        driver.state = .connecting
        _ = coordinator.switchTo(other)
        driver.state = .playing
        coordinator.sessionDidChange()
        coordinator.sessionDidChange()
        check(store.snapshot().picks[game.id.description] == "a", "a picked stream that plays is remembered")
        check(store.snapshot().channels["a"]?.successes.count == 1, "one success per playback, not per state change")
        clock = now.addingTimeInterval(KyroSportsStreamHealthStore.pickMemory + 1)
        check(store.snapshot().picks.isEmpty, "picks are forgotten after a day")
        check(driver.starts.count == 2, "recording history starts no stream")

        // Cycle 2: a stream that was playing and runs dry is a stall. A repeated buffering report
        // counts once, and nothing is recorded once the player has closed.
        clock = now
        driver.state = .buffering
        coordinator.sessionDidChange()
        driver.state = .playing
        coordinator.sessionDidChange()
        driver.state = .buffering
        coordinator.sessionDidChange()
        coordinator.sessionDidChange()
        check(store.snapshot().channels["a"]?.stalls?.count == 2, "two playing → buffering changes, two stalls")
        check(store.snapshot().channels["a"]?.reliability(at: clock) == 2, "repeated stalls lower a stream's reliability")
        check(store.snapshot().channels["b"]?.stalls == nil, "another stream's history is untouched")
        check(driver.starts.count == 2, "recording a stall starts no stream and probes nothing")
        coordinator.playerClosed()
        driver.state = .buffering
        coordinator.sessionDidChange()
        check(store.snapshot().channels["a"]?.stalls?.count == 2, "nothing is recorded after the player closes")

        // History saved before stalls were recorded still loads (a missing key must not drop it).
        let legacy = UserDefaults(suiteName: "kyro.health.legacy.\(UUID())")!
        let old = #"{"channels":{"x":{"successes":[786000000],"failures":[],"unavailable":[],"startupMilliseconds":[1500],"updated":786000000}},"picks":{}}"#
        legacy.set(Data(old.utf8), forKey: KyroSportsStreamHealthStore.defaultsKey)
        let migrated = KyroSportsStreamHealthStore(defaults: legacy).snapshot()
        check(migrated.channels["x"]?.medianStartupMilliseconds == 1_500 && migrated.channels["x"]?.stalls == nil,
              "history saved before stalls existed decodes intact")
    }
}

private extension String {
    /// FNV-1a, stable across processes, for comparing branch outputs.
    var hashValueStable: String {
        var hash: UInt64 = 0xcbf29ce484222325
        for byte in utf8 { hash = (hash ^ UInt64(byte)) &* 0x100000001b3 }
        return String(hash, radix: 16)
    }
}

@MainActor
private final class RankingScheduler: LiveTVScheduling {
    private(set) var now: Double = 0
    private var timers: [(id: Int, due: Double, action: @MainActor @Sendable () -> Void)] = []
    private var nextID = 0

    func schedule(after seconds: Double, _ action: @escaping @MainActor @Sendable () -> Void) -> LiveTVTimerHandle {
        nextID += 1
        let id = nextID
        timers.append((id, now + seconds, action))
        return LiveTVTimerHandle { [weak self] in self?.timers.removeAll { $0.id == id } }
    }

    func advance(_ seconds: Double) {
        now += seconds
        while let index = timers.indices.filter({ timers[$0].due <= now }).min(by: { timers[$0].due < timers[$1].due }) {
            timers.remove(at: index).action()
        }
    }
}

@MainActor
private final class RankingDriver: KyroSportsPlaybackDriving {
    var sportsAssociationRevision: KyroSportsLiveNowRevision?
    var state: LiveTVPlaybackState = .stopped
    var channelID: String?
    var failing: Set<String> = []
    private(set) var starts: [String] = []
    private(set) var maximumSessions = 0
    var sportsPlaybackState: LiveTVPlaybackState { state }
    var sportsPlaybackChannelID: String? { channelID }
    var sportsPlaybackFailureIsTerminal: Bool { false }
    var sportsPlaybackFailureIsUnavailableAtSource: Bool { state == .failed }
    var sportsPlaybackVideoFacts: KyroSportsVideoFacts? {
        state == .playing ? .init(height: 1080, frameRate: 59.94, dynamicRange: nil) : nil
    }
    func sportsResolve(_ channel: LiveTVChannel) -> LiveTVChannel? { channel }
    func sportsStartPlayback(_ channel: LiveTVChannel) {
        starts.append(channel.id)
        channelID = channel.id
        maximumSessions = max(maximumSessions, 1)
        state = failing.contains(channel.id) ? .failed : .connecting
    }
    func sportsPresentPlayer(_ channel: LiveTVChannel) {}
    func sportsRetunePresentedPlayer(_ channel: LiveTVChannel) -> Bool {
        channelID = channel.id
        return true
    }
    func sportsStopPlayback() { state = .stopped }
}
#endif
