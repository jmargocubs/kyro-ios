#if os(iOS) || KYRO_PODCAST_HOST_TESTS
import Foundation

final class PodcastRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        guard let next = PodcastAddress.url(request.url?.absoluteString),
              response.url?.scheme != "https" || next.scheme == "https",
              task.countOfBytesReceived < 1024 * 1024 else {
            completionHandler(nil); return
        }
        var request = request
        request.url = next
        if response.url != next {
            request.setValue(nil, forHTTPHeaderField: "If-None-Match")
            request.setValue(nil, forHTTPHeaderField: "If-Modified-Since")
        }
        completionHandler(request)
    }

    static func configuration(wifiOnly: Bool = false) -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 25
        configuration.timeoutIntervalForResource = 60
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        configuration.allowsCellularAccess = !wifiOnly
        return configuration
    }
}

struct PodcastHTTP: Sendable {
    static let shared = Self()
    private let session = URLSession(configuration: PodcastRedirects.configuration(), delegate: PodcastRedirects(), delegateQueue: nil)

    func get(_ request: URLRequest, limit: Int) async throws -> (Data, HTTPURLResponse) {
        guard PodcastAddress.url(request.url?.absoluteString) != nil else { throw PodcastError.invalidURL }
        let (bytes, response) = try await session.bytes(for: request)
        defer { bytes.task.cancel() }
        guard let http = response as? HTTPURLResponse,
              PodcastAddress.url(http.url?.absoluteString) != nil else { throw PodcastError.unavailable }
        if http.statusCode == 304 { return (Data(), http) }
        if http.statusCode == 401 || http.statusCode == 403 { throw PodcastError.restrictedFeed }
        guard http.statusCode == 200 else { throw PodcastError.unavailable }
        guard response.expectedContentLength <= Int64(limit) else { throw PodcastError.tooLarge }
        var data = Data()
        data.reserveCapacity(min(max(0, Int(response.expectedContentLength)), limit))
        for try await byte in bytes {
            guard data.count < limit else { throw PodcastError.tooLarge }
            data.append(byte)
            if data.count.isMultiple(of: 16_384) { try Task.checkCancellation() }
        }
        return (data, http)
    }
}

struct PodcastDiscovery {
    struct Result: Identifiable, Sendable {
        var id: String { appleID ?? feed?.absoluteString ?? title }
        let appleID: String?
        let feed: URL?
        let title: String
        let publisher: String
        let artwork: URL?
        let appleLink: URL?
        var opening: PodcastShowOpeningRequest {
            .init(title: title, artwork: artwork, feed: feed, appleID: appleID, fromDirectory: true)
        }
    }

    private struct Response: Decodable {
        struct Item: Decodable {
            let feedUrl, collectionName, artistName, artworkUrl100, collectionViewUrl: String?
            let collectionId, trackId: Int64?
        }
        let results: [Item]
    }

    static func request(term: String, country: String) -> URLRequest? {
        let term = String(term.trimmingCharacters(in: .whitespacesAndNewlines).prefix(160))
        guard term.count >= 2 else { return nil }
        let storefront = country.uppercased()
        var components = URLComponents(string: "https://itunes.apple.com/search")!
        components.queryItems = [
            .init(name: "term", value: term), .init(name: "country", value: storefront.count == 2 ? storefront : "US"),
            .init(name: "media", value: "podcast"), .init(name: "entity", value: "podcast"),
            .init(name: "limit", value: "25"), .init(name: "explicit", value: "Yes")
        ]
        return components.url.map { URLRequest(url: $0) }
    }

    static func decode(_ data: Data) throws -> [Result] {
        var seenFeeds = Set<URL>()
        var seenIDs = Set<String>()
        return try JSONDecoder().decode(Response.self, from: data).results.prefix(25).compactMap { item in
            let feed = PodcastAddress.url(item.feedUrl)
            let appleID = (item.collectionId ?? item.trackId).flatMap { $0 > 0 ? String($0) : nil }
            guard (feed != nil || appleID != nil), let title = item.collectionName, !title.isEmpty,
                  appleID.map({ !seenIDs.contains($0) }) ?? true,
                  feed.map({ !seenFeeds.contains($0) }) ?? true else { return nil }
            if let appleID { seenIDs.insert(appleID) }
            if let feed { seenFeeds.insert(feed) }
            let appleLink = PodcastAddress.url(item.collectionViewUrl).flatMap {
                $0.scheme == "https" && $0.host == "podcasts.apple.com" ? $0 : nil
            }
            return .init(appleID: appleID, feed: feed, title: title, publisher: item.artistName ?? "",
                         artwork: appleLink == nil ? nil : PodcastAddress.url(item.artworkUrl100), appleLink: appleLink)
        }
    }
}

