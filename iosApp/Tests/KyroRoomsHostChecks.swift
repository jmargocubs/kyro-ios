#if KYRO_ROOMS_HOST_TESTS
import Foundation

/// The Rooms layout: which sections a room shows, what it remembers, hidden features, saved data,
/// the grouped sidebar, the Home it arranges, and its backup entry. Source contracts pin the wiring
/// that needs the app to run.
@main @MainActor
enum KyroRoomsHostChecks {
    private static var count = 0
    private static func check(_ valid: Bool, _ message: String) {
        precondition(valid, message)
        count += 1
    }

    static func main() async throws {
        rooms()
        savedPreferences()
        store()
        sidebar()
        home()
        backup()
        search()
        try contracts()
        try await sportsRequests()
        print("Rooms: \(count) checks passed.")
    }

    private actor Scoreboards: ESPNTransport {
        var statuses: [Int]
        private(set) var dates: [String?] = []

        init(_ statuses: [Int]) { self.statuses = statuses }

        func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
            let url = request.url!
            let day = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first { $0.name == "dates" }?.value
            dates.append(day)
            let status = statuses.isEmpty ? 200 : statuses.removeFirst()
            return (Data(#"{"events":[]}"#.utf8),
                HTTPURLResponse(url: url, statusCode: status, httpVersion: nil,
                    headerFields: status == 429 ? ["Retry-After": "0"] : nil)!)
        }
    }

    private static func sportsRequests() async throws {
        let transport = Scoreboards([429, 200, 500, 500])
        let client = ESPNAPIClient(transport: transport)
        let fresh = try await client.fetchScoreboard(league: .nba, dates: "20261205", policy: .today)
        let firstDates = await transport.dates
        check(fresh.refreshError == nil && firstDates == ["20261205", "20261205"], "one bounded retry after 429")
        let stale = try await client.fetchScoreboard(league: .nba, dates: "20261205", policy: .today, ignoreFreshness: true)
        check(stale.refreshError == .httpStatus(500), "stale scoreboard retains the exact failure")
        do {
            _ = try await client.fetchScoreboard(league: .nba, dates: "20261203", policy: .today)
            check(false, "a different date cannot inherit the cached scoreboard")
        } catch let error as KyroSportsDataError {
            check(error == .httpStatus(500), "uncached failures stay visible")
        }

        let fbs = Scoreboards([])
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Chicago")!
        let day = calendar.date(from: DateComponents(year: 2026, month: 12, day: 5))!
        let provider = ESPNSportsProvider(client: ESPNAPIClient(transport: fbs), calendar: calendar)
        _ = try await provider.fetchLeagueDay(league: .collegeFootball, date: day,
                                               now: day.addingTimeInterval(-48 * 3600), force: false)
        let fbsDates = await fbs.dates
        check(Set(fbsDates.compactMap { $0 }) == ["20261205", "20261206"] && fbsDates.count == 2,
              "selected Central day queries both overlapping Eastern days, never undated FBS")

        let partial = Scoreboards([200, 500, 200])
        let store = KyroSportsHubStore(espnClient: ESPNAPIClient(transport: partial), calendar: calendar,
                                       now: { day.addingTimeInterval(-48 * 3600) })
        store.selectCategory(.nba)
        store.selectDay(day)
        await store.loadIfNeeded()
        check(store.scheduleCoverage != .empty, "a partial day cannot claim there are no games")
        await store.loadIfNeeded()
        let retried = await partial.dates
        check(store.scheduleCoverage == .empty && retried.count == 3,
              "unknown day retries the missing scoreboard and reuses the successful cache")
    }

