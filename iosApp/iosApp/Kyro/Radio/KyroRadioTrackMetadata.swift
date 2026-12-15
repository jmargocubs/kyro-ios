#if os(iOS) || KYRO_STANDALONE_TESTS
import Foundation
import Observation

// Build 155: live song metadata for Radio.
//
// - Recently Played Songs: songs Kyro actually observed in a stream's
//   metadata or a song-level guide entry while the station played. Local
//   only, never in a settings backup, never replayable.
// - Album artwork: one bounded lookup in Apple's public iTunes Search API
//   per new song, sending only the artist and song title. A result is used
//   only when its artist and title match; otherwise the station logo stays.

// MARK: - Identity

extension KyroRadioTrack {
    /// Normalized "artist|title", the identity used for de-duplication,
    /// artwork caching and coalescing.
    var identity: String {
        KyroRadioArtworkMatcher.normalize(artist ?? "") + "|" + KyroRadioArtworkMatcher.normalize(title)
    }

    /// Unlike listening-history deduplication, display updates retain edition
    /// qualifiers: the live version must not inherit a studio album or cover.
    var displayIdentity: String {
        [artist ?? "", title].map(KyroMusicBrainz.identity).joined(separator: "|")
    }
}

struct KyroRadioMetadataIdentity: Equatable, Sendable {
    let stationID: String
    let generation: Int
    let recording: String

    init(stationID: String, generation: Int, track: KyroRadioTrack) {
        self.stationID = stationID
        self.generation = generation
        recording = track.displayIdentity
    }
}

/// Non-commercial text enrichment only. Never replace the observed artist
/// or song and never infer a release from search rank or popularity alone.
enum KyroMusicBrainz {
    struct Release: Decodable {
        let title: String
        let status: String?
    }
    struct Credit: Decodable { let name: String; let joinphrase: String? }
    struct Recording: Decodable {
        let title: String
        let credit: [Credit]?
        let releases: [Release]?
        enum CodingKeys: String, CodingKey {
            case title, releases
            case credit = "artist-credit"
        }
    }
    struct Response: Decodable {
        let count: Int
        let recordings: [Recording]
    }

    static func identity(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
                                  locale: Locale(identifier: "en_US_POSIX"))
        return folded.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    static func album(from response: Response, matching track: KyroRadioTrack) -> String? {
        guard let artist = track.artist, !artist.isEmpty, response.count <= response.recordings.count else { return nil }
        let exact = response.recordings.filter {
            identity($0.title) == identity(track.title)
                && identity($0.credit?.map { $0.name + ($0.joinphrase ?? "") }.joined() ?? "") == identity(artist)
        }
        guard !exact.isEmpty else { return nil }
        var names: [String: String] = [:]
        for recording in exact {
            let releases = (recording.releases ?? []).filter { $0.status == "Official" }
            guard !releases.isEmpty else { return nil }
            for release in releases {
                let key = identity(release.title)
                guard !key.isEmpty, key != identity(track.title) else { return nil }
                names[key] = release.title
            }
        }
        return names.count == 1 ? names.values.first : nil
    }

