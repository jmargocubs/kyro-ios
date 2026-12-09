#if os(iOS) || KYRO_STANDALONE_TESTS
import Foundation

/// Public, cached broadcast listings, not evidence of what an IPTV relay is playing.
/// See https://xmplaylist.com/docs. No station URL or account data leaves the device.
enum KyroXMPlaylist {
    struct Channel: Decodable, Equatable, Sendable {
        let id: String
        let name: String
        let number: String
        let deeplink: String
        var genres: [String]? = nil
        var shortDescription: String? = nil
    }
    struct Directory: Decodable { let results: [Channel] }
    struct Play: Decodable, Sendable {
        struct Track: Decodable, Sendable { let title: String; let artists: [String] }
        let channelId: String?
        let timestamp: String
        let track: Track
    }
    struct StationPage: Decodable { let channel: Channel; let results: [Play] }
    struct Feed: Decodable {
        let results: [Play]

        func evaluate(channel: Channel, now: Date) -> Evaluation {
            let slug = channel.deeplink.lowercased()
            return KyroXMPlaylist.evaluate(plays: results.filter { $0.channelId?.lowercased() == slug },
                                            channel: channel, now: now)
        }
    }
    struct Listing: Sendable {
        let track: KyroRadioTrack
        let start: Date
        let expires: Date
    }