    private static func rooms() {
        check(KyroRoom.allCases.map(\.title) == ["Home", "Watch", "Live", "Listen"], "four rooms, in order")
        check(Set(KyroRoom.allSections).count == KyroRoom.allSections.count, "a destination belongs to one room")
        check(Set(KyroGlobalDestination.allCases).subtracting(KyroRoom.allSections) == [.favorites],
              "every destination has a room; Favorites opens as a page")

        var preferences = KyroRoomsPreferences()
        check(preferences.layout == .standard, "nobody is moved to Rooms")
        check(preferences.section(for: .live, current: .home) == .liveTV, "a room opens on its first section")
        preferences.remember(.sports)
        check(preferences.section(for: .live, current: .home) == .sports, "then on the one used last")
        check(preferences.section(for: .live, current: .liveTV) == .liveTV, "and stays put while it is on screen")

        preferences.setHidden(.sports, true)
        check(preferences.section(for: .live, current: .home) == .liveTV, "a hidden section is never opened by its room")
        check(preferences.sections(of: .live, current: .sports) == [.liveTV, .sports],
              "a link to a hidden feature still has a place to land")
        preferences.setHidden(.liveTV, true)
        check(preferences.rooms(current: .home) == [.home, .watch, .listen], "a room with nothing to show leaves the tab bar")
        check(preferences.rooms(current: .sports).contains(.live), "unless one of its pages is open")
        preferences.setHidden(.home, true)
        check(!preferences.isHidden(.home), "Home cannot be hidden")
        for section in KyroRoom.optionalSections { preferences.setHidden(section, true) }
        check(preferences.rooms(current: .home) == [.home], "Home is left when everything else is hidden")
        preferences.showEverything()
        check(preferences.rooms(current: .home) == KyroRoom.allCases, "one action brings everything back")
        check(preferences.section(for: .live, current: .home) == .sports, "hiding forgets nothing")
    }

