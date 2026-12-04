#if KYRO_PODCAST_HOST_TESTS
import Foundation

/// Build 161: podcast listening status. Runs the real library, ledger,
/// playlists and backup codec with synthetic feeds; no network, no simulator.
@main @MainActor
enum KyroBuild161HostChecks {
    private static var count = 0
    private static func check(_ valid: Bool, _ message: String) {
        precondition(valid, message)
        count += 1
    }

    static func main() async throws {
        resolution()
        try await following()
        try await bulkActions()
        try await refreshAndRelaunch()
        try await libraryLayout()
        try await largeCatalog()
        backup()
        try restoreAcrossVariants()
        try await metadataRepair()
        try await autoplay()
        try await downloads()
        trimSuspended()
        try contracts()
        print("Build 161: \(count) checks passed.")
    }

    private static func libraryLayout() async throws {
        let f = try await fixture(count: 3, start: .beginning)
        let library = f.library
        let e = f.entries
        let subscriptions = (0..<10).map { "s\($0)" } + [f.show.id]
        let ranking = PodcastLibraryShelves.mostListened(
            measured: [("s0", 60), ("s1", 180), ("unsubscribed", 1_800)],
            history: [e[0]], available: Set(subscriptions), limit: 8)
        check(ranking == ["s1", "s0", f.show.id], "rank by measured time, then genuine episode history")
        check(PodcastLibraryShelves.compactShows(ranked: ranking, subscriptions: subscriptions)
              == ranking + ["s9", "s8", "s7", "s6", "s5"], "fill only unused slots, newest subscriptions first")
        check(PodcastLibraryShelves.compactShows(ranked: ranking, subscriptions: []).isEmpty, "empty library has no grid")
        check(library.continuing().isEmpty, "unstarted episodes never appear on the shelf")

        let calendar = PodcastActivityDay.calendar()
        var batch = PodcastActivityBatch()
        for (index, id) in (subscriptions + ["unsubscribed"]).enumerated() {
            let show = PodcastShow(id: id, feed: f.feed, title: id)
            let episode = try episodes(show: id, count: 1)[0]
            var amounts = PodcastActivityAmounts()
            amounts.elapsed = Double(index + 1) * 120
            batch.add(amounts, day: PodcastActivityDay.key(now, calendar: calendar),
                      episode: PodcastActivityEpisode(PodcastEntry(episode, show: show)))
        }
        let stats = PodcastActivityReport(batch: batch, since: now, period: .all, now: now, calendar: calendar)
        let grid = PodcastActivityReport(batch: batch, since: now, period: .all, now: now, calendar: calendar,
                                        rankedShowIDs: Set(subscriptions), showRankLimit: 8)
        check(grid.topShows.map(\.id) == Array(subscriptions.reversed().prefix(8)), "statistics rank eight after filtering subscriptions")
        check(stats.topShows.first?.id == "unsubscribed" && stats.topShows.count == 5
              && stats.totals.elapsed == grid.totals.elapsed, "the Library ranking does not change Listening Statistics")

        library.recordStart(e[0], at: now)
        library.checkpoint(e[0], position: 450, duration: 1_800, played: false, publish: true)
        library.recordStart(e[1], at: now.addingTimeInterval(30))
        library.checkpoint(e[1], position: 60, duration: 0, played: false, publish: true)
        check(library.continuing().map(\.id) == [e[1].id, e[0].id], "same-show episodes resume independently, most recent first")
        check(PodcastEpisodeStatus(progress: library.progress[e[0].id], isNew: false) == .inProgress(fraction: 0.25, remaining: 1_350)
              && PodcastEpisodeStatus(progress: library.progress[e[1].id], isNew: false) == .inProgress(fraction: 0, remaining: nil),
              "remaining time for known and unknown durations")
        library.markShow(f.show, source: .caughtUp, now: now)
        check(library.continuing().count == 2 && library.resumePosition(for: e[0].id) == 450, "catching up keeps unfinished episodes")
        library.mark(e[0], played: true)
        check(library.continuing().map(\.id) == [e[1].id] && library.progress[e[0].id]?.position == 450, "explicit Played hides but retains progress")
        library.mark(e[0], played: false)
        check(library.resumePosition(for: e[0].id) == 450, "undoing manual Played restores the resume position")
        library.checkpoint(e[1], position: 1_800, duration: 1_800, played: true, publish: true)
        check(library.continuing().map(\.id) == [e[0].id], "completion removes only the completed episode")
        await library.flushProgressWrites()
        let relaunched = KyroPodcastLibrary(defaults: f.defaults, base: f.base)
        check(relaunched.continuing().map(\.id) == [e[0].id] && relaunched.resumePosition(for: e[0].id) == 450,
              "shelf resumes from persisted progress without a feed refresh")

        let root = "iosApp/iosApp/Kyro/Podcasts/"
        let shelves = try String(contentsOfFile: root + "KyroPodcastLibraryShelves.swift", encoding: .utf8)
        let home = try String(contentsOfFile: root + "KyroPodcastDiscoverHome.swift", encoding: .utf8)
        let player = try String(contentsOfFile: root + "KyroPodcastPlayer.swift", encoding: .utf8)
        check(shelves.contains("NavigationLink { KyroPodcastShowView(initialShow: show, needsPageShelf: true) }"),
              "compact cards link to the selected show")
        check(shelves.contains("KyroPodcastPlayer.shared.play(entry)")
              && player.contains("available ?? PodcastAddress.url(entry.episode.media.absoluteString)")
              && player.contains("initialPosition = library.resumePosition(for: entry.id)"),
              "resume uses the selected episode, with the same downloaded/streamed playback path")
        check(home.contains("KyroPodcastLibraryPersonalSections { shelf = .continueListening }")
              && !home.contains("static let shortcuts: [Shelf] = [.latest, .continueListening"),
              "See All routes to the existing destination without the duplicate row")
    }

