#if KYRO_STANDALONE_TESTS
import Foundation

@main @MainActor
enum KyroBuild18RadioHostChecks {
    static func main() async throws {
        await search()
        ownership()
        try await metadata()
        try await outage()
    }

    static func search() async {
        let query = KyroRadioSearch.Query("Christmas")
        let rows = [
            ("Christmas", []), ("US: Radio Jolly Christmas FHD", []), ("Navidad", []),
            ("Holly", ["Holiday Hits"]), ("Sports Extra", ["News"])
        ]
        let ranks = rows.map { KyroRadioSearch.TextIndex(name: $0.0, metadata: $0.1).rank(query) }
        precondition(ranks == [0, 2, 4, 5, nil], "name before seasonal alias before genre")
        precondition(KyroRadioSearch.TextIndex(name: "USA: Radio Café HD", metadata: []).rank(.init("Cafe")) == 0)
        precondition(KyroRadioSearch.TextIndex(name: "Rhythm & Blues", metadata: []).rank(.init("rhythm and blues")) == 0)
        precondition(KyroRadioSearch.isPossibleMusic(name: "Christmas Classics", category: "Other"))
        precondition(!KyroRadioSearch.isPossibleMusic(name: "Christmas Classics", category: "Movies"))
        precondition(!KyroRadioSearch.isPossibleMusic(name: "Country Concerts", category: "Other"))
        let page = KyroRadioSearch.page(Array(0..<27_000)) { $0 == 26_999 ? 0 : 5 }
        precondition(page.total == 27_000 && page.items.count == 300 && page.items.first == 26_999 && page.items.last == 298)
        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return KyroRadioSearch.page(Array(0..<2_000)) { _ in 0 }
        }
        let cancelledPage = await cancelled.value
        precondition(cancelledPage.total == 0)