    private static func savedPreferences() {
        var preferences = KyroRoomsPreferences(layout: .rooms, hidden: [.radio])
        preferences.remember(.series)
        let data = try! JSONEncoder().encode(preferences)
        check(try! JSONDecoder().decode(KyroRoomsPreferences.self, from: data) == preferences, "preferences survive a relaunch")
        let newer = Data(#"{"layout":"carousel","hidden":["radio","vr",  "home"],"lastSections":{"live":"sports","x":"y"}}"#.utf8)
        let decoded = try! JSONDecoder().decode(KyroRoomsPreferences.self, from: newer)
        check(decoded.layout == .standard && decoded.isHidden(.radio) && !decoded.isHidden(.home),
              "values from a later build are skipped")
        check(decoded.section(for: .live, current: .home) == .sports, "the ones it knows are kept")
        check((try? JSONDecoder().decode(KyroRoomsPreferences.self, from: Data("{}".utf8))) == KyroRoomsPreferences(),
              "empty data is the default")
    }

    private static func defaults() -> UserDefaults {
        let name = "kyro.rooms.checks.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private static func store() {
        let defaults = defaults()
        let navigation = KyroGlobalNavigationStore(defaults: defaults)
        let standardTabs = navigation.tabDestinations
        let store = KyroRoomsStore(defaults: defaults, navigation: navigation, isSupported: true)
        check(!store.isActive && navigation.tabDestinations == standardTabs, "Standard is unchanged until the user picks Rooms")
        check(store.shows(.sports), "Standard hides nothing")

        store.preferences.layout = .rooms
        check(store.isActive && Set(navigation.tabDestinations) == Set(KyroRoom.allSections),
              "every section opens as a tab, so links and widgets keep working")
        check(navigation.selectedDestination == .home, "changing the layout returns to Home")
        navigation.selectedDestination = .sports
        check(store.currentRoom == .live, "the room follows the page")
        navigation.selectedDestination = .home
        check(store.preferences.section(for: .live, current: .home) == .sports, "a room reopens where it was left")
        var redraws = 0
        withObservationTracking { _ = store.isActive; _ = store.shows(.radio) } onChange: { MainActor.assumeIsolated { redraws += 1 } }
        for section in [KyroGlobalDestination.movies, .radio, .liveTV, .home] { navigation.selectedDestination = section }
        check(redraws == 0, "opening sections does not redraw the pages that ask whether Rooms is on")
        store.preferences.setHidden(.radio, true)
        check(redraws == 1, "hiding a feature does")
        check(!store.shows(.radio) && store.shows(.podcasts), "a hidden feature is not offered")

        let relaunched = KyroRoomsStore(defaults: defaults, navigation: KyroGlobalNavigationStore(defaults: defaults), isSupported: true)
        check(relaunched.isActive && !relaunched.shows(.radio), "the choice is kept")
        check(!KyroRoomsStore(defaults: defaults, navigation: KyroGlobalNavigationStore(defaults: defaults), isSupported: false).isActive,
              "iPad and Mac keep their own layout")

        store.preferences.layout = .standard
        check(navigation.tabDestinations == standardTabs && store.shows(.radio), "switching back restores the user's tabs")
    }

    private static func sidebar() {
        let all = KyroSidebarDestination.allCases
        let groups = KyroRoomSidebarGroup.groups(all) { _ in false }
        check(groups.map(\.title) == [nil, "Watch", "Live", "Listen", "Kyro X"], "the sidebar follows the rooms")
        let listed = groups.flatMap(\.destinations)
        check(Set(listed) == Set(all) && listed.count == all.count, "every destination is listed once")
        check(groups.filter(\.holdsLibraries).map(\.title) == ["Watch"], "server libraries list under Watch")
        let hidden = KyroRoomSidebarGroup.groups(all) { $0 == .radio }.flatMap(\.destinations)
        check(!hidden.contains(.radio) && hidden.count == all.count - 1, "a hidden feature leaves the sidebar")
        let reordered = KyroRoomSidebarGroup.groups([.podcasts, .radio]) { _ in false }
        check(reordered.first { $0.title == "Listen" }?.destinations == [.podcasts, .radio], "the user's order is kept")

        // Letterboxd: a conditional Watch row the shell lists only while Letterboxd is on.
        check(groups.first { $0.title == "Watch" }?.destinations.contains(.letterboxd) == true, "Letterboxd lists under Watch")
        let letterboxd = KyroSidebarDestination.letterboxd
        check(letterboxd.isConditional && !letterboxd.isRequired && letterboxd.global == nil
              && letterboxd.title == "Letterboxd", "Letterboxd is a conditional utility row, never a tab")
        let older = try! JSONDecoder().decode(KyroSidebarPreferences.self,
                                              from: Data(#"{"order":["home","watchParty","settings"],"hidden":[]}"#.utf8))
        check(older.order.firstIndex(of: .letterboxd).map { $0 == older.order.firstIndex(of: .watchParty)! + 1 } == true,
              "a saved order gains Letterboxd after Watch Party")
        let hiddenByUser = KyroSidebarPreferences(hidden: [.letterboxd]).visible { _ in true }
        check(!hiddenByUser.contains(.letterboxd), "the user can still hide the row")
        check(!KyroSidebarPreferences.standard.visible { $0 != .letterboxd }.contains(.letterboxd),
              "unavailable while Letterboxd is off")
        let content = try! String(contentsOfFile: "iosApp/iosApp/ContentView.swift", encoding: .utf8)
        check(content.contains("case .letterboxd: LetterboxdSocialStore.shared.offersSidebarDestination"),
              "the shell asks the Letterboxd store")
        let navigator = try! String(contentsOfFile: "iosApp/iosApp/Kyro/Shell/KyroSidebarNavigator.swift", encoding: .utf8)
        check(navigator.contains("case .letterboxd: return .letterboxd")
              && navigator.contains("case .letterboxd: return .destination(.letterboxd)"),
              "the row opens the Letterboxd page and is highlighted while it is open")
    }

    private static func home() {
        let sections = [KyroHomeSiloSection(id: "new", type: "recently_added"),
                        KyroHomeSiloSection(id: "resume", type: "continue_watching")]
        let untouched = KyroHomeArrangement()
        check(untouched.entries(for: sections).first == .silo("resume")
              && untouched.entries(for: sections).last == .silo("new")
              && !untouched.entries(for: sections).contains(.kyro(.continuePodcasts)),
              "Home keeps the original shelf order and defaults")

        let custom = KyroHomeArrangement(tokens: ["silo:new", "kyro:favoriteLiveTV"], hidden: [.sportsToday])
        check(Array(custom.entries(for: sections).prefix(2)) == [.silo("new"), .kyro(.favoriteLiveTV)]
              && custom.hidden == [.sportsToday] && custom.shownOptIn.isEmpty,
              "a Home the user arranged is kept as it is")
    }

    private static func backup() {
        let defaults = defaults()
        let store = KyroRoomsStore(defaults: defaults, navigation: KyroGlobalNavigationStore(defaults: defaults), isSupported: true)
        let setting = KyroRoomsBackup.setting(store: store)
        store.preferences.layout = .rooms
        store.preferences.setHidden(.sports, true)
        let exported = setting.read()!
        store.preferences.showEverything()
        try! setting.write(exported)
        check(store.preferences.isHidden(.sports) && !store.preferences.isHidden(.radio), "hidden features restore")
        check(store.isActive, "a restore never changes the layout")
        check(!setting.validate(.array([.string("home")])) && !setting.validate(.string("sports")), "an invalid value is refused")
    }

    private static func search() {
        func match(_ title: String, _ term: String) -> KyroSearchMatch { KyroSearchMatch(title, term) }
        check(match("Pardon My Take", "pardon my take") == .exact, "a title typed in full is exact")
        check(match("Pokémon", "pokemon") == .exact && match("The Office", "office") == .exact && match("Schitt’s Creek", "schitts creek") == .exact,
              "accents, articles and apostrophes do not matter")
        check(match("Pardon My Take Daily", "pardon my take") == .prefix && match("Take Shelter", "pardon my take") == .none, "unrelated titles do not match")
        check(match("US | ESPN HD", "espn") == .word && match("Respn", "espn") == .none, "a word is not letters inside another")
        check(match("Up", "u") == .none || match("Up", "u") < .prefix, "one letter is not a strong match")
        check(match("ESPN", "") == .none, "an empty query matches nothing")
        let ranked = ["Take Two", "Pardon My Take", "My Take"].rankedByMatch("pardon my take") { $0 }
        check(ranked == ["Pardon My Take"], "unrelated directory returns do not pad the list")
        // Build 10 acceptance: Top Results must keep the Live TV tab's channel order.
        let liveOrder = ["US: ESPN", "US: ESPN FHD", "US: ESPN2", "ESPN+ 01", "ESPN+ 02"]
        check(liveOrder.rankedByMatch("espn") { $0 }.first == "ESPN+ 01",
              "title scoring alone lifts an event feed above the network (the defect)")
        let topChannels = liveOrder.strongMatchesInSourceOrder("espn", title: { $0 }, limit: 2)
        check(topChannels == ["US: ESPN", "US: ESPN FHD"], "Top Results take the first strong channels in Live TV order")
        enum Top: Equatable { case title(String), channel(String), podcast(String) }
        func name(_ item: Top) -> String {
            switch item { case .title(let n), .channel(let n), .podcast(let n): n }
        }
        func isChannel(_ item: Top) -> Bool { if case .channel = item { true } else { false } }
        let merged = ([Top.podcast("ESPN Daily")] + topChannels.map(Top.channel) + [.title("ESPN 30 for 30")])
            .rankedByMatch("espn", title: name, keepingSourceOrder: isChannel)
        check(merged.filter(isChannel) == topChannels.map(Top.channel),
              "merging with other kinds keeps channels in Live TV order")
        check(merged.first == .podcast("ESPN Daily") && merged.last == .channel("US: ESPN FHD"),
              "channels take their best match: after a prefix podcast")
        let exact = ([Top.podcast("ESPN Daily")] + [Top.channel("ESPN"), .channel("ESPN+ 01")])
            .rankedByMatch("espn", title: name, keepingSourceOrder: isChannel)
        check(exact == [.channel("ESPN"), .channel("ESPN+ 01"), .podcast("ESPN Daily")],
              "an exact channel leads, and the next channel follows it")
        check(["Take Two", "My Take"].rankedByMatch("take", title: { $0 }, keepingSourceOrder: { _ in false })
                == ["Take Two", "My Take"].rankedByMatch("take") { $0 },
              "without a source-ranked kind the order is the usual title ranking")
        check(["US: ESPN2", "Respn"].strongMatchesInSourceOrder("espn", title: { $0 }, limit: 2).isEmpty,
              "channels without a strong match stay out of Top Results")
        check(KyroSearchGroup.ordered([.titles: .none, .podcasts: .exact, .radio: .none]) == [.podcasts, .titles, .radio],
              "loosely related movies follow the podcast")
        check(KyroSearchGroup.ordered([.titles: .word, .podcasts: .exact]) == [.podcasts, .titles], "the best group leads across providers")
        check(match("The Return of the King", "king return") == .allWords, "reordered whole words")
        check(match("Pokémon", "pokem") == .partial && match("Pokémon", "pokmeon") == .fuzzy, "partial and transposed titles")
        check(match("Pokémon Journeys", "pokmeon news") == .none, "a typo cannot replace two missing words")
        check(match("Heartland", "art") == .none, "short embedded text is not a result")
        check(KyroSearchMatch.relevance(title: "Spirited Away", alternateTitles: ["Sen to Chihiro"], normalized: "sen to chihiro") == .alternate,
              "known original titles are eligible")
        check(KyroSearchMatch.relevance(title: "Cast Away", metadata: ["Tom Hanks", "Drama"], normalized: "tom hanks") == .metadata,
              "verified credits can match below title tiers")
        check(KyroSearchMatch.relevance(title: "Cast Away", metadata: ["Tom Hanks", "Drama"], normalized: "han") == .none,
              "partial actor names do not create false title hits")
        check(KyroSearchMatch.relevance(title: "Dune", metadata: ["2021", "Science Fiction"], normalized: "2021") == .metadata,
              "year metadata survives Postgres/fallback ranking")
        check(KyroSearchMatch.relevance(title: "Dune", metadata: ["Warner Bros.", "Legendary"], normalized: "legendary") == .metadata,
              "studio metadata survives Postgres/fallback ranking")
        check(CatalogSearchOrderPolicy.prefersServerOrder(provider: "meilisearch", fallbackReason: nil),
              "meilisearch without fallback keeps server order")
        check(CatalogSearchOrderPolicy.prefersServerOrder(provider: "meilisearch", fallbackReason: ""),
              "empty fallback reason still trusts meilisearch")
        check(!CatalogSearchOrderPolicy.prefersServerOrder(provider: "meilisearch", fallbackReason: "search index rebuild required"),
              "meilisearch fallback uses local ranking")
        check(!CatalogSearchOrderPolicy.prefersServerOrder(provider: "postgres", fallbackReason: nil),
              "postgres keeps Build 8 native ranking")
        check(!CatalogSearchOrderPolicy.prefersServerOrder(provider: nil, fallbackReason: nil),
              "missing provider keeps local ranking")
        check(KyroSearchGroup.ordered([.titles: .word, .channels: .exact]) == [.channels, .titles],
              "server-ordered titles at .word still sit below an exact channel")
        check(KyroSearchGroup.ordered([.titles: .word, .channels: .metadata]) == [.titles, .channels],
              "server-ordered titles lead a metadata-only channel")
        let stationIDs = (0..<100).map { "station-\($0)" }
        check(stationIDs.unique(by: { $0 }, limit: 60).count == 60,
              "ranked station deduplication stops at 60 without indexing past the limit")
        check(["a", "b", "a", "c"].unique(by: { $0 }, limit: 2) == ["a", "b"],
              "ranked station deduplication keeps the first ID in source order")
        var revision = KyroSearchRevision()
        let first = revision.advance(), second = revision.advance(), latest = revision.advance()
        check(!revision.contains(first) && !revision.contains(second) && revision.contains(latest),
              "late A or B cannot publish when A is typed again")
        benchmarkSearch()

        var trace = KyroSwitchTrace(at: 10)
        for time in [10.12, 10.137, 10.153] { trace.frame(at: time) }
        check(trace.journalState == "first_frame_ms=120 max_gap_ms=120 hitches=1 frames=3", "a switch reports how long the screen stood still")
    }

    private static func benchmarkSearch() {
        let query = "classic christmas"
        let page = ["Summer Film", "Music Choice Classic Christmas", "Exploring Winter",
                    "Classic Christmas", "Classic Christmas Live", "Respn", "Christmas Classics"] +
            (0..<113).map { "Unrelated station \($0)" }
        // The old full list retained the raw response. Its supplemental sorter
        // also kept every candidate, including the no-match bucket.
        func previousSort(_ items: [String]) -> [String] {
            let term = KyroSearchMatch.normalize(query)
            var buckets: [Int: [String]] = [:]
            for item in items {
                let title = KyroSearchMatch.normalize(item)
                let rank = title == term ? 4 : title.hasPrefix(term) ? 3
                    : " \(title)".contains(" " + term) ? 2 : title.contains(term) ? 1 : 0
                buckets[rank, default: []].append(item)
            }
            return buckets.sorted { $0.key > $1.key }.flatMap(\.value)
        }
        let ranked = page.rankedByMatch(query) { $0 }
        check(ranked == ["Classic Christmas", "Classic Christmas Live", "Music Choice Classic Christmas", "Christmas Classics"],
              "movie, public radio and IPTV title tiers beat the related fuzzy hit and exclude unrelated candidates")
        func timed(_ rank: () -> [String]) -> (Double, Int) {
            let start = ContinuousClock.now
            var count = 0
            for _ in 0..<100 { count += rank().count }
            let elapsed = start.duration(to: .now).components
            let milliseconds = Double(elapsed.seconds) * 1000 + Double(elapsed.attoseconds) / 1e15
            return (milliseconds / 100, count / 100)
        }
        let before = timed { previousSort(page) }, after = timed { page.rankedByMatch(query) { $0 } }
        print(String(format: "Search fixture (120 rows, mean of 100 runs): previous %.3f ms / %d rows; current %.3f ms / %d rows",
                     before.0, before.1, after.0, after.1))
    }

    private static func source(_ path: String) throws -> String {
        try String(contentsOfFile: "iosApp/iosApp/" + path, encoding: .utf8)
    }

    private static func contracts() throws {
        let content = try source("ContentView.swift")
        check(content.contains("usesRooms ?") || content.contains("if usesRooms"), "the shell chooses one tab bar")
        let home = try source("Screens/Home/HomeView.swift")
        check(home.contains("kyroShelfHost.entries(for:") && !home.contains("KyroHomeHero"),
              "Home uses the original layout without a hero")
        check(!FileManager.default.fileExists(atPath: "iosApp/iosApp/Kyro/Rooms/KyroHomeHero.swift"),
              "KyroHomeHero.swift is removed")
        let search = try source("Screens/Search/SearchView.swift")
        check(search.contains("if KyroRoomsStore.isActive {\n            Group { if shouldShowFilters { roomsContent }"), "the added results are Rooms only")
        check(search.contains("usesInlineSearchField") && search.contains("siloPinnedTopHeader"), "the approved pinned field is kept")
        let results = try source("Kyro/Rooms/KyroRoomsSearch.swift")
        check(results.contains(".task(id: request)") && results.contains("revision.contains(token)") && search.contains("roomsResultsCurrent"),
              "query or scope changes cancel the last task and hide its stale results")
        for path in ["Kyro/Rooms/KyroRoomsShell.swift", "Kyro/Rooms/KyroWatchLanding.swift"] {
            check(try source(path).hasPrefix("#if os(iOS)"), "\(path) is iOS only")
        }
        let watch = try source("LiveTV/LiveTVWatchView.swift"), player = try source("LiveTV/LiveTVPlayerView.swift")
        check(watch.contains("LiveTVProgrammeTimelineModel") && watch.contains("LiveTVQualityMenuButton(")
              && player.contains("LiveTVProgrammeStrip(") && player.contains("LiveTVQualityMenuButton("),
              "Live TV keeps Build 166's timeline, programme list and quality menu")
        for path in ["LiveTVWatchView", "LiveTVPlayerView", "LiveTVProgrammePanel", "LiveTVQualitySelector", "LiveTVViews"] {
            check(try !source("LiveTV/\(path).swift").contains("KyroRooms"), "\(path) has no Rooms version")
        }
        let podcasts = try source("Kyro/Podcasts/KyroPodcastDiscoverHome.swift") + source("Kyro/Podcasts/KyroPodcastLibraryShelves.swift")
        check(podcasts.contains("Most Listened") && podcasts.contains("Continue Listening"), "the Podcasts landing page keeps its shelves")
    }
}
#endif