    /// A restored subscription has only a title and feed; the cached feed repairs it.
    private static func metadataRepair() async throws {
        let base = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let defaults = UserDefaults(suiteName: "kyro.161.metadata.\(UUID())")!
        let feed = URL(string: "https://feeds.example.com/bare.xml")!
        let id = PodcastAddress.fingerprint(feed.absoluteString)
        let art = URL(string: "https://img.example.com/a.jpg")!
        let full = PodcastShow(id: id, feed: feed, title: "Full", publisher: "Pub", summary: "About",
                               artwork: art, portableFeed: feed)
        try await PodcastCacheDisk(directory: base.appendingPathComponent("Feeds"))
            .write(PodcastFeedCache(address: feed, fetched: now, etag: nil, modified: nil, show: full, episodes: []))
        let library = KyroPodcastLibrary(defaults: defaults, base: base)
        var state = KyroPodcastLibrary.State()
        state.shows = [PodcastShow(id: id, feed: feed, title: "Kept title", portableFeed: feed)]
        state.progress["\(id):e"] = .init(position: 9, duration: 60, played: false)
        library.commitPortableRestore(state)
        await library.hydrateMetadata()
        let relaunched = KyroPodcastLibrary(defaults: defaults, base: base)
        check(relaunched.shows.first?.artwork == art && relaunched.shows.first?.publisher == "Pub",
              "cached feed repairs artwork and publisher, and the repair persists")
        check(relaunched.shows.first?.title == "Kept title" && relaunched.progress["\(id):e"]?.position == 9,
              "existing title and progress are untouched")
        check(PodcastProgress(position: 5, duration: 60, played: false)
            .isFurther(than: .init(position: 50, duration: 60, played: false)) == false, "older position is not further")
    }

    // MARK: Fixtures

    nonisolated private static let now = Date(timeIntervalSince1970: 1_790_000_000)

    nonisolated private static func hash(_ show: String, _ index: Int) -> String {
        PodcastAddress.fingerprint("\(show)-\(index)")
    }

    private static func episodes(show: String, count: Int, newest: Date = now) throws -> [PodcastEpisode] {
        try (0..<count).map { index in
            // IDs follow the release, as a feed's GUIDs do, so a refresh
            // that adds episodes keeps the old IDs.
            let day = Int(newest.timeIntervalSince1970 / 86_400) - index
            let json: [String: Any] = ["id": "\(show):\(hash(show, day))", "showID": show, "title": "E\(index)", "summary": "",
                                       "media": "https://cdn.example.com/\(show)/\(index).mp3",
                                       "published": newest.addingTimeInterval(Double(-index) * 86_400).timeIntervalSinceReferenceDate,
                                       "duration": 1_800.0, "explicit": false]
            return try JSONDecoder().decode(PodcastEpisode.self, from: JSONSerialization.data(withJSONObject: json))
        }
    }

    @MainActor private struct Fixture {
        let library: KyroPodcastLibrary
        let defaults: UserDefaults
        let base: URL
        let show: PodcastShow
        let feed: URL
        var entries: [PodcastEntry] { library.entries(for: show) }
    }

    /// Subscribing before the cached feed is read exercises the pending path
    /// for Latest; New Only and Beginning need no episode dates.
    private static func fixture(count: Int = 40, start: PodcastFollowStart) async throws -> Fixture {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("kyro161-\(UUID().uuidString)")
        let defaults = UserDefaults(suiteName: "kyro.161.\(UUID())")!
        let feed = URL(string: "https://feeds.example.com/\(UUID().uuidString.prefix(6)).xml")!
        let id = PodcastAddress.fingerprint(feed.absoluteString)
        let show = PodcastShow(id: id, feed: feed, title: "S", portableFeed: feed)
        let disk = PodcastCacheDisk(directory: base.appendingPathComponent("Feeds"))
        try await disk.write(PodcastFeedCache(address: feed, fetched: now, etag: nil, modified: nil, show: show,
                                              episodes: try episodes(show: id, count: count)))
        let library = KyroPodcastLibrary(defaults: defaults, base: base)
        try library.subscribe(show, start: start, now: now)
        await library.restore(show)
        return Fixture(library: library, defaults: defaults, base: base, show: show, feed: feed)
    }

    private static func kinds(_ f: Fixture, new: Set<String> = []) -> [PodcastListeningKind] {
        f.entries.map { f.library.listeningKind($0, isNew: new.contains($0.id)) }
    }

    // MARK: Resolution order

