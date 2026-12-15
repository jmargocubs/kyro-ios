#if KYRO_STANDALONE_TESTS
import Foundation

final class XMPlaylistProtocol: URLProtocol, @unchecked Sendable {
    static let lock = NSLock()
    static var paths: [String] = []
    static var directory = Data()
    static var feed = Data()
    static var feedStatus = 200
    static var directoryStatus = 200
    static var directoryTransportFailure = false
    static var date = Date()
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        let path = request.url!.path
        let (data, status, fails, date) = Self.lock.withLock {
            Self.paths.append(path)
            precondition(request.url?.host == "xmplaylist.com" && request.url?.query == nil)
            precondition(request.value(forHTTPHeaderField: "User-Agent")?.contains("KyroX") == true)
            let isDirectory = path == "/api/station"
            return (isDirectory ? Self.directory : Self.feed, isDirectory ? Self.directoryStatus : Self.feedStatus,
                    isDirectory && Self.directoryTransportFailure, Self.date)
        }
        if fails {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil,
            headerFields: ["Date": f.string(from: date), "Cache-Control": "public, max-age=120", "Retry-After": status == 429 ? "1800" : "0"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@main @MainActor
enum KyroXMPlaylistHostChecks {
    static var checks = 0
    static func check(_ value: Bool, _ label: String) {
        precondition(value, label)
        checks += 1
    }
    static func main() async throws {
        try KyroRadioPremiumPolicyHostChecks.run(check)
        let directoryData = try Data(contentsOf: URL(fileURLWithPath: "iosApp/Tests/Fixtures/XMPlaylist/stations.json"))
        let directory = try JSONDecoder().decode(KyroXMPlaylist.Directory.self, from: directoryData).results
        let expected = [("SiriusXM Hits 1", "siriusxmhits1", "2"), ("The Pulse", "thepulse", "5"),
                        ("Classic Vinyl", "classicvinyl", "26"), ("The Highway", "thehighway", "56")]
        for (name, slug, number) in expected {
            let feed = try Data(contentsOf: URL(fileURLWithPath: "iosApp/Tests/Fixtures/XMPlaylist/" + slug + ".json"))
            let plays = try JSONDecoder().decode(KyroXMPlaylist.StationPage.self, from: feed).results
            let channel = try require(KyroXMPlaylist.resolve(name: name + " Channel " + number, guideID: slug + ".us", directory: directory))
            check(channel.deeplink == slug && channel.number == number, "exact directory identity and official channel number")
            check(KyroXMPlaylist.resolve(name: name + " Ch 999", guideID: slug, directory: directory) == nil, "conflicting number rejected")
            check(KyroXMPlaylist.resolve(name: name, guideID: "not-a-guide", directory: directory)?.deeplink == slug, "exact name may resolve an unrecognized provider guide ID")
            check(KyroXMPlaylist.resolve(name: "US: Radio | " + name + " FHD", guideID: nil, directory: directory)?.deeplink == slug,
                  "decorated provider names resolve without a guide ID")
            let latest = try require(plays.compactMap { KyroXMPlaylist.date($0.timestamp) }.max())
            let now = latest.addingTimeInterval(240)
            let listing = try require(KyroXMPlaylist.listing(feed, channel: channel, now: now))
            check(listing.track.artist != nil && !listing.track.title.isEmpty && listing.start == latest, "real listing title, artist, timestamp")
            check(listing.track.source == .providerListing && listing.expires <= now.addingTimeInterval(120), "unconfirmed and short-lived")
            check(listing.track.artworkURL == nil, "listing cannot supply third-party artwork")
            check(KyroXMPlaylist.listing(feed, channel: channel, now: latest)?.start == latest, "new song adopted immediately")
            check(KyroXMPlaylist.listing(feed, channel: channel, now: latest.addingTimeInterval(179))?.start == latest, "song shorter than three minutes can display")
            check(KyroXMPlaylist.listing(feed, channel: channel, now: latest.addingTimeInterval(360)) == nil, "expired listing rejected")
            check(KyroXMPlaylist.listing(feed, channel: channel, now: latest.addingTimeInterval(-1)) == nil, "future listing rejected")
            let wrongChannel = KyroXMPlaylist.Channel(id: "wrong", name: channel.name, number: channel.number, deeplink: channel.deeplink)
            check(KyroXMPlaylist.listing(feed, channel: wrongChannel, now: now) == nil, "response channel UUID must match the resolved identity")
            let history = KyroRadioSongHistory(fileURL: nil)
            check(history.record(listing.track, stationID: "test", stationName: name, sourceTitle: "SiriusXM") == nil
                  && history.entries.isEmpty, "listing cannot enter history even via a direct caller")
            var confirmed = listing.track
            confirmed.source = .recognized
            check(history.record(confirmed, stationID: "test", stationName: name, sourceTitle: "SiriusXM") != nil, "independent audio confirmation can enter history")
        }
        check(KyroXMPlaylist.resolve(name: "The Pulse", guideID: "classicvinyl", directory: directory) == nil, "conflicting identities rejected")
        check(KyroXMPlaylist.resolve(name: "Unnamed", guideID: "SXM: Classic Vinyl.CA", directory: directory)?.deeplink == "classicvinyl", "normalized guide deeplink")
        check(KyroXMPlaylist.resolve(name: "Hits", guideID: nil, directory: directory) == nil, "no fuzzy name matching")
        check(KyroXMPlaylist.resolve(name: "The Pulse", guideID: nil, directory: directory + directory) == nil, "ambiguous directory rejected")
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let pulse = try require(directory.first { $0.deeplink == "thepulse" })
        let vinyl = try require(directory.first { $0.deeplink == "classicvinyl" })
        let mixed = try makeFeed(now: now)
        let decoded = try JSONDecoder().decode(KyroXMPlaylist.Feed.self, from: mixed)
        check(decoded.evaluate(channel: pulse, now: now).listing?.track.title == "Pulse Track",
              "feed filters other stations and unidentified plays before ranking by timestamp")
        check(decoded.evaluate(channel: vinyl, now: now).listing?.track.title == "Vinyl Track",
              "same feed supports another exact directory identity")
        check(decoded.evaluate(channel: pulse, now: now.addingTimeInterval(360)).listing == nil,
              "cached feed never makes an old song current")
        let seasonal = KyroXMPlaylist.Channel(id: "seasonal", name: "Christmas Spirit", number: "79", deeplink: "christmasspirit")
        check(KyroXMPlaylist.resolve(name: "US: Sirius XM | Christmas Spirit HD (Ch 79)", guideID: nil,
                                     directory: directory + [seasonal]) == seasonal, "visible seasonal IDs use normal exact matching")
        check(KyroXMPlaylist.resolve(name: "Christmas", guideID: nil, directory: directory + [seasonal]) == nil,
              "search aliases must not become station identity aliases")
        func response(_ status: Int, _ headers: [String: String]) -> HTTPURLResponse {
            HTTPURLResponse(url: URL(string: "https://xmplaylist.com/api/feed")!, statusCode: status, httpVersion: nil, headerFields: headers)!
        }
        check(KyroXMPlaylist.wait(response: response(200, ["Cache-Control": "public, max-age=120"]), now: now, floor: 120) == 120, "two-minute request floor")
        check(KyroXMPlaylist.wait(response: response(200, ["Cache-Control": "max-age=900", "Age": "100"]), now: now, floor: 120) == 800, "longer server caching respected")
        check(KyroXMPlaylist.wait(response: response(429, ["Retry-After": "1800"]), now: now, floor: 120) == 1800, "rate-limit backoff")
        check(KyroXMPlaylist.wait(response: nil, now: now, floor: 120) == 600, "network failure backoff")
        check(KyroXMPlaylist.freshness(response(200, ["Cache-Control": "max-age=45", "Age": "10"])) == 35, "short station cache lifetime respected")
        let refusal = "com.apple.ShazamCore-102"
        check(KyroRadioRecognitionServicePolicy.cooldown(for: refusal) == KyroRadioRecognitionServicePolicy.refusalCooldown,
              "only the observed Shazam service refusal receives a bounded cooldown")
        check(KyroRadioRecognitionServicePolicy.cooldown(for: "NSURLErrorDomain--1009") == nil,
              "offline errors are not mislabeled as a Shazam service refusal")
        var cooldown = KyroRadioRecognitionServiceCooldown()
        cooldown.suspend(code: refusal, now: now)
        check(cooldown.activeDiagnostic(now: now.addingTimeInterval(30)) == refusal,
              "a service refusal pauses repeat requests while preserving its diagnostic")
        check(cooldown.activeDiagnostic(now: now.addingTimeInterval(KyroRadioRecognitionServicePolicy.refusalCooldown)) == nil,
              "Shazam recognition can retry after the bounded cooldown expires")
        let privateError = NSError(domain: "com.apple.ShazamCore", code: 102, userInfo: [
            NSUnderlyingErrorKey: NSError(domain: "NSURLErrorDomain", code: -1009,
                                          userInfo: [NSLocalizedDescriptionKey: "https://private.example/token"]),
            NSLocalizedDescriptionKey: "private stream detail"
        ])
        check(KyroRadioRecognitionDiagnostic.code(privateError) == "com.apple.ShazamCore-102;underlying=NSURLErrorDomain--1009",
              "Station Info receives only sanitized error domains/codes, never localized details or URLs")
        let songEntry = KyroRadioSongEntry(id: UUID(), title: "Song & One", artist: "Artist / Band", album: nil,
            releaseYear: nil, isVisualMetadata: nil, stationID: "provider-channel-secret", stationName: "Private Station",
            sourceTitle: "SiriusXM", metadataSource: .icy, date: now, artwork: nil)
        let appleMusicLink = try require(KyroRadioTrackSearchLink.url(for: songEntry, service: .appleMusic))
        let appleMusicComponents = try require(URLComponents(url: appleMusicLink, resolvingAgainstBaseURL: false))
        check(appleMusicLink.scheme == "https" && appleMusicLink.host == "music.apple.com"
              && appleMusicComponents.queryItems?.first(where: { $0.name == "term" })?.value == "Artist / Band Song & One",
              "Apple Music lookup is a user-invoked HTTPS search for observed artist/title only")
        let spotifyLink = try require(KyroRadioTrackSearchLink.url(for: songEntry, service: .spotify))
        check(spotifyLink.scheme == "https" && spotifyLink.host == "open.spotify.com"
              && URLComponents(url: spotifyLink, resolvingAgainstBaseURL: false)?.percentEncodedPath.contains("%2F") == true
              && URLComponents(url: spotifyLink, resolvingAgainstBaseURL: false)?.percentEncodedPath.contains("%26") == true
              && !spotifyLink.absoluteString.contains("provider-channel-secret")
              && !spotifyLink.absoluteString.contains("Private Station"),
              "Spotify link safely encodes the observed search text and excludes station/provider identifiers")
        let unconfirmedSong = KyroRadioSongEntry(id: UUID(), title: "Listed Song", artist: "Listed Artist", album: nil,
            releaseYear: nil, isVisualMetadata: nil, stationID: "station", stationName: "Station", sourceTitle: "SiriusXM",
            metadataSource: .providerListing, date: now, artwork: nil)
        check(KyroRadioTrackSearchLink.url(for: unconfirmedSong, service: .appleMusic) == nil
              && KyroRadioTrackSearchLink.url(for: unconfirmedSong, service: .spotify) == nil,
              "unconfirmed provider listing metadata cannot become a third-party search suggestion")
        let invalidSong = KyroRadioSongEntry(id: UUID(), title: "\n", artist: "Artist", album: nil,
            releaseYear: nil, isVisualMetadata: nil, stationID: "station", stationName: "Station", sourceTitle: "SiriusXM",
            metadataSource: .icy, date: now, artwork: nil)
        check(KyroRadioTrackSearchLink.url(for: invalidSong, service: .spotify) == nil,
              "empty/control-only song metadata produces no external link")
        XMPlaylistProtocol.directory = directoryData
        XMPlaylistProtocol.feed = try makeFeed(now: Date())
        for status in [200, 429] {
            XMPlaylistProtocol.lock.withLock { XMPlaylistProtocol.paths = []; XMPlaylistProtocol.feedStatus = status }
            let config = URLSessionConfiguration.ephemeral
            config.protocolClasses = [XMPlaylistProtocol.self]
            let session = URLSession(configuration: config)
            let client = KyroXMPlaylistClient(session: session)
            let first = await client.current(name: "The Pulse", guideID: "thepulse")
            let switched = await client.current(name: "Classic Vinyl", guideID: "classicvinyl")
            let paths = XMPlaylistProtocol.lock.withLock { XMPlaylistProtocol.paths }
            check(paths == ["/api/station", "/api/feed"], "station switch cannot bypass the global request deadline")
            check(status == 200 ? switched.listing?.track.title == "Vinyl Track" : switched.reason == "backoff",
                  "station switch reuses shared feed only when it is fresh")
            check(first.delay >= (status == 429 ? 1799 : 119), "client enforces server not-before time")
            session.finishTasksAndInvalidate()
        }
        try await checkDirectoryLifecycle(directoryData: directoryData)
        print("XMPlaylist: \(checks) checks passed; recorded public responses cover Hits 1, The Pulse, Classic Vinyl and The Highway. No audio/listing synchronization claimed.")
        if CommandLine.arguments.contains("--live") { try await checkLive() }
    }

    static func checkDirectoryLifecycle(directoryData: Data) async throws {
        let start = Date()
        func set(_ elapsed: TimeInterval, directory: Data? = nil, transport: Bool = false) {
            XMPlaylistProtocol.lock.withLock {
                XMPlaylistProtocol.date = start.addingTimeInterval(elapsed)
                XMPlaylistProtocol.feedStatus = 200
                XMPlaylistProtocol.directory = directory ?? directoryData
                XMPlaylistProtocol.directoryTransportFailure = transport
            }
        }
        XMPlaylistProtocol.lock.withLock {
            XMPlaylistProtocol.paths = []
        }
        set(0)
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [XMPlaylistProtocol.self]
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        let client = KyroXMPlaylistClient(session: session, now: {
            XMPlaylistProtocol.lock.withLock { XMPlaylistProtocol.date }
        })
        _ = await client.current(name: "The Pulse", guideID: nil)
        set(150)
        _ = await client.current(name: "Classic Vinyl", guideID: nil)
        set(300)
        _ = await client.current(name: "The Pulse", guideID: nil)
        check(XMPlaylistProtocol.lock.withLock { XMPlaylistProtocol.paths } ==
            ["/api/station", "/api/feed", "/api/feed", "/api/feed"],
            "first launch and switches reuse directory beyond old two-minute cutoff")
        set(86_401, directory: Data("{}".utf8))
        let malformed = await client.current(name: "The Pulse", guideID: nil)
        check(malformed.reason != "directory_unavailable", "malformed HTTP 200 preserves last valid directory")
        set(86_550)
        _ = await client.current(name: "The Pulse", guideID: nil)
        check(XMPlaylistProtocol.lock.withLock { XMPlaylistProtocol.paths.filter { $0 == "/api/station" }.count } == 2,
              "malformed directory backoff prevents immediate retry")
        set(87_002, transport: true)
        let transport = await client.current(name: "The Pulse", guideID: nil)
        check(transport.reason != "directory_unavailable", "transport failure preserves last valid directory")
        set(87_603)
        _ = await client.current(name: "The Pulse", guideID: nil)
        check(XMPlaylistProtocol.lock.withLock { XMPlaylistProtocol.paths.filter { $0 == "/api/station" }.count } == 4,
              "both failures retry after ten minutes instead of a day")
    }

    static func checkLive() async throws {
        let client = KyroXMPlaylistClient(log: { print("live \($0) \($1)") })
        let first = await client.current(name: "The Pulse", guideID: "thepulse")
        print("live first reason=\(first.reason) delay=\(Int(min(first.delay, 86_400)))")
        check(["eligible", "expired", "future", "invalid_track", "no_channel_play"].contains(first.reason),
              "live first launch must resolve the real directory and validate the shared feed")
        let again = await client.current(name: "The Pulse", guideID: "thepulse")
        check(again.reason == first.reason || again.reason == "backoff", "live same station reuses data or obeys pacing")
        let switched = await client.current(name: "Classic Vinyl", guideID: "classicvinyl")
        check(["eligible", "expired", "future", "invalid_track", "no_channel_play", "backoff"].contains(switched.reason),
              "live station switch uses a fresh cached feed or waits for the shared deadline")
    }
    static func makeFeed(now: Date) throws -> Data {
        let iso = ISO8601DateFormatter()
        func play(_ channel: String?, _ title: String, age: TimeInterval) -> [String: Any] {
            var value: [String: Any] = ["timestamp": iso.string(from: now.addingTimeInterval(-age)),
                                        "track": ["title": title, "artists": ["Fixture Artist"]]]
            if let channel { value["channelId"] = channel }
            return value
        }
        return try JSONSerialization.data(withJSONObject: ["results": [
            play("classicvinyl", "Vinyl Track", age: 5),
            play(nil, "Unidentified Track", age: 2),
            play("thepulse", "Pulse Track", age: 15),
            play("thepulse", "Older Track", age: 50)
        ]])
    }
    enum Failure: Error { case missingFixtureValue }
    static func require<T>(_ value: T?) throws -> T {
        guard let value else { throw Failure.missingFixtureValue }
        return value
    }
}
#endif