    static func request(for track: KyroRadioTrack) -> URLRequest? {
        guard let artist = track.artist, !artist.isEmpty, artist.count <= 160, track.title.count <= 160,
              !track.title.isEmpty else { return nil }
        func escaped(_ field: String) -> String {
            field.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        }
        var parts = URLComponents()
        parts.scheme = "https"
        parts.host = "musicbrainz.org"
        parts.path = "/ws/2/recording"
        parts.queryItems = [
            .init(name: "query", value: "recording:\"\(escaped(track.title))\" AND artist:\"\(escaped(artist))\""),
            .init(name: "fmt", value: "json"), .init(name: "limit", value: "20")
        ]
        guard let url = parts.url else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.setValue("KyroX/1.0.166 (https://github.com/jmargocubs/Kyro)", forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        return request
    }
}

actor KyroMusicBrainzClient {
    typealias Transport = @Sendable (URLRequest) async throws -> (Data, URLResponse)
    static let shared = KyroMusicBrainzClient()
    private let transport: Transport
    private let now: @Sendable () -> Date
    private var notBefore = Date.distantPast
    private var loading = false
    private var cache: [String: (expiry: Date, album: String?)] = [:]

    init(transport: Transport? = nil, now: @escaping @Sendable () -> Date = { Date() }) {
        self.transport = transport ?? { try await URLSession.shared.data(for: $0) }
        self.now = now
    }

    func album(for track: KyroRadioTrack) async -> String? {
        guard !Task.isCancelled, track.album == nil, let request = KyroMusicBrainz.request(for: track) else { return nil }
        let key = track.displayIdentity
        let time = now()
        if let cached = cache[key], time < cached.expiry { return cached.album }
        guard !loading, time >= notBefore else { return nil }
        loading = true
        notBefore = time.addingTimeInterval(2)
        defer { loading = false }
        do {
            let (data, response) = try await transport(request)
            if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                let raw = http.value(forHTTPHeaderField: "Retry-After")
                let seconds = raw.flatMap(TimeInterval.init) ?? 0
                notBefore = now().addingTimeInterval(seconds.isFinite ? max(60, seconds) : 60)
                return nil
            }
            guard !Task.isCancelled, (response as? HTTPURLResponse)?.statusCode == 200,
                  data.count <= 512_000, let result = try? JSONDecoder().decode(KyroMusicBrainz.Response.self, from: data) else { return nil }
            let album = KyroMusicBrainz.album(from: result, matching: track)
            if cache.count >= 200, let oldest = cache.min(by: { $0.value.expiry < $1.value.expiry })?.key { cache[oldest] = nil }
            cache[key] = (now().addingTimeInterval(album == nil ? 3_600 : 86_400), album)
            return album
        } catch {
            if !Task.isCancelled { notBefore = now().addingTimeInterval(60) }
            return nil
        }
    }
}

// MARK: - Recently Played Songs

/// One observed song. `artwork` is an Apple artwork address or nil; a
/// station logo is shown from the station instead, so no provider address
/// is ever stored here.
struct KyroRadioSongEntry: Codable, Equatable, Identifiable, Sendable {
    let id: UUID
    var title: String
    var artist: String?
    var album: String?
    var releaseYear: Int? = nil
    var isVisualMetadata: Bool? = nil
    let stationID: String
    let stationName: String
    /// "Internet Radio", or the IPTV music collection ("SiriusXM").
    let sourceTitle: String
    let metadataSource: KyroRadioTrack.Source
    let date: Date
    var artwork: URL?

    var identity: String { KyroRadioTrack(title: title, artist: artist).identity }

    func matches(_ query: String) -> Bool {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return true }
        return [title, artist ?? "", album ?? "", stationName, sourceTitle].contains {
            $0.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }
}

/// User-invoked links for looking up an already observed song in a streaming
/// service. Kyro makes no catalog request and shares only artist/title when
/// the listener taps one of these external links.
enum KyroRadioTrackSearchLink {
    enum Service: Sendable { case appleMusic, spotify }

    static func url(for entry: KyroRadioSongEntry, service: Service) -> URL? {
        let title = entry.title.trimmingCharacters(in: .whitespacesAndNewlines)
        let artist = entry.artist?.trimmingCharacters(in: .whitespacesAndNewlines)
        guard entry.metadataSource != .providerListing,
              !title.isEmpty, title.count <= 160,
              (artist?.count ?? 0) <= 160,
              !title.unicodeScalars.contains(where: CharacterSet.controlCharacters.contains),
              !(artist ?? "").unicodeScalars.contains(where: CharacterSet.controlCharacters.contains) else { return nil }
        let query = [artist, title].compactMap { value -> String? in
            guard let value, !value.isEmpty else { return nil }
            return value
        }.joined(separator: " ")
        guard !query.isEmpty else { return nil }

        var components = URLComponents()
        components.scheme = "https"
        switch service {
        case .appleMusic:
            components.host = "music.apple.com"
            components.path = "/us/search"
            components.queryItems = [.init(name: "term", value: query)]
        case .spotify:
            components.host = "open.spotify.com"
            let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
            guard let encodedQuery = query.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
            components.percentEncodedPath = "/search/\(encodedQuery)"
        }
        guard let url = components.url, url.scheme == "https" else { return nil }
        return url
    }
}