    private static func resolution() {
        var ledger = PodcastListeningLedger()
        let p = PodcastProgress.self
        func kind(_ id: String = "s:1", published: Date? = now, progress: PodcastProgress? = nil, new: Bool = false) -> PodcastListeningKind {
            ledger.kind(id: id, showID: "s", published: published, progress: progress, isNew: new)
        }
        check(kind(new: true) == .new && kind() == .unplayed, "no marks: new vs historical unplayed")
        check(kind(progress: p.init(position: 600, duration: 1_800, played: false)) == .inProgress, "in progress")
        check(kind(progress: p.init(position: 1_800, duration: 1_800, played: true)) == .completed, "completed through playback")
        ledger.shows["s"] = .init(through: now, source: .caughtUp, undated: true, at: now)
        check(kind(new: true) == .caughtUp && kind(published: nil) == .caughtUp, "a watermark covers dated and undated")
        check(kind(published: now.addingTimeInterval(60), new: true) == .new, "later releases stay new")
        check(kind(progress: p.init(position: 600, duration: 1_800, played: false)) == .inProgress,
              "a watermark never hides an in-progress position")
        check(kind(progress: p.init(position: 1_800, duration: 1_800, played: true)) == .completed,
              "a watermark never relabels a real completion")
        ledger.episodes["s:1"] = .init(source: .unplayed, at: now)
        check(kind() == .unplayed, "an explicit Unplayed beats the watermark")
        ledger.episodes["s:1"] = .init(source: .played, at: now)
        check(kind(progress: p.init(position: 0, duration: 1_800, played: true)) == .markedPlayed, "manual played is not a completion")
        check(PodcastListeningKind.allCases.filter(\.isDone) == [.markedPlayed, .completed, .caughtUp], "done kinds")
        check(PodcastEpisodeStatus(kind: .caughtUp, progress: nil) == .caughtUp
              && PodcastEpisodeStatus(kind: .markedPlayed, progress: nil) == .markedPlayed
              && PodcastEpisodeStatus(kind: .completed, progress: nil) == .listened, "badges distinguish every kind")
    }

    // MARK: Following

    private static func following() async throws {
        let newOnly = try await fixture(start: .newOnly)
        check(kinds(newOnly).allSatisfy { $0 == .caughtUp }, "Only New: every existing episode is caught up")
        check(newOnly.library.newReleases().isEmpty, "Only New: New Releases starts empty")
        check(newOnly.library.listening.follows[newOnly.show.id]?.start == .newOnly, "follow choice persisted")

        let latest = try await fixture(start: .latest)
        let latestKinds = kinds(latest)
        check(latestKinds.first == .unplayed && latestKinds.dropFirst().allSatisfy { $0 == .caughtUp },
              "Latest: only the newest episode waits")

        let beginning = try await fixture(start: .beginning)
        check(kinds(beginning).allSatisfy { $0 == .unplayed }, "Beginning: every episode is unplayed history")

        check(latest.library.listening.follows[latest.show.id]?.pending == false, "Latest chosen before the feed loads resolves on it")
        var immediate = PodcastListeningLedger()
        immediate.follow("s", start: .latest, latest: now, now: now)
        check(immediate.follows["s"]?.pending == false && immediate.shows["s"]?.through == now.addingTimeInterval(-1),
              "Latest with a loaded feed applies at once")

        // New vs historical with the existing New baseline.
        let playlists = KyroPodcastPlaylists(defaults: UserDefaults(suiteName: "kyro.161.pl.\(UUID())")!)
        playlists.reconcile(subscribed: [newOnly.show.id], now: now)
        let fresh = PodcastEntry(try episodes(show: newOnly.show.id, count: 1, newest: now.addingTimeInterval(3_600))[0], show: newOnly.show)
        let freshNew = playlists.isNew(fresh, progress: nil, now: now.addingTimeInterval(7_200))
        check(freshNew && newOnly.library.listeningKind(fresh, isNew: freshNew) == .new, "a genuine new release is New")
        let old = newOnly.entries[3]
        check(!playlists.isNew(old, progress: nil, now: now) && newOnly.library.listeningKind(old, isNew: false) == .caughtUp,
              "a historical episode is never New")
    }

    // MARK: Bulk actions and statistics isolation