/// An immutable destination. Resolving RSS never changes the selected route.
struct PodcastShowOpeningRequest: Hashable, Identifiable, Sendable {
    let title: String
    let artwork: URL?
    let feed: URL?
    let appleID: String?
    let fromDirectory: Bool
    var id: Self { self }

    func resolve(lookup: (String) async throws -> URL?,
                 load: (URL, Bool) async throws -> PodcastShow) async throws -> PodcastShow {
        try Task.checkCancellation()
        if let feed {
            do {
                let show = try await load(feed, fromDirectory)
                try Task.checkCancellation()
                return show
            } catch {
                try Task.checkCancellation()
                // A stale search URL may differ from Apple's current lookup.
                guard let appleID, let replacement = try? await lookup(appleID), replacement != feed else {
                    try Task.checkCancellation()
                    throw error
                }
                try Task.checkCancellation()
                let show = try await load(replacement, fromDirectory)
                try Task.checkCancellation()
                return show
            }
        }
        guard let appleID else { throw PodcastError.noPublicFeed }
        let address = try await lookup(appleID)
        try Task.checkCancellation()
        guard let address else { throw PodcastError.noPublicFeed }
        let show = try await load(address, fromDirectory)
        try Task.checkCancellation()
        return show
    }
}

/// Manual searches are cached and coalesced. No network traffic until submitted.
actor PodcastDirectory {
    static let shared = PodcastDirectory()
    private var cache: [URL: (Date, [PodcastDiscovery.Result])] = [:]
    private var lastRequest: Date?
    private var lastSlot: Date?
    private let jobs = PodcastRequests<URL, [PodcastDiscovery.Result]>()

    func search(_ term: String, country: String) async throws -> [PodcastDiscovery.Result] {
        guard let request = PodcastDiscovery.request(term: term, country: country), let url = request.url else { return [] }
        let now = Date()
        if let recent = cache[url], now.timeIntervalSince(recent.0) < 600 { return recent.1 }
        return try await jobs.run(url) { [self] in try await perform(request, key: url) }
    }

    private func perform(_ request: URLRequest, key: URL) async throws -> [PodcastDiscovery.Result] {
        let now = Date()
        let slot = max(now, (lastSlot ?? .distantPast).addingTimeInterval(3.2))
        guard slot.timeIntervalSince(now) < 10 else { throw PodcastError.unavailable }
        lastSlot = slot
        try await Task.sleep(for: .seconds(max(0, slot.timeIntervalSinceNow)))
        // Waking late must not make scheduled requests burst together.
        while let lastRequest, Date().timeIntervalSince(lastRequest) < 3.2 {
            try await Task.sleep(for: .seconds(max(0, 3.2 + lastRequest.timeIntervalSinceNow)))
        }
        try Task.checkCancellation()
        lastRequest = Date()
        let (data, _) = try await PodcastHTTP.shared.get(request, limit: 768 * 1024)
        let results = try PodcastDiscovery.decode(data)
        if cache.count >= 40, let oldest = cache.min(by: { $0.value.0 < $1.value.0 })?.key { cache[oldest] = nil }
        cache[key] = (Date(), results)
        return results
    }
}

/// A cancelled screen stops waiting immediately. Shared work is cancelled only
/// when its last waiter leaves; an old operation cannot complete a new one.
actor PodcastRequests<Key: Hashable & Sendable, Value: Sendable> {
    private struct Entry {
        let id: UUID
        let task: Task<Void, Never>
        var waiters: [UUID: CheckedContinuation<Value, Error>]
    }
    private var entries: [Key: Entry] = [:]

    func run(_ key: Key, operation: @escaping @Sendable () async throws -> Value) async throws -> Value {
        let waiter = UUID()
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                guard !Task.isCancelled else { continuation.resume(throwing: CancellationError()); return }
                if entries[key] != nil {
                    entries[key]?.waiters[waiter] = continuation
                    return
                }
                let id = UUID()
                let task = Task {
                    let result: Result<Value, Error>
                    do { result = .success(try await operation()) } catch { result = .failure(error) }
                    finish(key, id: id, with: result)
                }
                entries[key] = Entry(id: id, task: task, waiters: [waiter: continuation])
            }
        } onCancel: {
            Task { await self.cancel(key, waiter: waiter) }
        }
    }

    private func finish(_ key: Key, id: UUID, with result: Result<Value, Error>) {
        guard entries[key]?.id == id, let entry = entries.removeValue(forKey: key) else { return }
        for waiter in entry.waiters.values { waiter.resume(with: result) }
    }

    private func cancel(_ key: Key, waiter: UUID) {
        entries[key]?.waiters.removeValue(forKey: waiter)?.resume(throwing: CancellationError())
        if entries[key]?.waiters.isEmpty == true { entries.removeValue(forKey: key)?.task.cancel() }
    }
}