enum KyroRadioSongLog {
    static let limit = 500
    /// The same song on the same station within this window is one listen
    /// (a reconnect, or a station that repeats its metadata).
    static let duplicateWindow: TimeInterval = 30 * 60

    /// Whether an observation is a new listen. Compared with the newest
    /// entry for that station, so switching away and back still dedupes.
    static func isNewListen(_ track: KyroRadioTrack, stationID: String, at date: Date,
                            in entries: [KyroRadioSongEntry]) -> Bool {
        guard let last = entries.first(where: { $0.stationID == stationID }) else { return true }
        return !(last.identity == track.identity && date.timeIntervalSince(last.date) < duplicateWindow)
    }

    /// Search plus an optional source filter, newest first.
    static func filter(_ entries: [KyroRadioSongEntry], text: String, source: String?) -> [KyroRadioSongEntry] {
        entries.filter { (source == nil || $0.sourceTitle == source) && $0.matches(text) }
    }

    /// Source titles present in the log, in first-seen order.
    static func sources(_ entries: [KyroRadioSongEntry]) -> [String] {
        var seen = Set<String>()
        return entries.map(\.sourceTitle).filter { seen.insert($0).inserted }
    }
}

/// The local song log. A JSON file in Application Support; no network,
/// no backup, no widgets.
@MainActor @Observable
final class KyroRadioSongHistory {
    static let shared = KyroRadioSongHistory()

    /// Newest first.
    private(set) var entries: [KyroRadioSongEntry] = []
    @ObservationIgnored private let fileURL: URL?
    @ObservationIgnored private let now: () -> Date

    init(fileURL: URL? = KyroRadioSongHistory.defaultURL(), now: @escaping () -> Date = { Date() }) {
        self.fileURL = fileURL
        self.now = now
        if let fileURL, let data = try? Data(contentsOf: fileURL), data.count <= 2_000_000,
           let saved = try? JSONDecoder().decode([KyroRadioSongEntry].self, from: data) {
            entries = Array(saved.prefix(KyroRadioSongLog.limit))
        }
    }

    nonisolated static func defaultURL() -> URL? {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first?
            .appendingPathComponent("KyroRadio", isDirectory: true)
            .appendingPathComponent("recently-played-songs.json")
    }

    /// Records an observed song; returns the entry, or nil for a duplicate.
    @discardableResult
    func record(_ track: KyroRadioTrack, stationID: String, stationName: String, sourceTitle: String,
                confirmedVisual: Bool = false) -> KyroRadioSongEntry? {
        guard track.source != .providerListing else { return nil }
        guard track.source != .visual || confirmedVisual else { return nil }
        let date = now()
        guard KyroRadioSongLog.isNewListen(track, stationID: stationID, at: date, in: entries) else { return nil }
        var entry = KyroRadioSongEntry(id: UUID(), title: track.title, artist: track.artist, album: track.album,
                                       stationID: stationID, stationName: stationName, sourceTitle: sourceTitle,
                                       metadataSource: track.source == .visual ? .provider : track.source, date: date, artwork: nil)
        entry.releaseYear = track.releaseYear
        // Keep the stored enum readable by the prior Build 160 if the optional prototype is reverted.
        entry.isVisualMetadata = track.source == .visual ? true : nil
        entries.insert(entry, at: 0)
        if entries.count > KyroRadioSongLog.limit { entries.removeLast(entries.count - KyroRadioSongLog.limit) }
        save()
        return entry
    }