    private static func bulkActions() async throws {
        let f = try await fixture(start: .beginning)
        let library = f.library
        let e = f.entries
        library.checkpoint(e[2], position: 900, duration: 1_800, played: false, publish: true)
        library.checkpoint(e[3], position: 1_800, duration: 1_800, played: true, publish: true)
        let history = library.history, retained = library.retainedEntries.count

        library.markShow(f.show, source: .played, now: now)
        check(library.listeningKind(e[0], isNew: false) == .markedPlayed && library.listeningKind(e[39], isNew: false) == .markedPlayed,
              "Mark All as Played covers every episode")
        check(library.listeningKind(e[2], isNew: false) == .inProgress && library.resumePosition(for: e[2].id) == 900,
              "Mark All keeps an in-progress position")
        check(library.listeningKind(e[3], isNew: false) == .completed, "a real completion stays a completion")
        check(library.progress[e[0].id] == nil, "a whole-show mark writes no progress rows")

        library.markShow(f.show, source: .caughtUp, now: now)
        check(library.listeningKind(e[10], isNew: false) == .caughtUp, "Mark All as Caught Up")

        library.markShow(f.show, source: .unplayed, now: now)
        check(library.listeningKind(e[10], isNew: false) == .unplayed, "Mark All as Unplayed")
        check(library.listeningKind(e[3], isNew: false) == .unplayed && library.progress[e[3].id]?.played == false,
              "Mark All as Unplayed restarts finished episodes")
        check(library.resumePosition(for: e[2].id) == 900, "but keeps in-progress positions")

        // Before a date: published e[k] = now - k days.
        let cut = now.addingTimeInterval(-10 * 86_400)
        library.markShow(f.show, source: .caughtUp, before: cut, now: now)
        check(library.listeningKind(e[9], isNew: false) == .unplayed && library.listeningKind(e[10], isNew: false) == .caughtUp
              && library.listeningKind(e[39], isNew: false) == .caughtUp, "Mark Before a Date covers only older episodes")
        library.markShow(f.show, source: .unplayed, before: now.addingTimeInterval(-20 * 86_400), now: now)
        check(library.listeningKind(e[25], isNew: false) == .unplayed && library.listeningKind(e[15], isNew: false) == .caughtUp,
              "Unplayed before an earlier date stays inside the wider mark")

        // Multi-select.
        var marks: [(String, Bool)] = []
        library.onMark = { marks.append(($0.id, $1)) }
        library.setMark([e[0], e[1], e[2]], source: .played, now: now)
        check([e[0], e[1], e[2]].allSatisfy { library.listeningKind($0, isNew: false) == .markedPlayed },
              "selected episodes are marked played, including the in-progress one")
        check(library.progress[e[2].id]?.position == 900, "its position is kept")
        check(marks.count == 3, "the player hears about each selected played mark")
        library.setMark([e[0], e[1]], source: .unplayed, now: now)
        check(library.listeningKind(e[0], isNew: false) == .unplayed && library.listeningKind(e[1], isNew: false) == .unplayed,
              "selected episodes back to unplayed")
        library.setMark([e[12]], source: .unplayed, now: now)
        check(library.listeningKind(e[12], isNew: false) == .unplayed, "an explicit Unplayed inside a watermark")
        library.setMark([e[4]], source: .caughtUp, now: now)
        check(library.listeningKind(e[4], isNew: false) == .caughtUp && library.progress[e[4].id] == nil,
              "Caught Up writes no progress")

        // Individual controls.
        library.mark(e[5], played: true)
        check(library.listeningKind(e[5], isNew: false) == .markedPlayed && library.isDone(e[5]), "individual Mark Played")
        library.mark(e[5], played: false)
        check(library.listeningKind(e[5], isNew: false) == .unplayed, "individual Mark Unplayed")
        library.checkpoint(e[6], position: 400, duration: 1_800, played: false, publish: true)
        library.mark(e[6], played: false)
        check(library.resumePosition(for: e[6].id) == 400, "Mark Unplayed keeps an in-progress position")
        library.setMark([e[6]], source: .unplayed, resetPositions: true, now: now)
        check(library.resumePosition(for: e[6].id) == 0, "reset only when asked")

        // No history, no listening time.
        check(library.history == history, "manual marks add no listening history")
        check(library.retainedEntries.count <= retained + 2, "bulk marks don't retain episodes")
        check(library.historyDate(for: e[0].id) == nil, "no playback timestamps")

        // Filters.
        let facts = PodcastEpisodeFacts(progress: nil, isNew: false, cleared: true)
        check(facts.played && !facts.unplayed && !facts.inProgress, "caught up leaves Unplayed filters")
        let partial = PodcastEpisodeFacts(progress: .init(position: 300, duration: 1_800, played: false), cleared: true)
        check(partial.inProgress && !partial.played, "caught-up in-progress stays In Progress")

        // All podcasts.
        library.markShows(library.shows, source: .caughtUp, now: now)
        check(library.listeningCounts(f.show, isNew: { _ in false }).waiting == 0,
              "Mark All Podcasts as Caught Up leaves nothing waiting, explicit Unplayed included")
        check(library.listeningKind(e[20], isNew: false) == .caughtUp, "older episodes caught up")
        check(library.newReleases().isEmpty, "New Releases updates with it")
    }

    // MARK: Refresh and relaunch

    private static func refreshAndRelaunch() async throws {
        let f = try await fixture(start: .newOnly)
        f.library.setMark([f.entries[1]], source: .unplayed, now: now)
        // A refreshed feed with two new episodes and the old ones unchanged.
        let more = try episodes(show: f.show.id, count: 42, newest: now.addingTimeInterval(2 * 86_400))
        let disk = PodcastCacheDisk(directory: f.base.appendingPathComponent("Feeds"))
        try await disk.write(PodcastFeedCache(address: f.feed, fetched: now, etag: nil, modified: nil, show: f.show, episodes: more))
        let relaunched = KyroPodcastLibrary(defaults: f.defaults, base: f.base)
        await relaunched.restore(f.show)
        let entries = relaunched.entries(for: f.show)
        check(entries.count == 42, "refreshed feed loaded after relaunch")
        check(relaunched.listeningKind(entries[0], isNew: true) == .new && relaunched.listeningKind(entries[1], isNew: true) == .new,
              "episodes released after following are new")
        check(entries[2...].filter { relaunched.listeningKind($0, isNew: false) == .unplayed }.map(\.id) == [f.entries[1].id],
              "older episodes stay caught up, and the explicit Unplayed survives refresh and relaunch")
        relaunched.unsubscribe(f.show)
        check(relaunched.listening.shows[f.show.id] == nil && relaunched.listening.follows[f.show.id] == nil,
              "unfollowing drops the show's status")
    }

    // MARK: Large catalogs

