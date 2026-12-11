#if KYRO_CHANNEL_RELEVANCE_HOST_TESTS
import Foundation

/// Live TV channel search ordering. Run with scripts/run-channel-relevance-host-checks.sh.
@main
enum LiveTVChannelRelevanceHostChecks {
    typealias C = LiveTVChannelRelevance.Candidate

    static var checks = 0
    static func check(_ condition: Bool, _ message: String) {
        checks += 1
        if !condition { fatalError("FAILED: \(message)") }
    }

    static func names(_ list: [C]) -> [String] { list.map(\.name) }

    /// A provider that lists 120 ESPN+ event feeds before its linear channels, as the reported lineup does.
    static func espnFlood() -> [C] {
        var list: [C] = []
        func add(_ name: String, _ category: String, favorite: Bool = false,
                 schedule: LiveTVChannelRelevance.Schedule = .unknown) {
            list.append(C(id: "p:\(list.count)", name: name, category: category, ordinal: list.count,
                          isFavorite: favorite, schedule: schedule))
        }
        for n in 1...120 {
            let schedule: LiveTVChannelRelevance.Schedule = n == 87 ? .airing : (n == 90 ? .upcoming : (n.isMultiple(of: 3) ? .finished : .unknown))
            add(n.isMultiple(of: 2) ? "ESPN+ \(String(format: "%02d", n))" : "ESPN+ \(n): NCAAF Team \(n) vs Team \(n + 1)",
                "US| ESPN+ EVENTS", schedule: schedule)
        }
        add("US: ESPN College Extra 3", "US Sports")
        add("US: ESPN SD", "US Sports")
        add("US: ESPN FHD", "US Sports")
        add("US: ESPN HD", "US Sports")
        add("US: ESPN2 HD", "US Sports")
        add("US: ESPNU", "US Sports")
        add("US: ESPNews", "US Sports")
        add("ESPN Deportes", "Latino")
        add("US: ESPN+", "US Sports")
        add("Fox Sports 1", "US Sports")
        add("NBA TV", "US Sports")
        add("Sports Center Replay", "ESPN shows")
        return list
    }