    /// Fills in matched details (artwork, and artist/title order resolved by
    /// a confident catalogue match) for an entry already recorded.
    func update(_ id: UUID, artwork: URL?, resolved: KyroRadioTrack?) {
        guard let index = entries.firstIndex(where: { $0.id == id }) else { return }
        if let artwork { entries[index].artwork = artwork }
        if let resolved {
            entries[index].title = resolved.title
            entries[index].artist = resolved.artist
            if entries[index].album == nil { entries[index].album = resolved.album }
        }
        save()
    }

    func remove(_ id: UUID) {
        entries.removeAll { $0.id == id }
        save()
    }

    func clear() {
        entries = []
        save()
    }

    /// One serial queue, so writes land in order and the newest list wins.
    private nonisolated static let writer = DispatchQueue(label: "kyro.radio.songs", qos: .utility)

    private func save() {
        guard let fileURL else { return }
        let entries = entries
        Self.writer.async {
            try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            if let data = try? JSONEncoder().encode(entries) {
                try? data.write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }
        }
    }

    /// Waits for pending writes (checks).
    nonisolated static func flush() { writer.sync {} }
}

// MARK: - Album artwork matching

/// One song from the iTunes Search API (`entity=song`).
struct KyroITunesSong: Decodable, Equatable, Sendable {
    var artistName: String?
    var trackName: String?
    var collectionName: String?
    var artworkUrl100: String?
}

struct KyroITunesSearchResponse: Decodable, Sendable {
    var results: [KyroITunesSong]
}

/// A confident match, or nothing.
struct KyroRadioArtworkMatch: Equatable, Sendable {
    let artwork: URL
    /// The song as the catalogue names it; for a guide line ("A - B") this
    /// also settles which side is the artist.
    let track: KyroRadioTrack
}