    private static func largeCatalog() async throws {
        let f = try await fixture(count: 3_000, start: .beginning)
        let clock = ContinuousClock()
        let elapsed = clock.measure { f.library.markShow(f.show, source: .caughtUp, now: now) }
        check(f.library.listening.episodes.isEmpty && f.library.listening.shows.count == 1, "a whole-show mark is one row")
        check(elapsed < .seconds(1), "marking 3,000 episodes is fast")
        let counts = f.library.listeningCounts(f.show, isNew: { _ in false })
        check(counts[.caughtUp] == f.entries.count && counts.waiting == 0, "counts from one pass")
        var ledger = PodcastListeningLedger()
        ledger.setEpisodes((0..<(PodcastListeningLedger.maxEpisodeMarks + 50)).map { "s:\($0)" }, source: .played, at: now)
        check(ledger.episodes.count == PodcastListeningLedger.maxEpisodeMarks, "per-episode marks are bounded")
    }

    // MARK: Backup

    private static func backup() {
        let feed = URL(string: "https://feeds.example.com/a.xml")!
        let portable = PodcastAddress.fingerprint(feed.absoluteString)
        let local = PodcastShow(id: "local-a", feed: feed, title: "A", portableFeed: feed)
        let privateShow = PodcastShow(id: "private", feed: URL(string: "https://user:secret@example.com/p.xml")!, title: "P")
        var ledger = PodcastListeningLedger()
        ledger.follow(local.id, start: .latest, latest: now, now: now)
        ledger.follow(privateShow.id, start: .newOnly, latest: nil, now: now)
        let episode = "local-a:" + hash("a", 1)
        ledger.episodes[episode] = .init(source: .unplayed, at: now)
        ledger.episodes["private:" + hash("p", 1)] = .init(source: .played, at: now)
        let value = PodcastListeningBackup.value(ledger, shows: [local, privateShow])
        guard let decoded = PodcastListeningBackup.decode(value, now: now) else { return check(false, "decodes") }
        check(decoded.shows.count == 1 && decoded.shows[portable]?.source == .caughtUp, "public shows only")
        check(decoded.follows[portable]?.start == .latest, "follow choice travels")
        check(decoded.episodes.keys.allSatisfy { $0.hasPrefix(portable + ":") } && decoded.episodes.count == 1,
              "private-feed episodes never leave the device")
        check(Int(decoded.shows[portable]!.through.timeIntervalSince1970) == Int(now.timeIntervalSince1970 - 1), "watermark date kept")
        // Restore onto a device where the same feed has another local ID.
        let other = PodcastShow(id: "other-id", feed: feed, title: "A", portableFeed: feed)
        let restored = PodcastListeningBackup.local(decoded, shows: [other])
        check(restored.shows["other-id"] != nil && restored.episodes["other-id:" + hash("a", 1)]?.source == .unplayed,
              "restore maps to the local subscription")
        check(PodcastListeningBackup.decode(.record(["shows": .array([.array([.string("x|c|0|1|-")])]),
                                                         "episodes": .array([])])) == nil, "malformed rows are rejected")
    }

    // MARK: Autoplay (Build 161 follow-up)