    static func main() {
        let flood = espnFlood()
        let asciiBoundaries = (UInt8(0)...127).flatMap { byte in
            [String(decoding: [byte], as: UTF8.self), String(decoding: [65, byte, 90], as: UTF8.self)]
        }
        let mixedUnicode = ["Montréal", "ÉSPN+", "ＮＢＡ １", "L’été", "a\u{301}+b", "i\u{307}", "📺 Sports", "ß ＵＳ: A&B"]
        for input in asciiBoundaries + mixedUnicode + names(flood) {
            let reference = input.folding(options: [.caseInsensitive, .diacriticInsensitive],
                                          locale: Locale(identifier: "en_US_POSIX"))
                .replacingOccurrences(of: "+", with: " plus ")
                .replacingOccurrences(of: "&", with: " and ")
                .replacingOccurrences(of: "'", with: "")
                .replacingOccurrences(of: "\u{2019}", with: "")
                .split { !$0.isLetter && !$0.isNumber }.map(String.init)
            check(LiveTVChannelRelevance.tokens(input) == reference,
                  "token parity for \(input.debugDescription)")
        }

        // ESPN: the linear network first (higher quality first), then its family, then
        // other ESPN-named channels, then event feeds, then category-only matches.
        let espnMatches = flood.filter {
            LiveTVChannelRelevance.tokens($0.name).contains { $0.hasPrefix("espn") }
                || LiveTVChannelRelevance.tokens($0.category).contains { $0.hasPrefix("espn") }
        }
        let espn = names(LiveTVChannelRelevance.ranked(espnMatches, query: "ESPN"))
        check(Array(espn.prefix(3)) == ["US: ESPN FHD", "US: ESPN HD", "US: ESPN SD"], "network first by quality: \(espn.prefix(3))")
        check(Set(espn[3..<7]) == ["US: ESPN2 HD", "US: ESPNU", "US: ESPNews", "ESPN Deportes"], "family next: \(espn[3..<7])")
        let firstEvent = espn.firstIndex { $0.hasPrefix("ESPN+") }!
        check(firstEvent >= 7, "no event feed above linear channels")
        check(espn.firstIndex(of: "US: ESPN College Extra 3")! < firstEvent, "other ESPN channels before feeds")
        check(espn.firstIndex(of: "US: ESPN+")! > espn.firstIndex(of: "ESPN Deportes")!, "ESPN+ service after linear family")
        check(espn[firstEvent] == "ESPN+ 87: NCAAF Team 87 vs Team 88", "airing feed leads the feeds: \(espn[firstEvent])")
        check(espn[firstEvent + 1] == "ESPN+ 90", "then upcoming")
        let finishedPositions = espn.enumerated().filter { $0.element.hasPrefix("ESPN+ ") && Int($0.element.dropFirst(6).prefix { $0.isNumber })!.isMultiple(of: 3) && !["ESPN+ 87: NCAAF Team 87 vs Team 88", "ESPN+ 90"].contains($0.element) }.map(\.offset)
        let unknownPositions = espn.enumerated().filter { $0.element.hasPrefix("ESPN+ ") && !Int($0.element.dropFirst(6).prefix { $0.isNumber })!.isMultiple(of: 3) && !["ESPN+ 87: NCAAF Team 87 vs Team 88", "ESPN+ 90"].contains($0.element) }.map(\.offset)
        check(unknownPositions.max()! < finishedPositions.min()!, "unknown schedule ranks above guide-finished feeds")
        check(espn.last == "Sports Center Replay", "category-only last")
        check(espn.count == espnMatches.count, "ranking never drops a match")

        // Top results a 200-row page or a 20-row preview would show.
        check(Array(espn.prefix(7)).allSatisfy { !$0.hasPrefix("ESPN+") }, "top results are linear ESPN")

        // ESPN2: its own channel first.
        let espn2 = names(LiveTVChannelRelevance.ranked(espnMatches, query: "espn2"))
        check(espn2.first == "US: ESPN2 HD", "ESPN2 exact: \(espn2.first ?? "")")

        // Explicit ESPN+ queries keep the feeds first, airing ones leading.
        let plus = names(LiveTVChannelRelevance.ranked(espnMatches, query: "ESPN+"))
        check(plus.first == "ESPN+ 87: NCAAF Team 87 vs Team 88", "ESPN+ airing first: \(plus.first ?? "")")
        check(plus.firstIndex(of: "US: ESPN HD")! > plus.lastIndex { $0.hasPrefix("ESPN+") }!, "ESPN+ query puts linear ESPN after feeds")

        // Favorites break ties inside a tier, not across tiers.
        var favored = espnMatches
        if let i = favored.firstIndex(where: { $0.name == "US: ESPN SD" }) {
            let c = favored[i]
            favored[i] = C(id: c.id, name: c.name, category: c.category, ordinal: c.ordinal, isFavorite: true)
        }
        if let i = favored.firstIndex(where: { $0.name == "ESPN+ 02" }) {
            let c = favored[i]
            favored[i] = C(id: c.id, name: c.name, category: c.category, ordinal: c.ordinal, isFavorite: true)
        }
        let fav = names(LiveTVChannelRelevance.ranked(favored, query: "espn"))
        check(fav.first == "US: ESPN SD", "favorite first among the network's channels")
        check(fav.firstIndex(of: "ESPN+ 02")! > fav.firstIndex(of: "ESPN Deportes")!, "favorite feed stays below linear family")

        // Other networks and provider prefixes.
        let mixed: [C] = [
            "UK: Sky Sports Main Event HD", "[UK] Sky Sports F1", "Sky News", "|US| CNN HD", "CNN International",
            "US - FOX News", "FOX Sports 1", "US: FOX 5 New York", "NBC", "US: NBC Sports Chicago", "Peacock 12: Premier League",
            "CBS", "CBS Sports Network", "Paramount+ 03: UEFA",
        ].enumerated().map { C(id: "m:\($0.offset)", name: $0.element, category: "Mixed", ordinal: $0.offset) }
        check(names(LiveTVChannelRelevance.ranked(mixed.filter { $0.name.lowercased().contains("cnn") }, query: "cnn")).first == "|US| CNN HD", "prefix stripped")
        let nbc = names(LiveTVChannelRelevance.ranked(mixed.filter { $0.name.lowercased().contains("nbc") }, query: "NBC"))
        check(nbc == ["NBC", "US: NBC Sports Chicago"], "NBC: \(nbc)")
        let cbs = names(LiveTVChannelRelevance.ranked(mixed.filter { $0.name.lowercased().contains("cbs") }, query: "cbs"))
        check(cbs == ["CBS", "CBS Sports Network"], "CBS: \(cbs)")
        let sky = names(LiveTVChannelRelevance.ranked(mixed.filter { $0.name.lowercased().contains("sky sports") }, query: "sky sports"))
        check(sky.first == "[UK] Sky Sports F1", "Sky Sports family before the event-named channel: \(sky)")
        let fox = names(LiveTVChannelRelevance.ranked(mixed.filter { $0.name.lowercased().contains("fox") }, query: "fox"))
        check(fox.last == "US: FOX 5 New York" || fox.count == 3, "fox ranks all: \(fox)")
        check(LiveTVChannelRelevance.stripProviderPrefix("ESPN2: College Game") == "ESPN2: College Game", "network colon is not a prefix")
        check(LiveTVChannelRelevance.shape(of: "ESPN | HD").isEventFeed == false, "quality after a bar is not an event")
        check(LiveTVChannelRelevance.shape(of: "ESPN+ 07").isEventFeed, "numbered plus feed is an event")
        check(LiveTVChannelRelevance.ranked(mixed, query: "  ").map(\.id) == mixed.map(\.id), "blank query keeps catalog order")

        // Typeahead and diacritics.
        let typed = names(LiveTVChannelRelevance.ranked(espnMatches, query: "esp"))
        check(!typed.first!.hasPrefix("ESPN+"), "partial query still prefers linear: \(typed.first!)")
        let accents: [C] = [C(id: "a", name: "Télé-Québec", category: "CA", ordinal: 0),
                            C(id: "b", name: "TVA Sports", category: "CA", ordinal: 1)]
        check(LiveTVChannelRelevance.ranked(accents, query: "tele quebec").first?.id == "a", "diacritics fold")

        // Latency: a 100,000-channel catalog with 6,000 matches.
        var big: [C] = []
        big.reserveCapacity(6_000)
        for n in 0..<6_000 {
            let name = n % 50 == 0 ? "US: ESPN \(n % 3 == 0 ? "HD" : "SD")" : "ESPN+ \(n): Event \(n) vs \(n + 1)"
            big.append(C(id: "b:\(n)", name: name, category: n % 50 == 0 ? "US" : "US| ESPN+ EVENTS", ordinal: n * 16))
        }
        let start = Date()
        let rankedBig = LiveTVChannelRelevance.ranked(big, query: "espn")
        let elapsed = Date().timeIntervalSince(start)
        check(rankedBig.prefix(120).allSatisfy { $0.name.hasPrefix("US: ESPN") }, "large flood: linear first")
        print(String(format: "Ranked 6,000 matches in %.0f ms", elapsed * 1000))
        check(elapsed < 1.5, "6,000 matches rank in under 1.5 s on the Mac (\(elapsed))")

        // A broad query ("us") over a large catalog: 40,000 matches.
        let broad = (0..<40_000).map { n in
            C(id: "u:\(n)", name: n.isMultiple(of: 4) ? "US: Channel \(n) HD" : "USA | Network \(n): Live \(n) vs \(n + 1)",
              category: "US \(n % 40)", ordinal: n)
        }
        let broadStart = Date()
        _ = LiveTVChannelRelevance.ranked(broad, query: "us")
        let broadElapsed = Date().timeIntervalSince(broadStart)
        print(String(format: "Ranked 40,000 matches in %.0f ms", broadElapsed * 1000))
        check(broadElapsed < 3, "40,000 matches rank in under 3 s on the Mac (\(broadElapsed))")

        print("LiveTVChannelRelevance host checks passed: \(checks)")
    }
}
#endif