enum KyroRadioArtworkMatcher {
    /// Lowercased, accents and featured artists removed, edition notes
    /// ("Remastered 2011", "Radio Edit", "Live") dropped, punctuation folded.
    static func normalize(_ raw: String) -> String {
        var value = raw.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: nil)
        // Bracketed notes: (feat. X), [Radio Edit], (Remastered 2011).
        for (open, close) in [("(", ")"), ("[", "]")] {
            while let start = value.range(of: open), let end = value.range(of: close, range: start.upperBound..<value.endIndex) {
                value.removeSubrange(start.lowerBound..<end.upperBound)
            }
        }
        for marker in [" feat. ", " feat ", " ft. ", " ft ", " featuring ", " - remaster", " - live", " - radio edit",
                       " - single version", " - mono", " - stereo", " - edit"] {
            if let range = value.range(of: marker) { value = String(value[..<range.lowerBound]) }
        }
        value = value.replacingOccurrences(of: "&", with: " and ")
        let kept = value.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " }
        return String(kept).split(separator: " ").joined(separator: " ")
    }

    /// The lead artist: "A, B", "A & B", "A x B", "A and B" → "a".
    static func leadArtist(_ raw: String) -> String {
        let value = normalize(raw)
        for separator in [" and ", " x ", " with ", " vs "] {
            if let range = value.range(of: separator) { return String(value[..<range.lowerBound]) }
        }
        return value
    }

    static func sameArtist(_ a: String, _ b: String) -> Bool {
        let x = normalize(a), y = normalize(b)
        guard !x.isEmpty, !y.isEmpty else { return false }
        if x == y { return true }
        let lx = leadArtist(a), ly = leadArtist(b)
        return !lx.isEmpty && lx == ly
            || x.hasPrefix("the ") && String(x.dropFirst(4)) == y
            || y.hasPrefix("the ") && String(y.dropFirst(4)) == x
    }

    static func sameTitle(_ a: String, _ b: String) -> Bool {
        let x = normalize(a), y = normalize(b)
        return !x.isEmpty && x == y
    }

    /// The iTunes search term: artist and title, or the guide line.
    static func searchTerm(for track: KyroRadioTrack) -> String {
        let term = [track.artist, track.title].compactMap { $0 }.joined(separator: " ")
        return String(normalize(term).prefix(120))
    }

    /// The first result whose artist and title both match. When the track
    /// names an album, a result from that album wins. A guide line with no
    /// artist matches in either order ("Artist - Song" or "Song - Artist").
    static func best(_ results: [KyroITunesSong], for track: KyroRadioTrack) -> KyroRadioArtworkMatch? {
        var candidates: [(KyroITunesSong, KyroRadioTrack)] = []
        for song in results {
            guard let artist = song.artistName, let title = song.trackName else { continue }
            if let wanted = track.artist {
                guard sameArtist(wanted, artist), sameTitle(track.title, title) else { continue }
            } else {
                guard let (left, right) = KyroRadioTrackParser.split(track.title) else { continue }
                let forward = sameArtist(left, artist) && sameTitle(right, title)
                let reverse = sameArtist(right, artist) && sameTitle(left, title)
                guard forward || reverse else { continue }
            }
            candidates.append((song, KyroRadioTrack(title: title, artist: artist, album: track.album ?? song.collectionName,
                                                    source: track.source)))
        }
        let preferred = track.album.flatMap { album in
            candidates.first { $0.0.collectionName.map { sameTitle($0, album) } ?? false }
        } ?? candidates.first
        guard let (song, resolved) = preferred, let artwork = largeArtwork(song.artworkUrl100) else { return nil }
        return KyroRadioArtworkMatch(artwork: artwork, track: resolved)
    }

    /// `…/100x100bb.jpg` → `…/600x600bb.jpg`, https only.
    static func largeArtwork(_ raw: String?) -> URL? {
        guard let raw, var url = URL(string: raw), url.host?.hasSuffix("mzstatic.com") == true else { return nil }
        if url.scheme == "http", var parts = URLComponents(url: url, resolvingAgainstBaseURL: false) {
            parts.scheme = "https"
            url = parts.url ?? url
        }
        guard url.scheme == "https" else { return nil }
        let text = url.absoluteString.replacingOccurrences(of: "100x100bb", with: "600x600bb")
        return URL(string: text)
    }
}

// MARK: - Album artwork lookup

