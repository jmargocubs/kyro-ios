#if KYRO_CHANNEL_RANKING_STORE_TESTS
import Foundation

/// The ranked channel search against the real SQLite catalog: candidates match `count`, pages
/// read the ranked order without gaps or repeats, filters still apply, and timing on a
/// 100,000-channel catalog with an ESPN+ flood. Run with scripts/run-channel-relevance-host-checks.sh.
@main
enum LiveTVChannelSearchRankingStoreChecks {
    static let provider = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
    static var checks = 0

    static func check(_ condition: Bool, _ message: String) {
        checks += 1
        if !condition { fatalError("FAILED: \(message)") }
    }

    static func channel(_ n: Int, _ name: String, _ category: String) -> LiveTVChannel {
        LiveTVChannel(id: "\(provider.uuidString):\(n)", guideID: nil, name: name,
                      streamURL: URL(string: "http://iptv.example/live/u/p/\(n).ts")!, logoURL: nil,
                      category: category, streamID: n)
    }

    static func main() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("kyro-rank-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try LiveTVChannelCatalogStore(directory: directory)
        var channels: [LiveTVChannel] = []
        var n = 0
        func add(_ name: String, _ category: String) { channels.append(channel(n, name, category)); n += 1 }
        // The provider lists its ESPN+ event feeds first, as in the reported lineup.
        for feed in 1...300 { add(feed.isMultiple(of: 2) ? "ESPN+ \(feed)" : "ESPN+ \(feed): Event \(feed) vs \(feed + 1)", "US| ESPN+ EVENTS") }
        for filler in 0..<99_600 { add("US: Channel \(filler) FHD", "US| Cat \(filler % 40)") }
        for name in ["US: ESPN FHD", "US: ESPN HD", "US: ESPN2 HD", "US: ESPNU", "US: ESPNews", "ESPN Deportes", "US: ESPN College Extra 1"] {
            add(name, "US| Sports")
        }
        _ = try await LiveTVChannelCatalogImporter.replace(channels, providerID: provider, in: store)

        // Candidates equal the count the list shows, so every result stays reachable.
        let started = Date()
        let rows = try await store.searchCandidates(providerID: provider, query: "ESPN",
                                                    limit: LiveTVChannelRelevance.maximumRankedMatches + 1).unwrap()
        let fetched = Date().timeIntervalSince(started)
        let count = await store.count(providerID: provider, query: "ESPN", category: nil, favoritesOnly: false)
        check(rows.count == count && count == 307, "candidates \(rows.count) = count \(count)")

        let rankStart = Date()
        let candidates = rows.map { LiveTVChannelRelevance.Candidate(id: $0.id, name: $0.name, category: $0.category,
                                                                     ordinal: $0.ordinal, guideID: $0.guideID) }
        let ids = LiveTVChannelRelevance.ranked(candidates, query: "ESPN").map(\.id)
        let ranked = Date().timeIntervalSince(rankStart)
        print(String(format: "  100,000 channels: ESPN candidates %.1f ms, ranking %.1f ms", fetched * 1000, ranked * 1000))
        check(fetched + ranked < 0.5, "first ranked page work stays under 0.5 s on the Mac")

        // Pages of 200 read the ranked order with nothing lost or repeated.
        var paged: [LiveTVChannel] = []
        var offset = 0
        while offset < ids.count {
            let page = await store.channels(providerID: provider, ids: Array(ids[offset..<min(offset + 200, ids.count)]), limit: 200)
            paged += page
            offset += 200
        }
        check(paged.map(\.id) == ids, "pages follow the ranked IDs")
        check(Set(paged.map(\.id)).count == count, "no gaps or repeats across pages")
        check(Array(paged.prefix(2).map(\.name)) == ["US: ESPN FHD", "US: ESPN HD"], "top results: \(paged.prefix(3).map(\.name))")
        check(paged.prefix(7).allSatisfy { !$0.name.hasPrefix("ESPN+") }, "no feed in the top seven")

        // Filters still apply before ranking.
        let sports = try await store.searchCandidates(providerID: provider, query: "ESPN", category: "US| Sports", limit: 100).unwrap()
        check(sports.count == 7, "category filter kept: \(sports.count)")
        let none = await store.searchCandidates(providerID: provider, query: "  ", limit: 10)
        check(none == nil, "blank query is not a ranked search")

        // An explicit ESPN+ search keeps its feeds first.
        let plusRows = try await store.searchCandidates(providerID: provider, query: "ESPN+", limit: 20_000).unwrap()
        let plus = LiveTVChannelRelevance.ranked(plusRows.map {
            LiveTVChannelRelevance.Candidate(id: $0.id, name: $0.name, category: $0.category, ordinal: $0.ordinal)
        }, query: "ESPN+")
        check(plus.first?.name.hasPrefix("ESPN+") == true, "ESPN+ query: feeds first")

        print("Channel search ranking store checks passed: \(checks)")
    }
}

private struct MissingValue: Error {}
private extension Optional {
    func unwrap() throws -> Wrapped {
        guard let self else { throw MissingValue() }
        return self
    }
}
#endif