struct PodcastFeedCache: Codable, Sendable {
    let address: URL
    let fetched: Date
    let etag: String?
    let modified: String?
    let show: PodcastShow
    let episodes: [PodcastEpisode]
    var documentAddress: URL? = nil
    /// Build 144: 2 when notes kept paragraphs and links (Build 143 parser).
    /// Older caches are refetched once in full; episode IDs do not change.
    /// Build 153: 3 when episode artwork includes podcast:images and Media RSS.
    var notesFormat: Int? = nil
    /// A 304 confirms the old body, but must not postpone full checks forever.
    var bodyFetched: Date? = nil
    static let notesFormat = 3

    func isFresh(for url: URL, maxAge: TimeInterval, now: Date = Date()) -> Bool {
        address == url && (0..<maxAge).contains(now.timeIntervalSince(fetched))
    }

    /// Fresh and parsed with the current notes format; only then is a fetch skipped.
    func isUsable(for url: URL, maxAge: TimeInterval, now: Date = Date()) -> Bool {
        notesFormat == Self.notesFormat && isFresh(for: url, maxAge: maxAge, now: now)
    }
}

actor PodcastFeedService {
    static let shared = PodcastFeedService()
    typealias Transport = @Sendable (URLRequest, Int) async throws -> (Data, HTTPURLResponse)
    private let transport: Transport
    private struct RequestKey: Hashable, Sendable {
        let url: URL
        let etag: String?
        let modified: String?
        let force: Bool
    }
    private let requests = PodcastRequests<RequestKey, Response>()

    init(transport: @escaping Transport = { try await PodcastHTTP.shared.get($0, limit: $1) }) {
        self.transport = transport
    }
    struct Chapters: Decodable {
        struct Chapter: Decodable, Identifiable {
            let startTime: Double
            let title: String?
            var id: Double { startTime }
        }
        let chapters: [Chapter]
    }
    struct Response: Sendable {
        let data: Data
        let status: Int
        let address: URL
        let etag: String?
        let modified: String?
    }

    func load(_ show: PodcastShow, cached: PodcastFeedCache?, maxAge: TimeInterval,
              force: Bool = false) async throws -> PodcastFeedCache {
        if !force, let cached, cached.isUsable(for: show.feed, maxAge: maxAge) { return cached }
        // Validators belong to a specific representation, not the subscribed
        // redirect URL or another path served by the same CDN.
        let now = Date()
        let bodyAge = cached?.bodyFetched.map { now.timeIntervalSince($0) }
        let fullCheck = force || (cached != nil && bodyAge.map { !(0..<(48 * 3600)).contains($0) } != false)
        let validators = cached.flatMap { cache -> PodcastFeedCache? in
            guard !fullCheck, cache.address == show.feed, (cache.documentAddress ?? cache.address) == show.feed,
                  cache.notesFormat == PodcastFeedCache.notesFormat,
                  cache.etag != nil || cache.modified != nil else { return nil }
            return cache
        }
        var response = try await request(show.feed, validators: validators, force: fullCheck)
        try Task.checkCancellation()
        if response.status == 304 {
            if let validators, response.address == show.feed {
                return .init(address: validators.address, fetched: Date(), etag: response.etag ?? validators.etag,
                             modified: response.modified ?? validators.modified, show: validators.show,
                             episodes: validators.episodes, documentAddress: response.address, notesFormat: validators.notesFormat,
                             bodyFetched: validators.bodyFetched)
            }
            // An unconditional 304 cannot validate the local body. Only retry
            // once, and never give that body a newer success timestamp.
            if !fullCheck { response = try await request(show.feed, validators: nil, force: true) }
            guard response.status == 200 else { throw PodcastError.unavailable }
        }
        var feed = try PodcastFeed.parse(response.data, at: response.address, showID: show.id)
        var resolved = response
        var canonical = show.feed
        // Follow one explicit migration only after the target is verified to be
        // a related podcast. Unreachable or invalid targets leave the old feed intact.
        if let migration = feed.migration, migration != resolved.address,
           resolved.address.scheme != "https" || migration.scheme == "https",
           let next = try? await request(migration, validators: nil, force: fullCheck),
           let successor = try? PodcastFeed.parse(next.data, at: next.address, showID: show.id),
           successor.show.title.caseInsensitiveCompare(feed.show.title) == .orderedSame ||
                !Set(successor.episodes.map(\.id)).isDisjoint(with: feed.episodes.map(\.id)) {
            feed = successor
            resolved = next
            canonical = migration
        }
        try Task.checkCancellation()
        var current = feed.show
        // Redirects can be temporary and can return expiring CDN addresses.
        // Keep the subscribed URL until the publisher declares a migration.
        current.feed = canonical
        // Retain the original directory-discovered address, not a redirect or
        // a publisher's potentially personalized migration target.
        current.portableFeed = show.portableFeed
        let previous = Dictionary((cached?.episodes ?? []).map { ($0.media, $0.id) },
                                  uniquingKeysWith: { first, _ in first })
        let incoming = Set(feed.episodes.map(\.id))
        let incomingEpisodes = feed.episodes.map { episode in
            guard let known = previous[episode.media], known != episode.id, !incoming.contains(known) else { return episode }
            var stable = episode
            stable.id = known
            return stable
        }
        // Update in place by identity and keep the recent archive when a feed
        // rolls over. Saved/queued/history entries and progress live separately.
        let ids = Set(incomingEpisodes.map(\.id))
        let media = Set(incomingEpisodes.map(\.media))
        let combined = incomingEpisodes + (cached?.episodes ?? []).filter { !ids.contains($0.id) && !media.contains($0.media) }
        let episodes = combined.count <= PodcastFeed.episodeLimit ? combined : Array(combined.sorted {
            ($0.published ?? .distantPast) > ($1.published ?? .distantPast)
        }.prefix(PodcastFeed.episodeLimit))
        let fetched = Date()
        return .init(address: canonical, fetched: fetched, etag: resolved.etag,
                     modified: resolved.modified, show: current, episodes: episodes,
                     documentAddress: resolved.address, notesFormat: PodcastFeedCache.notesFormat, bodyFetched: fetched)
    }

    private func request(_ url: URL, validators: PodcastFeedCache?, force: Bool) async throws -> Response {
        let key = RequestKey(url: url, etag: validators?.etag, modified: validators?.modified, force: force)
        return try await requests.run(key) { [transport] in
            var request = URLRequest(url: url, cachePolicy: force ? .reloadIgnoringLocalCacheData : .useProtocolCachePolicy)
            if force { request.setValue("no-cache", forHTTPHeaderField: "Cache-Control") }
            request.setValue(key.etag, forHTTPHeaderField: "If-None-Match")
            request.setValue(key.modified, forHTTPHeaderField: "If-Modified-Since")
            let (data, response) = try await transport(request, PodcastFeed.byteLimit)
            guard let address = PodcastAddress.url(response.url?.absoluteString) else { throw PodcastError.invalidURL }
            guard response.statusCode == 200 || response.statusCode == 304 else { throw PodcastError.unavailable }
            return .init(data: data, status: response.statusCode, address: address,
                         etag: response.value(forHTTPHeaderField: "ETag"),
                         modified: response.value(forHTTPHeaderField: "Last-Modified"))
        }
    }

    func chapters(at url: URL) async throws -> [Chapters.Chapter] {
        let (data, _) = try await PodcastHTTP.shared.get(URLRequest(url: url), limit: 512 * 1024)
        var seen = Set<Double>()
        return try JSONDecoder().decode(Chapters.self, from: data).chapters.prefix(500)
            .filter { $0.startTime.isFinite && $0.startTime >= 0 && seen.insert($0.startTime).inserted }
            .sorted { $0.startTime < $1.startTime }
    }
}

struct PodcastRefreshRetry {
    private var failedAt: [String: Date] = [:]

    func isDue(_ id: String, now: Date) -> Bool {
        guard let last = failedAt[id] else { return true }
        return !(0..<900).contains(now.timeIntervalSince(last))
    }

    mutating func failed(_ id: String, at time: Date) { failedAt[id] = time }
    mutating func succeeded(_ id: String) { failedAt[id] = nil }
}
#endif