        // Same matcher and 26,880 synthetic text rows for both timings. The
        // comparison isolates reusable preparation, not the prior SQLite query.
        let input = (0..<26_880).map { i in
            ("US: Rádio Station \(i) FHD", i.isMultiple(of: 7) ? "Holiday Music" : "Regional FM")
        }
        let clock = ContinuousClock()
        let start = clock.now
        let prepared = input.map { KyroRadioSearch.TextIndex(name: $0.0, metadata: [$0.1]) }
        let preparation = start.duration(to: clock.now)
        var uncached: [Duration] = [], cached: [Duration] = []
        for _ in 0..<7 {
            let a = clock.now
            let first = KyroRadioSearch.page(input) {
                KyroRadioSearch.TextIndex(name: $0.0, metadata: [$0.1]).rank(query)
            }
            uncached.append(a.duration(to: clock.now))
            let b = clock.now
            let second = KyroRadioSearch.page(Array(prepared.indices)) { prepared[$0].rank(query) }
            cached.append(b.duration(to: clock.now))
            precondition(first.total == second.total && first.items.map(\.0) == second.items.map { input[$0].0 })
        }
        print("Radio search (26,880 synthetic rows, median 7): prepare \(preparation); per-query uncached \(uncached.sorted()[3]); prepared \(cached.sorted()[3])")
    }

    static func ownership() {
        final class Owner {}
        let radio = Owner(), live = Owner(), video = Owner(), podcast = Owner(), book = Owner()
        let claims = KyroPlaybackExclusivity()
        var stopped = 0
        var unrelated = 0
        claims.register(radio, source: .radio) { stopped += 1 }
        claims.register(video, source: .video) { unrelated += 1 }
        claims.register(live, source: .liveTV) { unrelated += 1 }
        claims.register(podcast, source: .podcast) { unrelated += 1 }
        claims.register(book, source: .audiobook) { unrelated += 1 }
        precondition(stopped == 0 && unrelated == 0, "registering while browsing does not interrupt playback")
        claims.yieldRadio(to: video)
        precondition(stopped == 1 && unrelated == 0, "autoplay yields only Radio")
        claims.begin(live, source: .liveTV) // Sports uses the same session owner.
        claims.begin(video, source: .video) // Movie and episode play.
        claims.begin(podcast, source: .podcast)
        precondition(stopped == 4)

        var player = KyroRadioPlaybackMachine()
        _ = player.play(.init(id: "A", name: "A", streamURL: URL(string: "https://example.invalid/a")!))
        let old = player.generation
        _ = player.play(.init(id: "B", name: "B", streamURL: URL(string: "https://example.invalid/b")!))
        player.playerStarted(generation: old)
        precondition(player.state != .playing, "late start from the first station cannot advance the second")
    }

    static func metadata() async throws {
        let track = KyroRadioTrack(title: "Bright Lights", artist: "The Performers")
        func snapshot(_ album: String, extra: String = "", recording: String = "Bright Lights") -> Data {
            Data("""
            {"count":1,"recordings":[{"title":"\(recording)","score":100,"artist-credit":[{"name":"The Performers"}],
              "releases":[{"title":"\(album)","status":"Official"}\(extra)]}]}
            """.utf8)
        }
        func match(_ data: Data) throws -> String? {
            KyroMusicBrainz.album(from: try JSONDecoder().decode(KyroMusicBrainz.Response.self, from: data), matching: track)
        }
        let fixture = snapshot("North Star")
        let good = try match(fixture)
        let ambiguous = try match(snapshot("North Star", extra: #",{"title":"Greatest Hits","status":"Official"}"#))
        let cover = try match(snapshot("North Star", recording: "Bright Lights (Live)"))
        precondition(good == "North Star" && ambiguous == nil && cover == nil)
        let live = KyroRadioTrack(title: "Bright Lights (Live)", artist: "The Performers")
        precondition(track.identity == live.identity && track.displayIdentity != live.displayIdentity)
        let old = KyroRadioMetadataIdentity(stationID: "A", generation: 1, track: track)
        precondition(old != .init(stationID: "B", generation: 2, track: track))
        precondition(old != .init(stationID: "A", generation: 3, track: track), "A → B → A cannot reuse a late cover even for the same song")
        precondition(old != .init(stationID: "A", generation: 1, track: live), "live edition cannot receive a studio cover")

        let client = KyroMusicBrainzClient(transport: { request in
            precondition(request.url?.host == "musicbrainz.org")
            return (fixture, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        })
        let first = await client.album(for: track)
        let cached = await client.album(for: track) // Rate floor would block this if it missed the cache.
        let suppressed = await client.album(for: live)
        precondition(first == "North Star" && cached == first && suppressed == nil)

        let delayed = KyroMusicBrainzClient(transport: { request in
            // Simulate transport delivering a result after cancellation.
            withUnsafeCurrentTask { $0?.cancel() }
            return (fixture, HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: nil)!)
        })
        let late = await Task { await delayed.album(for: track) }.value
        precondition(late == nil)
        var preferences = KyroRadioTrackPreferences()
        preferences.xmPlaylist = false
        preferences.musicBrainz = false
        preferences.stationService = false
        precondition(KyroRadioTrackPreferences(backup: preferences.backupValue) == preferences)
    }

    static func outage() async throws {
        let defaults = UserDefaults(suiteName: "kyro.build18.\(UUID())")!
        let client = KyroRadioBrowserClient(transport: { request in
            (Data(), HTTPURLResponse(url: request.url!, statusCode: 503, httpVersion: nil, headerFields: ["Retry-After": "90"])!)
        }, defaults: defaults, cacheDirectory: nil, shuffle: { $0 })
        for query in ["Christmas", "Jazz"] {
            var search = KyroRadioQuery()
            search.text = query
            do {
                _ = try await client.stations(search, offset: 0)
                preconditionFailure("outage is not an empty search")
            } catch KyroRadioBrowserError.serviceUnavailable {}
        }
        let count = await client.sentRequests.count
        precondition(count == 2, "one mirror discovery and one unique station request; outage suppresses the second query")
        print("Radio metadata matching/cache/cancellation, playback ownership and Radio Browser outage fixtures passed.")
    }
}
#endif