/// Bounded, coalesced lookups in the iTunes Search API. Only the artist and
/// song title leave the device; never a station, stream or provider address.
///
/// - One request per new song identity, and only while that song is current.
/// - At least `minimumInterval` between requests and at most
///   `maxPerMinute` a minute (Apple documents about 20); past that, the song
///   keeps the station logo.
/// - Results (matches and misses) are cached on the device, newest 300.
actor KyroRadioArtworkLookup {
    static let shared = KyroRadioArtworkLookup()

    typealias Fetch = @Sendable (URL) async throws -> Data
    static let cacheKey = "kyrox.radio.artworkCache.v1"
    static let cacheLimit = 300
    static let minimumInterval: TimeInterval = 3
    static let maxPerMinute = 15
    /// A miss is tried again after a week (the catalogue grows).
    static let missLifetime: TimeInterval = 7 * 24 * 3_600

    struct CacheEntry: Codable, Equatable, Sendable {
        var artwork: URL?
        var title: String?
        var artist: String?
        var album: String?
        var date: Date
    }

    private let fetch: Fetch
    private let defaults: UserDefaults?
    private let now: @Sendable () -> Date
    private let country: String
    private var cache: [String: CacheEntry]
    private var order: [String]
    private var inFlight: [String: Task<KyroRadioArtworkMatch?, Never>] = [:]
    private var requestDates: [Date] = []
    private(set) var networkRequests = 0

    init(fetch: Fetch? = nil, defaults: UserDefaults? = .standard, now: @escaping @Sendable () -> Date = { Date() },
         country: String = Locale.current.region?.identifier ?? "US") {
        self.fetch = fetch ?? { url in
            var request = URLRequest(url: url, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 10)
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            return data
        }
        self.defaults = defaults
        self.now = now
        self.country = country.count == 2 ? country.uppercased() : "US"
        let saved = defaults?.data(forKey: Self.cacheKey)
            .flatMap { try? JSONDecoder().decode([String: CacheEntry].self, from: $0) } ?? [:]
        cache = saved
        order = saved.sorted { $0.value.date < $1.value.date }.map(\.key)
    }

    static func searchURL(term: String, country: String) -> URL? {
        var parts = URLComponents(string: "https://itunes.apple.com/search")
        parts?.queryItems = [
            .init(name: "term", value: term), .init(name: "media", value: "music"), .init(name: "entity", value: "song"),
            .init(name: "limit", value: "10"), .init(name: "country", value: country),
        ]
        return parts?.url
    }

    /// The artwork for a song, or nil (no confident match, rate limit, offline).
    func match(for track: KyroRadioTrack) async -> KyroRadioArtworkMatch? {
        let key = track.identity
        if let cached = cache[key] {
            if let artwork = cached.artwork, let title = cached.title {
                return KyroRadioArtworkMatch(artwork: artwork, track: KyroRadioTrack(
                    title: title, artist: cached.artist, album: track.album ?? cached.album, source: track.source))
            }
            if now().timeIntervalSince(cached.date) < Self.missLifetime { return nil }
        }
        if let running = inFlight[key] { return await running.value }
        guard admitRequest() else { return nil }
        let term = KyroRadioArtworkMatcher.searchTerm(for: track)
        guard !term.isEmpty, let url = Self.searchURL(term: term, country: country) else { return nil }
        let fetch = fetch
        let task = Task<KyroRadioArtworkMatch?, Never> {
            guard let data = try? await fetch(url),
                  let response = try? JSONDecoder().decode(KyroITunesSearchResponse.self, from: data) else { return nil }
            return KyroRadioArtworkMatcher.best(response.results, for: track)
        }
        inFlight[key] = task
        networkRequests += 1
        let result = await task.value
        inFlight[key] = nil
        store(key, CacheEntry(artwork: result?.artwork, title: result?.track.title, artist: result?.track.artist,
                              album: result?.track.album, date: now()))
        return result
    }

    private func admitRequest() -> Bool {
        let current = now()
        requestDates = requestDates.filter { current.timeIntervalSince($0) < 60 }
        if let last = requestDates.last, current.timeIntervalSince(last) < Self.minimumInterval { return false }
        guard requestDates.count < Self.maxPerMinute else { return false }
        requestDates.append(current)
        return true
    }

    private func store(_ key: String, _ entry: CacheEntry) {
        cache[key] = entry
        order.removeAll { $0 == key }
        order.append(key)
        while order.count > Self.cacheLimit { cache[order.removeFirst()] = nil }
        if let data = try? JSONEncoder().encode(cache) { defaults?.set(data, forKey: Self.cacheKey) }
    }

    func clearCache() {
        cache = [:]
        order = []
        defaults?.removeObject(forKey: Self.cacheKey)
    }
}
#endif

#if os(iOS) || KYRO_STANDALONE_TESTS
/// Song details preferences, in Radio Settings and backups.
struct KyroRadioTrackPreferences: Codable, Equatable, Sendable {
    static let key = "kyrox.radio.trackPreferences.v1"
    /// Show artwork embedded by a station in its current timed song metadata.
    var artworkLookup = true
    var xmPlaylist = true
    var musicBrainz = true
    var stationService = true
    /// Keep Recently Played Songs.
    var recordSongs = true
    /// Build 159: identify songs on IPTV music channels with ShazamKit. Off by default.
    var recognizeSongs = false