    private static func restoreAcrossVariants() throws {
        let stableSuite = "kyro.test.stable." + UUID().uuidString
        let roomsSuite = "kyro.test.rooms." + UUID().uuidString
        let stableDefaults = UserDefaults(suiteName: stableSuite)!
        let roomsDefaults = UserDefaults(suiteName: roomsSuite)!
        defer {
            stableDefaults.removePersistentDomain(forName: stableSuite)
            roomsDefaults.removePersistentDomain(forName: roomsSuite)
        }
        let base = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let stable = KyroPodcastLibrary(defaults: stableDefaults, base: base.appendingPathComponent("Stable"))
        let roomsBase = base.appendingPathComponent("Rooms")
        let rooms = KyroPodcastLibrary(defaults: roomsDefaults, base: roomsBase)
        let feed = URL(string: "https://feeds.example.com/public.xml")!
        let newFeed = URL(string: "https://feeds.example.com/new.xml")!
        let privateFeed = URL(string: "https://private.invalid/local.xml")!
        let episode = hash("a", 1), second = hash("b", 1)
        let savedProgress = PodcastProgress(position: 45, duration: 60, played: true)
        var source = KyroPodcastLibrary.State()
        source.shows = [.init(id: "stable-local", feed: feed, title: "Public", portableFeed: feed),
                        .init(id: "stable-new", feed: newFeed, title: "New", portableFeed: newFeed)]
        source.progress["stable-local:" + episode] = savedProgress
        source.saved.insert("stable-local:" + episode)
        stable.commitPortableRestore(source)
        var incomingStatus = PodcastListeningLedger()
        incomingStatus.episodes["stable-local:" + second] = .init(source: .unplayed, at: now)
        incomingStatus.episodes["stable-new:" + episode] = .init(source: .played, at: now)
        stable.commitListeningRestore(incomingStatus)

        var destination = KyroPodcastLibrary.State()
        destination.shows = [.init(id: "rooms-local", feed: feed, title: "Local title", portableFeed: feed),
                             .init(id: "private", feed: privateFeed, title: "Local only")]
        let localEpisode = "rooms-local:" + episode
        destination.progress[localEpisode] = .init(position: 5, duration: 60, played: false)
        rooms.commitPortableRestore(destination)
        var destinationStatus = PodcastListeningLedger()
        destinationStatus.episodes["private:" + episode] = .init(source: .played, at: now)
        destinationStatus.episodes[localEpisode] = .init(source: .caughtUp, at: now)
        rooms.commitListeningRestore(destinationStatus)

        let sourceRegistry = SettingsBackupRegistry(settings: KyroPodcastBackup.make(library: stable, defaults: stableDefaults), deviceIdiom: "phone")
        let roomSettings = KyroPodcastBackup.make(library: rooms, defaults: roomsDefaults)
        let registry = SettingsBackupRegistry(settings: roomSettings, deviceIdiom: "phone")
        let app = SettingsBackupAppInfo(version: "1", build: "166", platform: "iOS", idiom: "phone")
        let data = try SettingsBackupExporter.export(registry: sourceRegistry, groups: [.podcasts], app: app)
        let incoming = try SettingsBackupCodec.decode(data)
        let selected: Set<String> = ["podcasts.publicLibrary", "podcasts.listeningStatus"]
        let journal = FileRestoreJournalStore(url: base.appendingPathComponent("restore-point.json"))
        let restore = SettingsBackupApplier(registry: registry, journal: journal)
        let preview = SettingsBackupPlanner.preview(incoming, registry: registry)
        guard case .applied(let changes, true) = restore.apply(preview: preview, selectedGroups: [.podcasts], selectedIDs: selected)
        else { return check(false, "portable merge verifies against the destination union") }
        check(rooms.progress[localEpisode] == savedProgress && rooms.saved.contains(localEpisode), "progress and saved state remap to destination ID")
        check(rooms.listening.episodes["rooms-local:" + second]?.source == .unplayed &&
              rooms.listening.episodes[localEpisode]?.source == .caughtUp, "restored and local marks coexist")
        check(rooms.shows.count == 3 && stable.shows.count == 2, "variant stores stay separate")
        let relaunched = KyroPodcastLibrary(defaults: roomsDefaults, base: roomsBase)
        check(relaunched.progress[localEpisode] == savedProgress && relaunched.shows.count == 3, "restore commits before relaunch")
        check(restore.undo().reverted.count == 2 && rooms.shows == destination.shows &&
              rooms.progress == destination.progress, "undo removes only the imported show and restores local progress")
        check(rooms.listening.episodes["private:" + episode]?.source == .played &&
              rooms.listening.episodes.count == 2, "undo preserves private and prior public marks")

        // Recreate the old journal shape, where applied was the incoming
        // subset rather than the verified destination projection.
        guard case .applied = restore.apply(preview: preview, selectedGroups: [.podcasts], selectedIDs: selected)
        else { return check(false, "reapply before crash recovery") }
        try journal.save(.init(state: .rollbackIncomplete, changes: changes.map {
            .init(id: $0.id, previous: $0.previous, applied: $0.applied)
        }, date: now))
        let restarted = KyroPodcastLibrary(defaults: roomsDefaults, base: roomsBase)
        let restartedRegistry = SettingsBackupRegistry(settings: KyroPodcastBackup.make(library: restarted, defaults: roomsDefaults), deviceIdiom: "phone")
        let recovery = SettingsBackupApplier(registry: restartedRegistry, journal: journal)
        check(recovery.needsRecovery && recovery.recoverInterruptedRestore().reverted.count == 2 &&
              !recovery.needsRecovery, "legacy interrupted merge can recover after relaunch")
        check(restarted.shows == destination.shows && restarted.progress == destination.progress,
              "interrupted restore returns subscriptions and progress")

        try interruptedAfterListening(base: base)

        let failure = BackupSetting(id: "podcasts.testFailure", group: .podcasts, title: "Fault injection",
                                    validate: { _ in true }, read: { .bool(false) }, write: { _ in })
        let faultRegistry = SettingsBackupRegistry(settings: restartedRegistry.settings + [failure], deviceIdiom: "phone")
        var groups = incoming.groups
        groups["podcasts"]?["podcasts.testFailure"] = .bool(true)
        let faultInput = IncomingBackup(schemaVersion: incoming.schemaVersion, createdAt: incoming.createdAt,
                                        app: incoming.app, groups: groups, scope: incoming.scope)
        let faultApplier = SettingsBackupApplier(registry: faultRegistry, journal: journal)
        let outcome = faultApplier.apply(preview: SettingsBackupPlanner.preview(faultInput, registry: faultRegistry),
                                         selectedGroups: [.podcasts], selectedIDs: selected.union([failure.id]))
        guard case .failed(let id, _, let rollback) = outcome else { return check(false, "read-back failure is reported") }
        check(id == failure.id && rollback.isComplete && restarted.shows == destination.shows &&
              restarted.progress == destination.progress && !faultApplier.needsRecovery,
              "failed verification rolls back both merged podcast entries")
    }

    /// An Experimental 2 journal (no `expected`, applied = incoming backup),
    /// then listening and a feed refresh before the upgraded app rolls back.
    private static func interruptedAfterListening(base: URL) throws {
        let suite = "build161.exp2.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        func show(_ name: String) -> PodcastShow {
            let feed = URL(string: "https://feeds.example.com/\(name).xml")!
            return .init(id: PodcastAddress.fingerprint(feed.absoluteString), feed: feed, title: name, portableFeed: feed)
        }
        let original = show("original"), listened = show("listened"), untouched = show("untouched")
        let folder = base.appendingPathComponent("Exp2")
        let library = KyroPodcastLibrary(defaults: defaults, base: folder)
        func settings(_ library: KyroPodcastLibrary) -> BackupSetting {
            KyroPodcastBackup.make(library: library, defaults: defaults).first { $0.id == "podcasts.publicLibrary" }!
        }
        var state = KyroPodcastLibrary.State()
        state.shows = [original]
        library.commitPortableRestore(state)
        let previous = settings(library).read()!