    static let feedFloor: TimeInterval = 120
    private static let brands: Set<String> = ["siriusxm", "sirius", "xm", "sxm", "radio"]
    private static let regions: Set<String> = ["us", "usa", "ca", "uk", "en"]
    private static let quality: Set<String> = ["hd", "fhd", "sd", "uhd", "4k", "hevc", "raw", "backup"]
    private static let channelAnnotation = try? NSRegularExpression(pattern: #"(?i)(?:\bch(?:annel)?\.?\s*|#)(\d{1,4})\b"#)

    static func key(_ value: String) -> String {
        var words = KyroMusicClassifier.tokens(value).filter { !brands.contains($0) }
        while words.count > 1, let first = words.first, regions.contains(first) { words.removeFirst() }
        while words.count > 1, let last = words.last, quality.contains(last) { words.removeLast() }
        return words.joined()
    }

    /// Exact directory identity only. IPTV channel indices are NOT SiriusXM channel numbers.
    /// An explicit "Channel 5" / "Ch 5" / "#5" in the name must agree with the directory.
    static func resolve(name: String, guideID: String?, directory: [Channel]) -> Channel? {
        let regex = channelAnnotation
        let range = NSRange(name.startIndex..., in: name)
        let numbers = regex?.matches(in: name, range: range).compactMap { match -> Int? in
            Range(match.range(at: 1), in: name).flatMap { Int(name[$0]) }
        } ?? []
        guard Set(numbers).count <= 1 else { return nil }
        let cleanName = regex?.stringByReplacingMatches(in: name, range: range, withTemplate: "") ?? name
        let guide = guideID?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        // Stable UUIDs and slugs come first. Provider punctuation/region decorations
        // are considered only if there is no exact directory identifier.
        let exactGuide = directory.filter { $0.deeplink.lowercased() == guide || $0.id.lowercased() == guide }
        let guideKey = guide.map { key($0.replacingOccurrences(of: #"\.(us|ca|uk)$"#, with: "", options: .regularExpression)) }
        let byGuide = exactGuide.isEmpty ? directory.filter { key($0.deeplink) == guideKey } : exactGuide
        let nameKey = key(cleanName)
        let byName = nameKey.isEmpty ? [] : directory.filter { key($0.name) == nameKey || key($0.deeplink) == nameKey }
        // Conflicting explicit identities are not resolved by preferring one guess.
        if let first = byGuide.first, !byName.isEmpty, !byName.contains(first) { return nil }
        let matches = byGuide.isEmpty ? byName : byGuide
        guard matches.count == 1, let channel = matches.first,
              !channel.id.isEmpty, !channel.deeplink.isEmpty, Int(channel.number) != nil,
              numbers.first == nil || numbers.first == Int(channel.number) else { return nil }
        return channel
    }

    static func date(_ value: String) -> Date? {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f.date(from: value) ?? ISO8601DateFormatter().date(from: value)
    }

    struct Evaluation {
        let listing: Listing?
        let reason: String
        var age: Int? = nil
    }

    /// This is the broadcaster's latest listing, not a measurement of relay playback.
    static func evaluate(_ data: Data, channel: Channel, now: Date) -> Evaluation {
        guard data.count <= 4_000_000, let page = try? JSONDecoder().decode(StationPage.self, from: data) else {
            return .init(listing: nil, reason: "station_decode")
        }
        guard page.channel.id == channel.id, page.channel.deeplink.lowercased() == channel.deeplink.lowercased(),
              page.channel.number == channel.number else { return .init(listing: nil, reason: "channel_mismatch") }
        return evaluate(plays: page.results.filter { $0.channelId == nil || $0.channelId?.lowercased() == channel.deeplink.lowercased() },
                        channel: channel, now: now)
    }

    private static func evaluate(plays: [Play], channel: Channel, now: Date) -> Evaluation {
        let dated = plays.compactMap { play -> (Play, Date)? in
            guard let start = date(play.timestamp) else { return nil }
            return (play, start)
        }
        guard let newest = dated.max(by: { $0.1 < $1.1 }) else { return .init(listing: nil, reason: "no_channel_play") }
        let age = now.timeIntervalSince(newest.1)
        guard (0..<360).contains(age) else {
            return .init(listing: nil, reason: age < 0 ? "future" : "expired", age: Int(age.rounded(.down)))
        }
        guard var track = KyroRadioTrackParser.timed(title: newest.0.track.title,
                    artist: newest.0.track.artists.joined(separator: ", "), album: nil, stationName: channel.name),
              track.artist != nil else { return .init(listing: nil, reason: "invalid_track", age: Int(age)) }
        track.source = .providerListing
        return .init(listing: Listing(track: track, start: newest.1,
                                     expires: min(newest.1.addingTimeInterval(360), now.addingTimeInterval(120))),
                     reason: "eligible", age: Int(age))
    }

    static func listing(_ data: Data, channel: Channel, now: Date) -> Listing? {
        evaluate(data, channel: channel, now: now).listing
    }

    static func httpDate(_ value: String?) -> Date? {
        guard let value else { return nil }
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "EEE, dd MMM yyyy HH:mm:ss zzz"
        return f.date(from: value)
    }

    static func freshness(_ response: HTTPURLResponse) -> TimeInterval {
        let fields = (response.value(forHTTPHeaderField: "Cache-Control") ?? "").lowercased().split(separator: ",")
        let maxAge = fields.compactMap { field -> Double? in
            let pair = field.trimmingCharacters(in: .whitespaces).split(separator: "=", maxSplits: 1)
            guard pair.count == 2, pair[0] == "max-age",
                  let value = Double(pair[1].replacingOccurrences(of: "\"", with: "")), value.isFinite, value >= 0 else { return nil }
            return value
        }.max() ?? 0
        let age = Double(response.value(forHTTPHeaderField: "Age") ?? "0") ?? .infinity
        guard age.isFinite, age >= 0 else { return 0 }
        return max(0, maxAge - age)
    }

    /// Honor cache freshness and both Retry-After formats; failures never cause a tight loop.
    static func wait(response: HTTPURLResponse?, now: Date, floor: TimeInterval, accepted: Bool = true) -> TimeInterval {
        guard let response else { return 600 }
        func seconds(_ text: String?) -> Double? {
            guard let text, let value = Double(text), value.isFinite, value >= 0 else { return nil }
            return value
        }
        let cache = response.value(forHTTPHeaderField: "Cache-Control")?.lowercased() ?? ""
        let ages = cache.split(separator: ",").compactMap { field -> Double? in
            let parts = field.trimmingCharacters(in: .whitespaces).split(separator: "=", maxSplits: 1)
            guard parts.count == 2, parts[0] == "max-age" else { return nil }
            return seconds(parts[1].replacingOccurrences(of: "\"", with: ""))
        }
        let age = seconds(response.value(forHTTPHeaderField: "Age")) ?? 0
        let retry = response.value(forHTTPHeaderField: "Retry-After")
        let retrySeconds = seconds(retry) ?? httpDate(retry)?.timeIntervalSince(now) ?? 0
        return max(response.statusCode == 200 && accepted ? floor : 600, (ages.max() ?? 0) - age, retrySeconds)
    }
}

/// One shared recent-play feed, only while a SiriusXM station is playing. No background catalog scan,
/// older-page crawl, second IPTV reader, credentials, or persistent storage.
actor KyroXMPlaylistClient {
    #if os(iOS)
    static let shared = KyroXMPlaylistClient(log: { event, details in
        KyroLifecycleJournal.record("radio", "xm_" + event, details)
    })
    #endif
    struct Result: Sendable {
        let listing: KyroXMPlaylist.Listing?
        let delay: TimeInterval
        let reason: String
    }
    private var directory: [KyroXMPlaylist.Channel]?
    private var directoryValidUntil = Date.distantPast
    private var directoryRetry = Date.distantPast
    private var directoryFallbackUntil = Date.distantPast
    private var directoryLoading = false
    private var feedCache: (feed: KyroXMPlaylist.Feed, usableUntil: Date)?
    private var nextFeedRequest = Date.distantPast
    private var feedLoading = false
    private let session: URLSession
    private let now: @Sendable () -> Date
    private let log: @Sendable (String, String) -> Void

    init(session: URLSession = .init(configuration: .ephemeral), now: @escaping @Sendable () -> Date = { Date() },
         log: @escaping @Sendable (String, String) -> Void = { _, _ in }) {
        self.session = session
        self.now = now
        self.log = log
    }

    func current(name: String, guideID: String?) async -> Result {
        guard !Task.isCancelled else { return .init(listing: nil, delay: 120, reason: "cancelled") }
        guard let channels = await readDirectory() else {
            return .init(listing: nil, delay: max(10, delay(until: directoryRetry)), reason: "directory_unavailable")
        }
        guard !Task.isCancelled else { return .init(listing: nil, delay: 120, reason: "cancelled") }
        guard let channel = KyroXMPlaylist.resolve(name: name, guideID: guideID, directory: channels) else {
            log("identity", "unresolved")
            return .init(listing: nil, delay: 120, reason: "identity_unresolved")
        }
        guard channel.deeplink.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }) else {
            return .init(listing: nil, delay: 600, reason: "invalid_slug")
        }
        log("identity", "resolved")
        let result = await readFeed(channel)
        guard !Task.isCancelled else { return .init(listing: nil, delay: delay(until: nextFeedRequest), reason: "cancelled") }
        log("track", "reason=\(result.reason) age_s=\(result.age.map(String.init) ?? "unknown")")
        return .init(listing: result.listing, delay: delay(until: nextFeedRequest), reason: result.reason)
    }

    // A cached response may be reused midway through the global request interval.
    // Wake at the remaining deadline, not another full interval after that cache hit.
    private func delay(until deadline: Date) -> TimeInterval { max(1, deadline.timeIntervalSince(now())) }

    func directoryForSearch() async -> [KyroXMPlaylist.Channel]? { await readDirectory() }

    private func readDirectory() async -> [KyroXMPlaylist.Channel]? {
        let time = now()
        if let directory, time < directoryValidUntil {
            log("cache", "directory=hit")
            return directory
        }
        guard !directoryLoading, time >= directoryRetry else {
            let fallback = time < directoryFallbackUntil ? directory : nil
            log("cache", "directory=\(directoryLoading ? "in_flight" : "backoff") fallback=\(fallback != nil)")
            return fallback
        }
        directoryLoading = true
        defer { directoryLoading = false }
        let response = await fetch("/api/station", kind: "directory")
        guard !Task.isCancelled else { return nil }
        let accepted = response.reason == "ok"
            ? response.data.flatMap { try? JSONDecoder().decode(KyroXMPlaylist.Directory.self, from: $0) }?.results : nil
        let valid = accepted?.isEmpty == false
        let received = now()
        let wait = KyroXMPlaylist.wait(response: response.http, now: received, floor: 86_400, accepted: valid)
        directoryRetry = received.addingTimeInterval(wait)
        let fallback = received < directoryFallbackUntil ? directory : nil
        log("cache", "directory=\(valid ? "accepted" : response.reason == "ok" ? "directory_decode" : response.reason) delay_s=\(Int(min(wait, 86_400))) fallback=\(!valid && fallback != nil)")
        guard valid, let accepted else { return fallback }
        // Server no-store still wins; the current lookup can use the response.
        directory = response.noStore ? nil : accepted
        directoryValidUntil = directoryRetry
        directoryFallbackUntil = directoryValidUntil.addingTimeInterval(86_400)
        return accepted
    }

    private func readFeed(_ channel: KyroXMPlaylist.Channel) async -> KyroXMPlaylist.Evaluation {
        let time = now()
        if let feedCache, time < feedCache.usableUntil {
            log("cache", "feed=hit")
            return feedCache.feed.evaluate(channel: channel, now: time)
        }
        guard !feedLoading, time >= nextFeedRequest else {
            let reason = feedLoading ? "in_flight" : "backoff"
            log("cache", "feed=\(reason) delay_s=\(Int(min(delay(until: nextFeedRequest), 86_400)))")
            return .init(listing: nil, reason: reason)
        }
        feedLoading = true
        defer { feedLoading = false }
        nextFeedRequest = time.addingTimeInterval(KyroXMPlaylist.feedFloor)
        let response = await fetch("/api/feed", kind: "feed")
        // Preserve a server deadline even if listening moved to another station.
        guard !Task.isCancelled || response.http != nil else { return .init(listing: nil, reason: "cancelled") }
        let received = now()
        let feed = response.data.flatMap { try? JSONDecoder().decode(KyroXMPlaylist.Feed.self, from: $0) }
        let wait = KyroXMPlaylist.wait(response: response.http, now: received, floor: KyroXMPlaylist.feedFloor, accepted: feed != nil)
        nextFeedRequest = max(nextFeedRequest, received.addingTimeInterval(wait))
        let freshness = response.http.map(KyroXMPlaylist.freshness) ?? 0
        if !response.noStore, freshness > 0, let feed {
            feedCache = (feed, received.addingTimeInterval(freshness))
        } else {
            feedCache = nil
        }
        log("cache", "feed=\(feedCache == nil ? "not_stored" : "stored") delay_s=\(Int(min(wait, 86_400)))")
        return feed?.evaluate(channel: channel, now: received)
            ?? .init(listing: nil, reason: response.reason == "ok" ? "feed_decode" : response.reason)
    }

    private struct Response {
        var data: Data? = nil
        var http: HTTPURLResponse? = nil
        var noStore = false
        let reason: String
    }

    private func fetch(_ path: String, kind: String) async -> Response {
        var request = URLRequest(url: URL(string: "https://xmplaylist.com" + path)!)
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.timeoutInterval = 10
        request.setValue("KyroX-personal-radio/1.0 (xmplaylist integration)", forHTTPHeaderField: "User-Agent")
        let received: (Data, URLResponse)
        do {
            received = try await session.data(for: request)
        } catch {
            let error = error as NSError
            log("http", "endpoint=\(kind) error=\(error.domain == NSURLErrorDomain ? "url" : "other"):\(error.code)")
            return .init(reason: Task.isCancelled ? "cancelled" : "transport")
        }
        guard let http = received.1 as? HTTPURLResponse else {
            log("http", "endpoint=\(kind) non_http")
            return .init(reason: "non_http")
        }
        let cacheControl = http.value(forHTTPHeaderField: "Cache-Control")?.lowercased() ?? ""
        let age = Double(http.value(forHTTPHeaderField: "Age") ?? "0") ?? .infinity
        let clockOK = KyroXMPlaylist.httpDate(http.value(forHTTPHeaderField: "Date"))
            .map { abs($0.timeIntervalSince(now())) <= 300 } ?? false
        let reason: String
        if http.statusCode != 200 { reason = "http_status" }
        else if !clockOK { reason = "server_clock" }
        else if received.0.count > 4_000_000 { reason = "body_size" }
        else if !age.isFinite || age < 0 ||
                    (kind == "directory" ? KyroXMPlaylist.freshness(http) <= 0 : age > 120) { reason = "response_age" }
        else { reason = "ok" }
        log("http", "endpoint=\(kind) status=\(http.statusCode) reason=\(reason)")
        return .init(data: reason == "ok" ? received.0 : nil, http: http,
                     noStore: cacheControl.contains("no-store"), reason: reason)
    }
}
#endif