    private enum CodingKeys: String, CodingKey { case artworkLookup, recordSongs, recognizeSongs, xmPlaylist, musicBrainz, stationService }

    /// Settings saved before Build 159 have no recognition field; they keep their values.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        artworkLookup = try c.decodeIfPresent(Bool.self, forKey: .artworkLookup) ?? true
        recordSongs = try c.decodeIfPresent(Bool.self, forKey: .recordSongs) ?? true
        recognizeSongs = try c.decodeIfPresent(Bool.self, forKey: .recognizeSongs) ?? false
        xmPlaylist = try c.decodeIfPresent(Bool.self, forKey: .xmPlaylist) ?? true
        musicBrainz = try c.decodeIfPresent(Bool.self, forKey: .musicBrainz) ?? true
        stationService = try c.decodeIfPresent(Bool.self, forKey: .stationService) ?? true
    }

    static func load(from defaults: UserDefaults) -> Self {
        defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(Self.self, from: $0) } ?? Self()
    }

    func save(to defaults: UserDefaults) {
        defaults.set(try? JSONEncoder().encode(self), forKey: Self.key)
    }

    var backupValue: BackupValue {
        .record(["artwork": .bool(artworkLookup), "songs": .bool(recordSongs), "recognize": .bool(recognizeSongs),
                 "xmPlaylist": .bool(xmPlaylist), "musicBrainz": .bool(musicBrainz), "stationService": .bool(stationService)])
    }

    init() {}

    /// Accepts Build 155–158 backups (no "recognize" field) and Build 159 ones.
    init?(backup value: BackupValue) {
        guard case .record(let fields) = value,
              Set(fields.keys).isSubset(of: ["artwork", "songs", "recognize", "xmPlaylist", "musicBrainz", "stationService"]),
              Set(["artwork", "songs"]).isSubset(of: fields.keys),
              case .bool(let artwork) = fields["artwork"], case .bool(let songs) = fields["songs"] else { return nil }
        artworkLookup = artwork
        recordSongs = songs
        if let field = fields["recognize"] {
            guard case .bool(let recognize) = field else { return nil }
            recognizeSongs = recognize
        }
        if let field = fields["xmPlaylist"] {
            guard case .bool(let enabled) = field else { return nil }
            xmPlaylist = enabled
        }
        if let field = fields["musicBrainz"] {
            guard case .bool(let enabled) = field else { return nil }
            musicBrainz = enabled
        }
        if let field = fields["stationService"] {
            guard case .bool(let enabled) = field else { return nil }
            stationService = enabled
        }
    }
}

@MainActor @Observable
final class KyroRadioTrackSettings {
    static let shared = KyroRadioTrackSettings()
    private(set) var preferences: KyroRadioTrackPreferences
    @ObservationIgnored private let defaults: UserDefaults
    #if os(iOS)
    @ObservationIgnored var onRecognitionChanged: (() -> Void)?
    @ObservationIgnored var onPreferencesChanged: ((KyroRadioTrackPreferences) -> Void)?
    #endif

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        preferences = .load(from: defaults)
    }

    func update(_ change: (inout KyroRadioTrackPreferences) -> Void) {
        var next = preferences
        change(&next)
        guard next != preferences else { return }
        let previous = preferences
        preferences = next
        next.save(to: defaults)
        #if os(iOS)
        if previous.recognizeSongs != next.recognizeSongs { onRecognitionChanged?() }
        onPreferencesChanged?(previous)
        #endif
    }

    func reload() {
        let previous = preferences
        preferences = .load(from: defaults)
        #if os(iOS)
        if previous.recognizeSongs != preferences.recognizeSongs { onRecognitionChanged?() }
        if previous != preferences { onPreferencesChanged?(previous) }
        #endif
    }
}
#endif