        let heard = listened.id + ":" + hash("a", 1), unheard = untouched.id + ":" + hash("b", 1)
        state.shows = [original, listened, untouched]
        state.progress = [heard: .init(position: 10, duration: 60, played: false),
                          unheard: .init(position: 20, duration: 60, played: false)]
        library.commitPortableRestore(state)
        let applied = settings(library).read()!

        // Later use: one position moves, and one title is refreshed.
        state.progress[heard] = .init(position: 42.5, duration: 60, played: false)
        state.shows[2].title = "Renamed by its feed"
        library.commitPortableRestore(state)

        let journal = FileRestoreJournalStore(url: base.appendingPathComponent("exp2-restore-point.json"))
        try journal.save(.init(state: .rollbackIncomplete,
                               changes: [.init(id: "podcasts.publicLibrary", previous: previous, applied: applied)], date: now))
        let upgraded = KyroPodcastLibrary(defaults: defaults, base: folder)
        let applier = SettingsBackupApplier(
            registry: SettingsBackupRegistry(settings: [settings(upgraded)], deviceIdiom: "phone"), journal: journal)
        check(applier.needsRecovery && applier.recoverInterruptedRestore().failed.isEmpty && !applier.needsRecovery,
              "Experimental 2 journal clears after later listening")
        let saved = KyroPodcastLibrary(defaults: defaults, base: folder).snapshot()
        check(saved.shows.map(\.id) == [original.id, listened.id], "keeps the original and listened subscriptions only")
        check(saved.progress == [heard: .init(position: 42.5, duration: 60, played: false)],
              "keeps later progress and removes untouched restored progress")
        check(applier.recoverInterruptedRestore() == UndoReport(), "a repeated rollback does nothing")
    }

    private static func autoplay() async throws {
        let f = try await fixture(count: 10, start: .beginning)
        let library = f.library
        let e = f.entries // newest first; e[k] released k days ago
        func engine(_ mode: PodcastAutoplayMode, skip: Bool = true, queue: [String] = []) -> PodcastAutoplayEngine {
            var settings = PodcastAutoplaySettings()
            settings.mode = mode
            settings.fallback = .stop
            settings.skipCompleted = skip
            settings.windowDays = 30
            return PodcastAutoplayEngine(shows: library.shows, episodes: library.episodes, progress: library.progress,
                                         excluded: Set(queue), settings: settings, showPreferences: [:], now: now,
                                         seed: 1, listening: library.listening)
        }
        // Older from e[0]: e[1] completed, e[2] marked played, e[3] caught up, e[4] in progress.
        library.checkpoint(e[1], position: 1_800, duration: 1_800, played: true, publish: true)
        library.mark(e[2], played: true)
        library.setMark([e[3]], source: .caughtUp, now: now)
        library.checkpoint(e[4], position: 300, duration: 1_800, played: false, publish: true)
        check(engine(.older).next(after: e[0])?.entry.id == e[4].id,
              "Older skips completed, marked-played and caught-up episodes and keeps the in-progress one")
        check(engine(.older, skip: false).next(after: e[0])?.entry.id == e[1].id, "Skip Completed off keeps the old order")
        // A show-wide caught-up watermark.
        library.markShow(f.show, source: .caughtUp, before: now.addingTimeInterval(-5 * 86_400 + 1), now: now)
        check(engine(.older).next(after: e[4])?.entry == nil, "caught-up history is never autoplayed")
        check(engine(.newer).next(after: e[9])?.entry.id == e[4].id, "Newer lands on the in-progress episode")
        check(engine(.newestSubscriptions).next(after: e[9])?.entry.id == e[0].id, "Newest from subscriptions still picks the newest unfinished")
        check(engine(.older).upcoming(after: e[0], count: 3).map(\.entry.id) == [e[4].id], "Up Next prediction agrees")
        check(engine(.older, queue: [e[4].id]).next(after: e[0])?.entry == nil, "queued episodes stay with the queue")
        // Explicit playback of a caught-up episode still works: the library
        // records nothing until the player checkpoints it.
        library.checkpoint(e[7], position: 30, duration: 1_800, played: false, publish: true)
        check(library.listeningKind(e[7], isNew: false) == .inProgress, "playing a caught-up episode by hand resumes like any other")
        library.checkpoint(e[7], position: 1_800, duration: 1_800, played: true, publish: true)
        check(library.listeningKind(e[7], isNew: false) == .completed, "and finishing it is a real completion")
    }

    // MARK: Automatic downloads

    private static func downloads() async throws {
        let f = try await fixture(count: 8, start: .beginning)
        let library = f.library
        let e = f.entries
        library.checkpoint(e[1], position: 1_800, duration: 1_800, played: true, publish: true) // completed
        library.mark(e[2], played: true)                                                     // marked played
        library.setMark([e[3]], source: .caughtUp, now: now)                                // caught up
        library.checkpoint(e[4], position: 300, duration: 1_800, played: false, publish: true) // in progress
        let all = Set(e.map(\.id))
        let removed = PodcastDownloadPlanner.toRemove(Array(e.prefix(6)), keep: 10, automatic: all, saved: [],
                                                      playing: nil, played: library.allowsAutomaticCleanup).map(\.id)
        check(Set(removed) == [e[1].id, e[2].id], "cleanup removes completed and marked-played downloads only")
        library.markShow(f.show, source: .caughtUp, now: now)
        let afterCatchUp = PodcastDownloadPlanner.toRemove([e[0], e[5]], keep: 10, automatic: all, saved: [],
                                                          playing: nil, played: library.allowsAutomaticCleanup)
        check(afterCatchUp.isEmpty, "marking a show caught up deletes no downloads")
        check(PodcastDownloadPlanner.toRemove([e[2]], keep: 10, automatic: [], saved: [], playing: nil,
                                              played: library.allowsAutomaticCleanup).isEmpty, "manual downloads stay")
        check(PodcastDownloadPlanner.toRemove([e[2]], keep: 10, automatic: all, saved: [e[2].id], playing: nil,
                                              played: library.allowsAutomaticCleanup).isEmpty, "saved downloads stay")
        // Eligibility: caught-up history is never "fresh".
        let playlists = KyroPodcastPlaylists(defaults: UserDefaults(suiteName: "kyro.161.dl.\(UUID())")!)
        playlists.reconcile(subscribed: [f.show.id], now: now.addingTimeInterval(-30 * 86_400))
        let fresh = e.filter { playlists.isNew($0, progress: library.progress[$0.id], now: now) && !library.isDone($0) }
        check(fresh.isEmpty, "caught-up episodes are not downloaded as new")
        let service = try String(contentsOfFile: "iosApp/iosApp/Kyro/Podcasts/KyroPodcastAutomationService.swift", encoding: .utf8)
        check(service.contains("played: library.allowsAutomaticCleanup") && service.contains("!library.isDone($0)"),
              "the download service uses effective status")
    }

    // MARK: Trim Silence suspension (audio dropout fix)

    private static func trimSuspended() {
        check(PodcastTrimSilence.isSuspended, "live Trim Silence is suspended")
        let saved = PodcastAudioProfile(trimSilence: .gentle, voiceBoost: true, normalize: true)
        check(saved.forPlayback == PodcastAudioProfile(trimSilence: .off, voiceBoost: true, normalize: true),
              "playback keeps Voice Boost and normalization, without rate switching")
        check(!PodcastAudioProfile(trimSilence: .standard).forPlayback.needsTap, "Trim Silence alone no longer attaches the tap")
        check(PodcastAudioPreset.matching(saved) == .enhancedVoice, "the saved preset is unchanged")
        let player = (try? String(contentsOfFile: "iosApp/iosApp/Kyro/Podcasts/KyroPodcastPlayer.swift", encoding: .utf8)) ?? ""
        check(player.contains("audioProfile(for: showID).forPlayback"), "the player applies the playback profile")
        check(player.contains("item.audioTimePitchAlgorithm = .timeDomain"), "speed processing is otherwise unchanged")
    }

    // MARK: Source contracts (SwiftUI wiring can't render here)

    private static func contracts() throws {
        let root = "iosApp/iosApp/Kyro/Podcasts/"
        func source(_ name: String) throws -> String { try String(contentsOfFile: root + name + ".swift", encoding: .utf8) }
        let browser = try source("KyroPodcastBrowser")
        check(browser.contains("askingFollowStart = true") && browser.contains("ForEach(PodcastFollowStart.allCases)"),
              "Subscribe asks where to start")
        check(PodcastFollowStart.allCases.first == .newOnly, "Only New Episodes is listed first")
        check(browser.contains("KyroPodcastListeningStatusMenu(") && browser.contains("KyroPodcastSelectableEpisodeRow"),
              "show page has status actions and multi-select")
        let settings = try source("KyroPodcastSettingsHub")
        check(settings.contains("KyroPodcastCatchUpAllRow()"), "Settings has Mark All Podcasts as Caught Up")
        let status = try source("KyroPodcastListeningStatus")
        check(status.contains("kyroPopupConfirmation(\"Mark All Podcasts as Caught Up?\""), "and it is confirmation-gated")
        check(status.contains(".popover(isPresented: $isPresented)") && status.contains("KyroPopupOptions")
              && status.contains("action?()"), "listening actions use the readable popup and run after dismissal")
        let popup = try String(contentsOfFile: "iosApp/iosApp/DesignSystem/SiloGlass.swift", encoding: .utf8)
        check(popup.contains("surface.opacity(reduceTransparency ? 1 : 0.97)")
              && popup.contains("@Environment(\\.accessibilityReduceTransparency)"),
              "popup fill is near opaque or fully opaque with Reduce Transparency")
        check(popup.contains("Button(\"Cancel\", role: .cancel) { dismiss() }")
              && popup.contains("Button(role: role)"), "cancel and destructive semantics are preserved")
        let library = try source("KyroPodcastLibrary")
        check(!library.contains("PodcastActivityStore"), "the library never writes listening statistics")
        check(try source("KyroPodcastListening").contains("cleared: kind == .markedPlayed || kind == .caughtUp"),
              "filters read the ledger")
    }
}
#endif
