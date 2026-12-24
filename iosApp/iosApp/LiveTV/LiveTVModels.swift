import Foundation
import CryptoKit
import Observation

struct LiveTVProvider: Codable, Hashable, Identifiable, Sendable {
    let id: UUID
    var name: String
    var channelCount: Int
    var lastRefreshed: Date?
    var kind: LiveTVProviderKind = .m3u
    var allowedOutputFormats: [String] = []
    /// Nil means the provider predates persisted import completeness metadata.
    var catalogWasTruncated: Bool?
    /// Build 165: the Xtream panel's clock from `server_info`, refreshed with the account. Nil for
    /// M3U and for providers not refreshed since Build 165.
    var panelClock: LiveTVPanelClock?

    private enum CodingKeys: String, CodingKey { case id, name, channelCount, lastRefreshed, kind, allowedOutputFormats, catalogWasTruncated, panelClock }

    init(id: UUID, name: String, channelCount: Int, lastRefreshed: Date?, kind: LiveTVProviderKind = .m3u, allowedOutputFormats: [String] = [], catalogWasTruncated: Bool? = nil) {
        self.id = id
        self.name = name
        self.channelCount = channelCount
        self.lastRefreshed = lastRefreshed
        self.kind = kind
        self.allowedOutputFormats = Self.normalizedOutputFormats(allowedOutputFormats)
        self.catalogWasTruncated = catalogWasTruncated
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        channelCount = try values.decodeIfPresent(Int.self, forKey: .channelCount) ?? 0
        lastRefreshed = try values.decodeIfPresent(Date.self, forKey: .lastRefreshed)
        kind = try values.decodeIfPresent(LiveTVProviderKind.self, forKey: .kind) ?? .m3u
        allowedOutputFormats = Self.normalizedOutputFormats((try? values.decode([String].self, forKey: .allowedOutputFormats)) ?? [])
        catalogWasTruncated = try values.decodeIfPresent(Bool.self, forKey: .catalogWasTruncated)
        panelClock = try? values.decodeIfPresent(LiveTVPanelClock.self, forKey: .panelClock)
    }

    static func normalizedOutputFormats(_ formats: [String]) -> [String] {
        Array(Set(formats.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".")) }
            .filter { ["m3u8", "ts"].contains($0) })).sorted()
    }

    static func == (lhs: Self, rhs: Self) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

enum LiveTVCatalogStatus: String, Equatable, Sendable {
    case complete = "Complete"
    case truncated = "Truncated at import limit"
    case unknown = "Unknown"

    init(truncated: Bool?) {
        switch truncated {
        case .some(true): self = .truncated
        case .some(false): self = .complete
        case .none: self = .unknown
        }
    }
}

struct LiveTVBrowserFilters: Equatable, Sendable {
    var query: String = ""
    var category: String?
    var favoritesOnly = false

    static func search(query: String) -> Self { Self(query: query) }
    static let favorites = Self(favoritesOnly: true)
    static func category(_ category: String) -> Self { Self(category: category) }
    static let channels = Self()
}

/// The guide context captured immediately before its fixed search control opens. Search results
/// can change the row list, but clearing or dismissing search must return to this exact filter and
/// scroll position rather than the position of the temporary result set.
struct LiveTVGuideSearchRestoration: Equatable, Sendable {
    let category: String?
    let favoritesOnly: Bool
    let offsetX: Double
    let offsetY: Double
    let query: String

    init(category: String?, favoritesOnly: Bool, offsetX: Double, offsetY: Double, query: String) {
        self.category = category
        self.favoritesOnly = favoritesOnly
        self.offsetX = Self.safeOffset(offsetX)
        self.offsetY = Self.safeOffset(offsetY)
        self.query = query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Closing or clearing search returns to the pre-search guide, not to a temporary result
    /// query. Category and Favorites remain part of that browsing context.
    var dismissedFilters: LiveTVBrowserFilters {
        LiveTVBrowserFilters(category: category, favoritesOnly: favoritesOnly)
    }

    private static func safeOffset(_ value: Double) -> Double {
        guard value.isFinite, value >= 0 else { return 0 }
        return min(value, 10_000_000)
    }
}

enum LiveTVHomeErrorPresentation {
    /// Import/playback errors remain a separate, visible status even when cached channels make
    /// the browser itself ready. Nil is the only hidden state.
    static func message(_ errorMessage: String?) -> String? { errorMessage }
}

/// What the Favorites destination shows. Resolved from values the browser already holds, so the
/// empty state never flashes while the first filtering pass for the screen is still running.
enum LiveTVFavoritesState: Equatable {
    /// The catalog isn't ready (setup, loading, failed, or no channels); the browser status says why.
    case unavailable
    /// The first pass for the current filters is still running.
    case loading
    case empty
    case populated(Int)

    static let emptyDescription = "Tap the star next to any channel to add it to Favorites."

    static func resolve(contentState: LiveTVChannelListContentState, visibleCount: Int,
                        isSearching: Bool) -> Self {
        guard case .ready = contentState else { return .unavailable }
        if visibleCount > 0 { return .populated(visibleCount) }
        return isSearching ? .loading : .empty
    }
}

enum LiveTVHomeHeaderAction: CaseIterable, Hashable {
    case search
    case guide
    case settings

    func activate(search: () -> Void, guide: () -> Void, settings: () -> Void) {
        switch self {
        case .search: search()
        case .guide: guide()
        case .settings: settings()
        }
    }
}

enum LiveTVProviderKind: String, Codable, Sendable {
    case m3u
    case xtream
}

struct LiveTVSourceConfiguration: Codable, Equatable, Sendable {
    var playlistURL: String?
    var xmltvURL: String?
    var kind: LiveTVProviderKind = .m3u
    var serverURL: String?
    var username: String?
    var password: String?

    private enum CodingKeys: String, CodingKey { case playlistURL, xmltvURL, kind, serverURL, username, password }

    init(playlistURL: String?, xmltvURL: String?, kind: LiveTVProviderKind = .m3u,
         serverURL: String? = nil, username: String? = nil, password: String? = nil) {
        self.playlistURL = playlistURL
        self.xmltvURL = xmltvURL
        self.kind = kind
        self.serverURL = serverURL
        self.username = username
        self.password = password
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        playlistURL = try values.decodeIfPresent(String.self, forKey: .playlistURL)
        xmltvURL = try values.decodeIfPresent(String.self, forKey: .xmltvURL)
        kind = try values.decodeIfPresent(LiveTVProviderKind.self, forKey: .kind) ?? .m3u
        serverURL = try values.decodeIfPresent(String.self, forKey: .serverURL)
        username = try values.decodeIfPresent(String.self, forKey: .username)
        password = try values.decodeIfPresent(String.self, forKey: .password)
    }
}

struct LiveTVChannel: Hashable, Identifiable, Sendable {
    let id: String
    let guideID: String?
    let name: String
    let streamURL: URL
    let logoURL: URL?
    let category: String
    var streamID: Int? = nil
    var musicPlayback: LiveTVMusicPlayback = .standard
    /// Build 165: the provider's advertised archive, set at import. Catalog reads leave it nil;
    /// the player asks the catalog for one channel's archive when it needs it.
    var archive: LiveTVArchiveSupport? = nil
}

/// Visibility is a discovery projection, not an import, history, or favorite mutation.
enum LiveTVCategoryVisibility {
    static func includes(_ channel: LiveTVChannel, hidden: Set<String>) -> Bool {
        !hidden.contains(channel.category)
    }

    /// Catalog queries use the same exact category names as the in-memory projection. UTF-8
    /// hex literals keep arbitrary provider text out of the SQL grammar and use no bind slots.
    static func sqlExclusion(_ hidden: Set<String>) -> String {
        guard !hidden.isEmpty else { return "" }
        let values = hidden.sorted().map { name in
            let hex = name.utf8.map { String(format: "%02x", $0) }.joined()
            return "CAST(X'\(hex)' AS TEXT)"
        }.joined(separator: ",")
        return " AND i.category NOT IN (\(values))"
    }
}

enum LiveTVMusicPlayback: String, Codable, Hashable, Sendable {
    case standard, videoWithAudioFallback, audioOnly

    func canFallBack(after failure: LiveTVPlaybackFailure, detail: String?) -> Bool {
        self == .videoWithAudioFallback && failure == .audioUnavailable
            && detail?.split(separator: " ").first == "audioBridgeProducedNoOutput"
    }
}

/// The list blocks only when there are no channels to browse; refresh failures become banners
/// whenever a usable cached or live catalog is present.
enum LiveTVChannelListContentState: Equatable, Sendable {
    case setup
    case loading
    case failed(String)
    case noChannels
    case ready

    static func resolve(hasProviders: Bool, isLoading: Bool, errorMessage: String?, channelCount: Int) -> Self {
        guard hasProviders else { return .setup }
        if channelCount > 0 { return .ready }
        if isLoading { return .loading }
        if let errorMessage { return .failed(errorMessage) }
        return .noChannels
    }
}

struct LiveTVProgram: Hashable, Identifiable, Sendable {
    let id: String
    let channelID: String
    let title: String
    let startsAt: Date
    let endsAt: Date
    var summary: String? = nil
    var host: String? = nil

    func isCurrent(at date: Date = .now) -> Bool { startsAt <= date && date < endsAt }

    func progress(at date: Date) -> Double {
        let duration = endsAt.timeIntervalSince(startsAt)
        return duration > 0 ? min(1, max(0, date.timeIntervalSince(startsAt) / duration)) : 0
    }
}

struct LiveTVProgrammeSchedule {
    let current: LiveTVProgram?
    let upcoming: [LiveTVProgram]

    init(current: LiveTVProgram?, candidates: [LiveTVProgram], at date: Date) {
        self.current = current.flatMap { $0.isCurrent(at: date) ? $0 : nil }
        let earliest = self.current?.endsAt ?? date
        var seen = Set<String>()
        let ordered = candidates.filter { $0.startsAt > date && $0.startsAt >= earliest && $0.endsAt > $0.startsAt }
            .sorted { $0.startsAt < $1.startsAt }
        var next: [LiveTVProgram] = []
        for program in ordered where seen.insert(program.id).inserted {
            next.append(program)
            if next.count == 3 { break }
        }
        upcoming = next
    }
}

extension LiveTVProgram {
    init(_ program: EPGProgram) {
        self.init(id: program.id, channelID: program.channelID, title: program.title,
                  startsAt: program.start, endsAt: program.end, summary: program.summary)
    }
}

struct LiveTVProgramPair: Equatable {
    let current: LiveTVProgram?
    let next: LiveTVProgram?
}

/// Small, deterministic view selections used by the Live TV home. Inputs are already resolved
/// against the active provider, so this layer never reaches across catalogs or starts I/O.
enum LiveTVHomeSelection {
    static func hero(from recentlyWatched: [LiveTVChannel]) -> LiveTVChannel? { recentlyWatched.first }
    static func lineup(from favorites: [LiveTVChannel], limit: Int = 12) -> [LiveTVChannel] {
        Array(favorites.prefix(max(0, limit)))
    }
    static func recents(from recentlyWatched: [LiveTVChannel], limit: Int = 10) -> [LiveTVChannel] {
        Array(recentlyWatched.prefix(max(0, limit)))
    }
    static func categories(from categories: [String], limit: Int = 8) -> [String] {
        Array(categories.prefix(max(0, limit)))
    }
}

enum LiveTVChannelFiltering {
    static func filter(
        _ channels: [LiveTVChannel],
        query: String,
        category: String?,
        favoritesOnly: Bool,
        favoriteIDs: Set<String>
    ) -> [LiveTVChannel] {
        channels.filter { channel in
            (!favoritesOnly || favoriteIDs.contains(channel.id))
                && (category == nil || category == channel.category)
                && (query.isEmpty || channel.name.localizedStandardContains(query)
                    || channel.category.localizedStandardContains(query))
        }
    }

    static func grouped(
        _ channels: [LiveTVChannel], query: String, category: String?, favoritesOnly: Bool,
        favoriteIDs: Set<String>
    ) -> [String: [LiveTVChannel]] {
        searchResults(channels, query: query, category: category, favoritesOnly: favoritesOnly,
                      favoriteIDs: favoriteIDs, includeGroups: true).groups
    }

    static func searchResults(
        _ channels: [LiveTVChannel], query: String, category: String?, favoritesOnly: Bool,
        favoriteIDs: Set<String>, includeGroups: Bool
    ) -> LiveTVChannelSearchResults {
        var groups: [String: [LiveTVChannel]] = [:]
        var matches: [LiveTVChannel] = []
        var categoryOrder: [String] = []
        var seenCategories = Set<String>()
        for (index, channel) in channels.enumerated() {
            if index.isMultiple(of: 256), Task.isCancelled {
                return LiveTVChannelSearchResults(groups: [:], matches: [], orderedCategories: [])
            }
            guard (!favoritesOnly || favoriteIDs.contains(channel.id)),
                  (category == nil || category == channel.category),
                  (query.isEmpty || channel.name.localizedStandardContains(query)
                    || channel.category.localizedStandardContains(query)) else { continue }
            if includeGroups {
                groups[channel.category, default: []].append(channel)
                if seenCategories.insert(channel.category).inserted { categoryOrder.append(channel.category) }
            } else {
                matches.append(channel)
            }
        }
        return LiveTVChannelSearchResults(groups: groups, matches: matches, orderedCategories: categoryOrder)
    }
}

struct LiveTVChannelSearchResults: Sendable {
    let groups: [String: [LiveTVChannel]]
    let matches: [LiveTVChannel]
    let orderedCategories: [String]
}

@MainActor
@Observable
final class LiveTVChannelSearchModel {
    private(set) var groups: [String: [LiveTVChannel]] = [:]
    private(set) var matches: [LiveTVChannel] = []
    private(set) var orderedCategories: [String] = []
    private(set) var resultCount = 0
    /// True from a pass being scheduled until its results land or the model is cancelled, so a
    /// screen can tell "no results yet" from "no results".
    private(set) var isSearching = false
    private var generation = 0
    private var debounceTask: Task<Void, Never>?
    private var worker: Task<LiveTVChannelSearchResults, Never>?
    /// Last query accepted by `update`. Nil after `cancel`, so the next pass is a fresh population.
    private var scheduledQuery: String?
    /// True only while a non-empty query edit is waiting. Category changes and the first population leave this false.
    private(set) var isDebouncingTextInput = false
    /// Text-input delay. Tests replace this so a reintroduced category sleep is recorded instead of waiting on the clock.
    @ObservationIgnored
    var waitForTextInput: @MainActor (Duration) async -> Void = { duration in
        try? await Task.sleep(for: duration)
    }

    func update(channels: [LiveTVChannel], query: String, category: String?, favoritesOnly: Bool,
                favoriteIDs: Set<String>, debounce: Duration = .milliseconds(180), includeGroups: Bool = true) {
        generation += 1
        let current = generation
        isSearching = true
        debounceTask?.cancel()
        worker?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        // A non-empty query edit keeps the debounce. Clearing the field is not a keystroke: the
        // empty query, including one paired with a new category, starts immediately. The value is
        // stored before any wait, so a following category change also starts immediately. The first
        // population, a repeated query, favorites, and a catalog refresh start immediately too.
        let textEdited = scheduledQuery != nil && scheduledQuery != trimmed && !trimmed.isEmpty
        scheduledQuery = trimmed
        let snapshots = (channels, trimmed, category, favoritesOnly, favoriteIDs, includeGroups)
        let wait: Duration = textEdited ? debounce : .zero
        isDebouncingTextInput = wait > .zero
        debounceTask = Task {
            if wait > .zero {
                await waitForTextInput(wait)
                guard !Task.isCancelled, current == generation else { return }
                isDebouncingTextInput = false
            }
            guard !Task.isCancelled, current == generation else { return }
            let work = Task.detached(priority: .userInitiated) {
                LiveTVChannelFiltering.searchResults(snapshots.0, query: snapshots.1, category: snapshots.2,
                                                     favoritesOnly: snapshots.3, favoriteIDs: snapshots.4,
                                                     includeGroups: snapshots.5)
            }
            guard !Task.isCancelled, current == generation else {
                work.cancel()
                return
            }
            worker = work
            let results = await work.value
            guard !Task.isCancelled, current == generation else { return }
            groups = results.groups
            matches = results.matches
            orderedCategories = results.orderedCategories
            resultCount = snapshots.5
                ? results.groups.values.reduce(0) { $0 + $1.count }
                : results.matches.count
            worker = nil
            isSearching = false
        }
    }

    func cancel() {
        generation += 1
        debounceTask?.cancel()
        worker?.cancel()
        debounceTask = nil
        worker = nil
        scheduledQuery = nil
        isDebouncingTextInput = false
        isSearching = false
        groups = [:]
        matches = []
        orderedCategories = []
        resultCount = 0
    }

    func waitForCurrentSearch() async { await debounceTask?.value }
}

enum LiveTVError: LocalizedError, Equatable {
    case invalidConfiguration
    case keychainUnavailable
    case responseTooLarge
    case providerRejected
    case noChannels
    case invalidPlaylist
    case invalidXtreamResponse
    case authenticationFailed
    case accountExpired

    var errorDescription: String? {
        switch self {
        case .invalidConfiguration: "Enter a valid HTTP or HTTPS playlist URL."
        case .keychainUnavailable: "The provider configuration could not be saved securely."
        case .responseTooLarge: "The playlist or guide is larger than the supported import limit."
        case .providerRejected: "The provider could not be reached. Check the playlist address and try again."
        case .noChannels: "No valid channels were found in this playlist."
        case .invalidPlaylist: "The playlist format could not be read."
        case .invalidXtreamResponse: "The provider returned an unsupported response. Check the account settings and try again."
        case .authenticationFailed: "The provider rejected these account credentials. Check them and try again."
        case .accountExpired: "This provider account is inactive or expired."
        }
    }
}

struct XtreamAccountResponse: Decodable, Sendable {
    struct UserInfo: Decodable, Sendable {
        let auth: Int?
        let status: String?
        let expDate: String?
        let allowedOutputFormats: [String]?
        enum CodingKeys: String, CodingKey { case auth, status; case expDate = "exp_date"; case allowedOutputFormats = "allowed_output_formats" }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            auth = try? c.decode(Int.self, forKey: .auth)
            status = try? c.decode(String.self, forKey: .status)
            expDate = try? c.decode(String.self, forKey: .expDate)
            allowedOutputFormats = try? c.decode([String].self, forKey: .allowedOutputFormats)
        }
    }
    /// Build 165: the panel's clock. Every field is optional; panels omit or rename them.
    struct ServerInfo: Decodable, Sendable {
        let timezone: String?
        let timestampNow: Int?
        let timeNow: String?
        enum CodingKeys: String, CodingKey { case timezone; case timestampNow = "timestamp_now"; case timeNow = "time_now" }
        init(timezone: String?, timestampNow: Int?, timeNow: String?) {
            self.timezone = timezone
            self.timestampNow = timestampNow
            self.timeNow = timeNow
        }
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            timezone = try? c.decode(String.self, forKey: .timezone)
            timestampNow = (try? c.decode(XtreamFlexibleInt.self, forKey: .timestampNow))?.value
            timeNow = try? c.decode(String.self, forKey: .timeNow)
        }
    }
    let userInfo: UserInfo?
    let serverInfo: ServerInfo?
    enum CodingKeys: String, CodingKey { case userInfo = "user_info"; case serverInfo = "server_info" }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        userInfo = try c.decodeIfPresent(UserInfo.self, forKey: .userInfo)
        serverInfo = try? c.decodeIfPresent(ServerInfo.self, forKey: .serverInfo)
    }
}

struct XtreamCategoryResponse: Decodable, Sendable {
    let categoryID: String?
    let categoryName: String?
    enum CodingKeys: String, CodingKey { case categoryID = "category_id", categoryName = "category_name" }
}

struct XtreamLiveStreamResponse: Decodable, Sendable {
    let streamID: Int?
    let name: String?
    let streamIcon: String?
    let categoryID: String?
    let epgChannelID: String?
    let containerExtension: String?
    /// Build 165: `tv_archive` (1 = archived) and `tv_archive_duration` (days). Panels send both
    /// as numbers or numeric strings.
    let tvArchive: Int?
    let tvArchiveDuration: Int?
    enum CodingKeys: String, CodingKey {
        case streamID = "stream_id", name
        case streamIcon = "stream_icon", categoryID = "category_id"
        case epgChannelID = "epg_channel_id", containerExtension = "container_extension"
        case tvArchive = "tv_archive", tvArchiveDuration = "tv_archive_duration"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        streamID = try c.decodeIfPresent(Int.self, forKey: .streamID)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        streamIcon = try c.decodeIfPresent(String.self, forKey: .streamIcon)
        categoryID = try c.decodeIfPresent(String.self, forKey: .categoryID)
        epgChannelID = try c.decodeIfPresent(String.self, forKey: .epgChannelID)
        containerExtension = try c.decodeIfPresent(String.self, forKey: .containerExtension)
        tvArchive = (try? c.decodeIfPresent(XtreamFlexibleInt.self, forKey: .tvArchive))?.value
        tvArchiveDuration = (try? c.decodeIfPresent(XtreamFlexibleInt.self, forKey: .tvArchiveDuration))?.value
    }

    var archiveSupport: LiveTVArchiveSupport? {
        .xtream(archive: tvArchive, durationDays: tvArchiveDuration)
    }
}

enum XtreamURLBuilder {
    static func apiURL(server: String, username: String, password: String, action: String? = nil,
                       streamID: Int? = nil, limit: Int? = nil) throws -> URL {
        guard var components = URLComponents(string: server.trimmingCharacters(in: .whitespacesAndNewlines)),
              ["http", "https"].contains(components.scheme?.lowercased() ?? ""),
              components.host != nil else { throw LiveTVError.invalidConfiguration }
        let basePath = components.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        components.path = "/" + ([basePath, "player_api.php"].filter { !$0.isEmpty }.joined(separator: "/"))
        components.queryItems = [URLQueryItem(name: "username", value: username),
                                 URLQueryItem(name: "password", value: password)]
        if let action { components.queryItems?.append(URLQueryItem(name: "action", value: action)) }
        if let streamID { components.queryItems?.append(URLQueryItem(name: "stream_id", value: String(streamID))) }
        if let limit { components.queryItems?.append(URLQueryItem(name: "limit", value: String(limit))) }
        guard let url = components.url else { throw LiveTVError.invalidConfiguration }
        return url
    }

    static func streamURL(server: String, username: String, password: String,
                          streamID: Int, extension rawExtension: String?, allowedOutputFormats: [String] = []) throws -> URL {
        guard var components = URLComponents(string: server.trimmingCharacters(in: .whitespacesAndNewlines)),
              ["http", "https"].contains(components.scheme?.lowercased() ?? ""),
              components.host != nil else { throw LiveTVError.invalidConfiguration }
        let basePath = components.percentEncodedPath.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let advertised = LiveTVProvider.normalizedOutputFormats(allowedOutputFormats)
        // Raw MPEG-TS is Xtream's native live output: one long-lived request that AetherEngine reads
        // itself. HLS is used only when the account offers nothing else.
        let ext: String
        if advertised.contains("ts") { ext = "ts" }
        else if advertised.contains("m3u8") { ext = "m3u8" }
        else { ext = "ts" }  // Nothing advertised: Xtream always serves live TS.
        let allowed = ext.range(of: #"^[a-z0-9]{1,8}$"#, options: .regularExpression) != nil ? ext : "ts"
        let pathSegmentCharacters = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        let escapedUsername = username.addingPercentEncoding(withAllowedCharacters: pathSegmentCharacters) ?? ""
        let escapedPassword = password.addingPercentEncoding(withAllowedCharacters: pathSegmentCharacters) ?? ""
        let segments = [basePath, "live", escapedUsername, escapedPassword, "\(streamID).\(allowed)"].filter { !$0.isEmpty }
        components.percentEncodedPath = "/" + segments.joined(separator: "/")
        components.query = nil
        components.fragment = nil
        guard let url = components.url else { throw LiveTVError.invalidConfiguration }
        return url
    }
}

enum XtreamResponseParser {
    struct AccountDetails: Sendable {
        let outputFormats: [String]
        let panelClock: LiveTVPanelClock
    }

    @discardableResult static func account(from data: Data, now: Date = .now) throws -> [String] {
        try accountDetails(from: data, now: now).outputFormats
    }

    /// Build 165: the account check plus the panel clock from the same response.
    static func accountDetails(from data: Data, now: Date = .now) throws -> AccountDetails {
        guard let response = try? JSONDecoder().decode(XtreamAccountResponse.self, from: data),
              let info = response.userInfo, let auth = info.auth else { throw LiveTVError.invalidXtreamResponse }
        guard auth == 1 else { throw LiveTVError.authenticationFailed }
        if let status = info.status?.lowercased(), status != "active" { throw LiveTVError.accountExpired }
        if let rawDate = info.expDate, let timestamp = TimeInterval(rawDate), timestamp > 0,
           Date(timeIntervalSince1970: timestamp) <= now { throw LiveTVError.accountExpired }
        return AccountDetails(outputFormats: LiveTVProvider.normalizedOutputFormats(info.allowedOutputFormats ?? []),
                              panelClock: LiveTVPanelClock(serverInfo: response.serverInfo, received: now))
    }

    static func categories(from data: Data) throws -> [XtreamCategoryResponse] {
        guard let items = try? JSONDecoder().decode([XtreamCategoryResponse].self, from: data) else {
            throw LiveTVError.invalidXtreamResponse
        }
        return items
    }

    static func streams(from data: Data) throws -> [XtreamLiveStreamResponse] {
        guard let items = try? JSONDecoder().decode([XtreamLiveStreamResponse].self, from: data) else {
            throw LiveTVError.invalidXtreamResponse
        }
        return items
    }
}

enum LiveTVPlaybackFailure: Equatable {
    case itemFailure, stalled, startupTimeout, authentication, network, timeout, unknown
    case refused, rateLimited, unsupportedStream, audioUnavailable, streamEnded, sourceLost
    case otherVideoActive, engineUnavailable, storageFull

    static func classify(domain: String, code: Int) -> Self {
        if domain == NSURLErrorDomain {
            if code == URLError.timedOut.rawValue { return .timeout }
            if [URLError.notConnectedToInternet, .networkConnectionLost, .cannotFindHost, .cannotConnectToHost,
                .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff].map(\.rawValue).contains(code) { return .network }
            if code == URLError.userAuthenticationRequired.rawValue || code == URLError.userCancelledAuthentication.rawValue { return .authentication }
        }
        if domain == "AVFoundationErrorDomain" {
            if [-1013, -1008].contains(code) { return .authentication }
            if code == -1001 { return .timeout }
            return .itemFailure
        }
        if domain == "NSOSStatusErrorDomain" { return .itemFailure }
        return .unknown
    }

    var message: String {
        switch self {
        case .itemFailure: "The player reported a channel failure. Try another channel or check the provider."
        case .stalled: "Playback stopped receiving media. Check the connection or try another channel."
        case .startupTimeout: "The channel did not start playing in time. Try again or choose another channel."
        case .refused: "The provider refused this stream. Another device may be using the account, or access may have expired."
        case .rateLimited: "The provider is limiting connections right now. Wait a moment, then try again."
        case .unsupportedStream: "This channel's stream could not be played on this device. Try another channel."
        case .audioUnavailable: "Audio could not start for this channel. Try again."
        case .streamEnded: "The channel stopped streaming. Try again or choose another channel."
        case .sourceLost: "The live stream keeps dropping. Try the channel again."
        case .otherVideoActive: "A video is still playing in Picture in Picture. Close it, then try again."
        case .engineUnavailable: "The Live TV player could not start. Try again."
        case .storageFull: "This device is out of storage space for the stream. Free up some space, then try again."
        case .authentication: "The provider rejected this stream request. Check the account or channel access."
        case .network: "The channel could not be reached. Check your connection or provider availability."
        case .timeout: "The channel request timed out. The provider may be slow or unavailable."
        case .unknown: "Playback failed for an unknown reason. Check the channel and provider."
        }
    }
}

extension LiveTVPlaybackFailure {
    /// Maps an AetherEngine `PlaybackErrorKind` raw value to a viewer-facing failure. Classifies on
    /// the stable token, never on the engine's message, which can carry localized or URL text.
    static func classifyEngine(kind: String?, code: Int?) -> Self {
        switch kind {
        case "sourceRefused": return code == 404 ? .network : .refused
        case "sourceRateLimited": return .rateLimited
        case "sourceOpenFailed", "liveSourceUnavailable", "sourceCertificateRejected": return .network
        case "noPlayableTrackWithinBudget", "nativeItemFailed", "masterPlaylistRejected",
             "softwarePipelineFailed", "hlsPlaylistOnRawLivePath", "demuxedAudioLiveUnsupported",
             "dolbyVisionRequiresHardware", "customSourceProbeFailed",
             // The stream's segment or encryption layout, or an origin whose byte ranges point
             // elsewhere: retrying the same stream cannot help.
             "hlsFormatUnsupported", "sourceFabricatesRanges": return .unsupportedStream
        case "audioSessionFailed", "audioBridgeProducedNoOutput", "audioTrackSwitchFailed": return .audioUnavailable
        case "liveReloadNeverReady", "reloadFailed": return .sourceLost
        // A non-live source (catch-up) died without producing, or after its revive budget.
        case "vodSourceFailed": return .streamEnded
        // An HLS ingest validation, decryption or stall failure; the code says which.
        case "hlsIngestFailed": return .itemFailure
        // The segment cache's volume is full. The stream is fine; the same load works once space
        // is freed, so the viewer is told that rather than to pick another channel.
        case "storageExhausted": return .storageFull
        default: return .unknown
        }
    }

    /// A privacy-safe diagnostic token: the engine's error kind plus a status or error code.
    /// Never a URL, a credential or the engine's free-text message.
    static func diagnosticDetail(kind: String?, code: Int?) -> String? {
        guard let kind, kind.range(of: #"^[A-Za-z0-9]{1,64}$"#, options: .regularExpression) != nil else { return nil }
        return code.map { "\(kind) \($0)" } ?? kind
    }
}

// MARK: - Live playback control

/// What the Live TV player shows.
enum LiveTVPlaybackState: Equatable, Sendable {
    case stopped, connecting, playing, buffering, paused, failed
}

/// The AetherEngine route a stream URL takes.
enum LiveTVStreamRoute: Equatable, Sendable {
    /// MPEG-TS or another container over one long-lived HTTP request, read by the engine itself.
    case transportStream
    /// An HLS playlist: the engine's live HLS route, with its live-ingest fallback.
    case hls
    case audioOnly
    /// Build 165: an IPTV archive (catch-up or Start Over). Not live; one unranged request whose
    /// range answers cannot be trusted, with the programme's length declared up front.
    case archive(durationSeconds: Double)

    init(url: URL) {
        self = url.pathExtension.lowercased() == "m3u8" ? .hls : .transportStream
    }
}

/// AetherEngine's `PlaybackPhase`, mirrored so the playback policy has no engine dependency.
enum LiveTVEnginePhase: Equatable, Sendable {
    case idle, loading, playing, paused, rebuffering
    /// Build 14: the engine is positioning after a seek. Not a rebuffer: it is not counted as a
    /// stall and changes nothing the viewer sees, but it is bounded by the stall timer.
    case seeking
    case stalled(reconnecting: Bool)
    case ended
    case failed(LiveTVPlaybackFailure, detail: String?)

    var journalLabel: String {
        switch self {
        case .idle: "idle"
        case .loading: "loading"
        case .playing: "playing"
        case .paused: "paused"
        case .rebuffering: "rebuffering"
        case .seeking: "seeking"
        case .stalled(let reconnecting): reconnecting ? "stalled_reconnecting" : "stalled"
        case .ended: "ended"
        case .failed: "failed"
        }
    }
}

/// Build 14: who asked for a transport change. Every play, pause, resume and stop the Live TV
/// controller performs or observes is written with one of these, so a device log can say why
/// playback paused instead of only that it did.
enum LiveTVCommandSource: String, Sendable {
    /// A control the viewer touched in the app.
    case viewer
    /// AVKit's Picture in Picture window (its Play and Pause reach the engine directly).
    case pictureInPicture = "pip"
    /// An audio-session interruption (call, Siri, another app's audio).
    case interruption
    /// The audio output disappeared (headphones unplugged).
    case routeLost = "route_lost"
    /// Radio or a podcast started and Live TV yields to it.
    case exclusivity
    /// The engine reported a pause nobody in the app asked for.
    case engineUnrequested = "engine_unrequested"
    /// The controller's own bounded recovery from an unrequested pause.
    case recovery
    /// A new load that continues the same viewing (an archive seek's provider re-request).
    case continuation
    /// The service or presentation (channel change, Return to Live, closing the player).
    case app
    /// A player view disappearing (SwiftUI lifecycle), not a control the viewer touched.
    case viewLifecycle = "view_lifecycle"
}

/// Build 14: a bounded, privacy-safe record of the Live TV session's commands and state changes.
/// Opaque counters and enum labels only: never a channel name, URL, provider or account.
@MainActor
final class LiveTVPlaybackEventLog {
    struct Entry: Equatable, Sendable {
        let uptime: Double
        /// One viewer tune: a new channel, catch-up, Start Over or Return to Live.
        let session: Int
        /// The engine load (playback request) the event belongs to.
        let request: Int
        let event: String
        let detail: String

        var line: String {
            "t=\(String(format: "%.3f", uptime)) s=\(session) r=\(request) \(event)\(detail.isEmpty ? "" : " " + detail)"
        }
    }

    static let shared = LiveTVPlaybackEventLog()
    static let capacity = 400

    private(set) var entries: [Entry] = []
    /// Also writes each entry to the lifecycle journal. Tests turn it off.
    var writesJournal = true

    init(writesJournal: Bool = true) { self.writesJournal = writesJournal }

    func record(session: Int, request: Int, _ event: String, _ detail: String = "",
                uptime: Double = ProcessInfo.processInfo.systemUptime) {
        let entry = Entry(uptime: uptime, session: session, request: request, event: event,
                          detail: KyroLifecycleJournal.clean(detail))
        entries.append(entry)
        if entries.count > Self.capacity { entries.removeFirst(entries.count - Self.capacity) }
        if writesJournal { KyroLifecycleJournal.record("livetv_pb", event, "s=\(session) r=\(request) \(entry.detail)") }
    }

    func clear() { entries.removeAll() }
}

/// Build 14: the shareable playback diagnostics report. Built from the controller's snapshot, the
/// bounded event log and the playback categories of the lifecycle journal, then redacted again as
/// defence in depth (the sources already avoid names and addresses): any URL, credential-looking
/// key/value pair, IP address or long token is replaced. Local text only; nothing is sent anywhere.
enum LiveTVPlaybackDiagnosticsReport {
    static let journalCategories: Set<String> = ["livetv", "livetv_pb", "sports", "pip"]
    static let maximumJournalLines = 600

    struct Snapshot: Equatable, Sendable {
        var state: String
        var pauseSource: String
        var session: Int
        var request: Int
        var archive: Bool
        var continuation: Bool
        var engineSeeking: Bool
        var recoveriesUsed: Int
    }

    static func make(appVersion: String, generatedAt: Date, snapshot: Snapshot,
                     events: [LiveTVPlaybackEventLog.Entry], journal: String) -> String {
        var lines: [String] = []
        lines.append("Kyro X playback diagnostics")
        lines.append("app=\(appVersion) generated=\(ISO8601DateFormatter().string(from: generatedAt))")
        lines.append("now: state=\(snapshot.state) pause_src=\(snapshot.pauseSource) s=\(snapshot.session) r=\(snapshot.request) "
                     + "archive=\(snapshot.archive ? 1 : 0) continuation=\(snapshot.continuation ? 1 : 0) "
                     + "seeking=\(snapshot.engineSeeking ? 1 : 0) recoveries=\(snapshot.recoveriesUsed)")
        lines.append("")
        lines.append("## Session events (\(events.count), newest last)")
        lines.append(contentsOf: events.map(\.line))
        lines.append("")
        let playbackLines = journal.split(separator: "\n").filter { line in
            let parts = line.split(separator: " ", maxSplits: 2)
            return parts.count >= 2 && journalCategories.contains(String(parts[1]))
        }.suffix(maximumJournalLines)
        lines.append("## Playback journal (\(playbackLines.count) lines, newest last)")
        lines.append(contentsOf: playbackLines.map(String.init))
        return lines.map(redact).joined(separator: "\n") + "\n"
    }

    private static let patterns: [(NSRegularExpression, String)] = [
        (#"[A-Za-z][A-Za-z0-9+.-]*://[^\s]+"#, "<url>"),
        (#"(?i)\b(user(name)?|pass(word)?|token|auth[a-z]*|key|secret|session_?id|sig(nature)?)=[^\s&]+"#, "$1=<redacted>"),
        (#"\b\d{1,3}(\.\d{1,3}){3}(:\d+)?\b"#, "<ip>"),
        (#"\b[A-Za-z0-9_\-]{32,}\b"#, "<token>"),
    ].compactMap { pattern, template in
        (try? NSRegularExpression(pattern: pattern)).map { ($0, template) }
    }

    static func redact(_ line: String) -> String {
        patterns.reduce(line) { text, entry in
            entry.0.stringByReplacingMatches(in: text, range: NSRange(text.startIndex..., in: text), withTemplate: entry.1)
        }
    }
}

/// Build 14: what the video surface may show over playback. The owner removed every transient
/// buffering, seeking and reconnecting overlay; only a first connection with nothing on screen yet
/// and a genuine failure are presented.
enum LiveTVSurfaceStatus: Equatable, Sendable {
    case none
    /// A viewer-started connection with no picture yet (a fresh tune, channel switch, catch-up start).
    case initialConnection
    case failure

    init(state: LiveTVPlaybackState) {
        switch state {
        case .connecting: self = .initialConnection
        case .failed: self = .failure
        case .playing, .buffering, .paused, .stopped: self = .none
        }
    }
}

/// A load that failed for a reason other than being superseded.
struct LiveTVEngineLoadError: Error, Equatable {
    let failure: LiveTVPlaybackFailure
    let detail: String?
}

/// The engine a Live TV session drives. Callbacks run synchronously when the engine publishes.
@MainActor
protocol LiveTVEngineDriving: AnyObject {
    var onPhase: ((LiveTVEnginePhase) -> Void)? { get set }
    var onLiveSourceReset: (() -> Void)? { get set }
    var onSystemInterruption: (() -> Void)? { get set }
    var onSystemInterruptionEnded: (() -> Void)? { get set }
    var onAudioRouteLost: (() -> Void)? { get set }
    /// Throws `CancellationError` when superseded and `LiveTVEngineLoadError` for a real failure.
    func load(_ url: URL, route: LiveTVStreamRoute) async throws
    /// The engine's in-place live source renewal. False means a full load is needed.
    func recoverLiveSource() -> Bool
    func play()
    func pause()
    /// Ends the session. Only a final stop, Live TV closing, may release the audio session.
    func stop(final: Bool, releaseAudioSession: Bool)
    /// Build 165: seconds into the loaded source, or nil when the engine has none.
    var playbackPosition: Double? { get }
    /// Build 165: seeks an archive. False when the engine refused it because the target lies outside
    /// what the forward-only source already holds; the caller then re-requests the archive.
    func seek(to seconds: Double) async -> Bool
    func seekArchivePosition(to seconds: Double) async -> LiveTVArchiveSeekOutcome
    /// Build 14: the loaded source can take a seek now.
    var isReadyForSeek: Bool { get }
}

extension LiveTVEngineDriving {
    var isReadyForSeek: Bool { playbackPosition != nil }
    var playbackPosition: Double? { nil }
    func seek(to seconds: Double) async -> Bool { false }
    func seekArchivePosition(to seconds: Double) async -> LiveTVArchiveSeekOutcome {
        await seek(to: seconds) ? .landed : .refused
    }
}

/// Build 12: an engine that can say when a load's first video frame is ready for display. Kept
/// out of `LiveTVEngineDriving` so engines without a display (and test doubles) need nothing.
@MainActor
protocol LiveTVFirstFrameReporting: AnyObject {
    /// Called on the rising edge of the engine's first-frame latch, once per load.
    var onFirstFrame: (() -> Void)? { get set }
}

/// Build 12: how an archive seek ended for the caller that asked for it.
enum LiveTVArchiveSeekOutcome: Equatable, Sendable {
    /// The engine moved inside what it holds.
    case landed
    /// The target lies outside what the forward-only archive holds: a new request is needed.
    case refused
    /// The engine did not confirm a landing, but did not rule out an in-place seek.
    /// In particular, a native seek timeout can still recover on the same connection.
    case unconfirmed
    /// A newer seek, a new load or a stop replaced this one. Its caller does nothing more.
    case superseded
}

/// Build 14: decides when one archive seek is over, from AetherEngine's seek events and the clock.
/// Engine-free so it can be tested; the adapter feeds it.
///
/// Build 13 matched only `.programmatic` events and mapped every rejection other than
/// "not seekable" to superseded, so a seek the engine deferred (origin `.deferred`) waited the
/// full 8 s and one it refused for having no session was silently dropped: the press did nothing.
/// Now any origin of ours is matched, a refusal sends the caller to a provider re-request, and the
/// rendered position can confirm a landing when no event arrives.
struct LiveTVSeekConfirmation: Equatable, Sendable {
    enum Origin: Equatable, Sendable { case programmatic, deferred, other }
    enum Signal: Equatable, Sendable {
        case began, landed, stalled, superseded
        case rejected(notSeekable: Bool)
    }

    let requested: Double
    let clamped: Double
    private(set) var ticket: UInt64?
    private(set) var outcome: LiveTVArchiveSeekOutcome?
    private(set) var stalledAt: Double?

    init(requested: Double, clamped: Double) {
        self.requested = requested
        self.clamped = clamped
    }

    private func targets(_ target: Double) -> Bool {
        abs(target - requested) < 0.001 || abs(target - clamped) < 0.001
    }

    mutating func observe(id: UInt64, origin: Origin, signal: Signal, target: Double, now: Double) {
        guard outcome == nil else { return }
        if let ticket {
            guard id == ticket else { return }
        } else {
            guard origin != .other, targets(target) else { return }
            ticket = id
        }
        switch signal {
        case .began: break
        case .landed: outcome = .landed
        case .superseded: outcome = .superseded
        case .stalled: stalledAt = now // a late landing may still come under this ticket
        // Any refusal means the engine will not move in place: the provider must be asked again.
        // A newer seek of ours is reported as `.superseded` on the older ticket, never as a refusal.
        case .rejected: outcome = .refused
        }
    }

    /// The clock reached the target with the engine settled: a landing whatever the events said.
    mutating func observePosition(_ position: Double?, settled: Bool, startedAt: Double, now: Double) {
        guard outcome == nil, settled, let position, now - startedAt >= LiveTVArchiveSeekPolicy.positionConfirmationDelaySeconds,
              abs(position - clamped) <= LiveTVArchiveSeekPolicy.positionToleranceSeconds else { return }
        outcome = .landed
    }

    /// The bounded wait is over: nothing more will be learned on this connection soon.
    func hasExpired(startedAt: Double, now: Double) -> Bool {
        if let stalledAt, now - stalledAt >= LiveTVArchiveSeekPolicy.stalledLandingGraceSeconds { return true }
        return now - startedAt >= LiveTVArchiveSeekPolicy.confirmationTimeoutSeconds
    }
}

/// Build 12: one load's way to the screen, for the lifecycle journal. Every load is timed, not
/// only viewer tunes: Start Over, catch-up, Return to Live, retunes and retries included.
///
/// Three milestones, each measured from the load request:
/// - `load_return_ms`: the engine's `load` returned (connected, probed, route built).
/// - `display_ready_ms`: AetherEngine's display-readiness latch rose. Not a decoded frame or
///   physical presentation timestamp; external playback may use item readiness instead.
/// - `motion_ms`: engine phase accepted as playing, the endpoint of Build 11's startup trace.
///   Not proof of visible motion or of the SwiftUI overlay leaving the screen.
/// Timing and labels only: no channel, stream, provider or URL.
struct LiveTVLoadTimeline: Equatable, Sendable {
    enum Purpose: String, Sendable {
        case tune, channelSwitch = "switch", sports, catchup, startOver = "start_over"
        case returnToLive = "return_live", retune, retry, other
    }

    enum Outcome: String, Sendable {
        case completed, failed, replaced, stopped
        /// Moving, but no first-frame signal arrived within `firstFrameGraceSeconds` of motion.
        case noFrame = "no_frame"
    }

    /// How long after motion a missing first-frame signal is waited for before the line is written.
    static let firstFrameGraceSeconds: Double = 5

    let purpose: Purpose
    let route: String
    let generation: Int
    let startedAt: Double
    /// Set when this load created the engine: how long creating it took.
    let engineInitMS: Double?
    let expectsVideo: Bool
    private(set) var loadReturnedAt: Double?
    private(set) var firstFrameAt: Double?
    private(set) var motionAt: Double?

    init(purpose: Purpose, route: LiveTVStreamRoute, generation: Int, startedAt: Double, engineInitMS: Double? = nil) {
        self.purpose = purpose
        self.route = Self.label(route)
        self.generation = generation
        self.startedAt = startedAt
        self.engineInitMS = engineInitMS
        expectsVideo = route != .audioOnly
    }

    mutating func loadReturned(at now: Double) { if loadReturnedAt == nil { loadReturnedAt = now } }
    mutating func firstFrame(at now: Double) { if firstFrameAt == nil { firstFrameAt = now } }
    mutating func motion(at now: Double) { if motionAt == nil { motionAt = now } }

    /// Both what the viewer sees and what they hear are accounted for.
    var isComplete: Bool { motionAt != nil && (firstFrameAt != nil || !expectsVideo) }

    func journalDetail(_ outcome: Outcome) -> String {
        func ms(_ value: Double?) -> String {
            value.map { String(Int(max(0, ($0 - startedAt) * 1_000).rounded())) } ?? "na"
        }
        let engine = engineInitMS.map { "engine=cold init_ms=\(Int($0.rounded()))" } ?? "engine=warm"
        return "purpose=\(purpose.rawValue) route=\(route) outcome=\(outcome.rawValue) "
            + "load_return_ms=\(ms(loadReturnedAt)) display_ready_ms=\(ms(firstFrameAt)) motion_ms=\(ms(motionAt)) \(engine)"
    }

    static func label(_ route: LiveTVStreamRoute) -> String {
        switch route {
        case .transportStream: "transport_stream"
        case .hls: "hls"
        case .audioOnly: "audio_only"
        case .archive: "archive"
        }
    }
}

/// Build 165: what the controller tells its session about an archive request.
enum LiveTVArchiveEvent: Equatable, Sendable {
    /// The archive reached moving video: the request shape is verified for this provider.
    case started(LiveTVArchiveRequest)
    /// The archive played to its end.
    case ended(LiveTVArchiveRequest)
}

/// What the playback controller asks of the session.
@MainActor
protocol LiveTVPlaybackOutput: AnyObject {
    func load(_ url: URL, generation: Int)
    /// True when the engine renewed the source in place; false when a full load was started.
    func recoverLiveSource(_ url: URL, generation: Int) -> Bool
    func resume()
    func pause()
    func clear(final: Bool)
}

@MainActor
final class LiveTVTimerHandle {
    private var onCancel: (() -> Void)?
    init(onCancel: @escaping () -> Void) { self.onCancel = onCancel }
    func cancel() {
        onCancel?()
        onCancel = nil
    }
}

@MainActor
protocol LiveTVScheduling: AnyObject {
    /// Monotonic seconds, used to space live retunes.
    var now: Double { get }
    func schedule(after seconds: Double, _ action: @escaping @MainActor @Sendable () -> Void) -> LiveTVTimerHandle
}

@MainActor
final class LiveTVTaskScheduler: LiveTVScheduling {
    var now: Double { ProcessInfo.processInfo.systemUptime }

    func schedule(after seconds: Double, _ action: @escaping @MainActor @Sendable () -> Void) -> LiveTVTimerHandle {
        let task = Task { @MainActor in
            do { try await Task.sleep(for: .seconds(seconds)) } catch { return }
            guard !Task.isCancelled else { return }
            action()
        }
        return LiveTVTimerHandle { task.cancel() }
    }
}

/// Live TV playback policy over AetherEngine's playback phase: startup and buffering bounds,
/// bounded live retunes, stale-event rejection, system pauses and failure with Retry.
///
/// The startup timer runs only while `connecting`, which ends when the engine reports motion.
/// The buffering timer runs only while `buffering`, which needs playback to have started.
@MainActor
@Observable
final class LiveTVPlaybackController {
    /// A fast-zap join can hold the first frame for several seconds on a strict-realtime origin.
    static let startupTimeoutSeconds: Double = 30
    static let stallTimeoutSeconds: Double = 30
    /// The reference live host's policy: one retune in flight, 20 s apart, three per tune.
    static let retuneBudget = 3
    static let retuneSpacingSeconds: Double = 20

    private(set) var state: LiveTVPlaybackState = .stopped {
        didSet {
            // Diagnostics only (off by default): times buffering against main-thread pacing.
            if (oldValue == .buffering) != (state == .buffering) {
                KyroPerformanceDiagnostics.playbackBuffering(state == .buffering)
            }
            if oldValue != state {
                KyroLifecycleJournal.record("livetv", "session_state", "\(oldValue)->\(state)")
                #if os(iOS)
                onStateChange?(state)
                #endif
            }
        }
    }
    private(set) var errorMessage: String?
    /// Privacy-safe failure token for diagnostics: an engine error kind and code, never a URL.
    private(set) var failureDetail: String?
    #if os(iOS)
    private(set) var playbackFailure: LiveTVPlaybackFailure?
    /// A viewer tune, not an engine generation. Internal recovery can change the latter.
    @ObservationIgnored private(set) var tuneID = 0
    #endif
    private(set) var activeChannelID: String?
    /// Build 165: the archive request being played, nil for the live stream.
    private(set) var activeArchive: LiveTVArchiveRequest?
    var isPaused: Bool { state == .paused }
    var canRetry: Bool { state == .failed && activeURL != nil }
    /// Whether Live TV holds the shared audio session, for Silo's ownership registry.
    var holdsAudio: Bool {
        switch state {
        case .connecting, .playing, .buffering, .paused: true
        case .stopped, .failed: false
        }
    }

    @ObservationIgnored weak var output: (any LiveTVPlaybackOutput)?
    #if os(iOS)
    @ObservationIgnored var onStateChange: ((LiveTVPlaybackState) -> Void)?
    #endif
    /// Build 165: archive milestones for the session.
    @ObservationIgnored var onArchiveEvent: ((LiveTVArchiveEvent) -> Void)?
    /// Build 165: an archive failed before its first frame. Returning true means the session
    /// started another attempt (the provider's other URL form), so this failure is not shown.
    @ObservationIgnored var onArchiveStartFailure: ((LiveTVArchiveRequest, LiveTVPlaybackFailure) -> Bool)?
    @ObservationIgnored private(set) var generation = 0
    @ObservationIgnored private(set) var activeURL: URL?
    @ObservationIgnored private(set) var hasStartedPlayback = false
    @ObservationIgnored private(set) var retuneCount = 0
    @ObservationIgnored private(set) var isRetuneInFlight = false
    var isStartupTimerArmed: Bool { startupTimer != nil }
    var isStallTimerArmed: Bool { stallTimer != nil }
    var isRetuneScheduled: Bool { deferredRetune != nil }

    @ObservationIgnored private let scheduler: any LiveTVScheduling
    @ObservationIgnored private var startupTimer: LiveTVTimerHandle?
    @ObservationIgnored private var stallTimer: LiveTVTimerHandle?
    @ObservationIgnored private var lastRetuneAt: Double?
    @ObservationIgnored private var deferredRetune: LiveTVTimerHandle?
    @ObservationIgnored private var sourceLostWhilePaused = false
    /// Distinguishes an interruption pause from the viewer's explicit pause.
    /// A PiP Play request can then recover the same live engine without
    /// replacing its stream or overriding a manual pause.
    @ObservationIgnored private var systemPauseAwaitingResume = false
    @ObservationIgnored private var interruptionMayResumeAutomatically = false
    @ObservationIgnored private var requestedMusicPlayback: LiveTVMusicPlayback = .standard
    @ObservationIgnored private(set) var playsAudioOnly = false
    /// True while Live TV's own Picture in Picture window holds the stream. AVKit's Play and
    /// Pause there drive the engine directly, never through this controller, so motion over a
    /// pause is the viewer pressing Play in the window rather than an engine resuming itself.
    @ObservationIgnored var isTransportInPictureInPicture: @MainActor () -> Bool = { false }
    /// Build 14: the app is in the foreground. An unrequested pause is recovered only then.
    @ObservationIgnored var isApplicationActive: @MainActor () -> Bool = { true }
    /// Build 14: the command and state log. Production uses the shared log.
    @ObservationIgnored var eventLog: LiveTVPlaybackEventLog = .shared

    // MARK: Build 14 playback intent

    /// How long an unrequested engine pause is left alone before the controller resumes it once.
    /// Long enough for an audio interruption or route change notification that caused it to
    /// arrive (they can land after the engine's own pause) and for the engine's own bounded
    /// re-assert to finish; short enough that the viewer sees a hiccup, not a stopped stream.
    static let unrequestedPauseGraceSeconds: Double = 1.0
    /// At most this many automatic resumes in any `unrequestedPauseRecoveryWindowSeconds`, and
    /// never two within the spacing. A rolling window, so a three-hour game keeps its protection
    /// while a stream that keeps pausing is left to the viewer.
    static let unrequestedPauseRecoveryBudget = 3
    static let unrequestedPauseRecoveryWindowSeconds: Double = 600
    static let unrequestedPauseRecoverySpacingSeconds: Double = 30

    /// A viewer-visible session number for diagnostics: one per viewer tune (not per engine load).
    @ObservationIgnored private(set) var sessionSerial = 0
    /// Why the controller is paused, nil when it is not.
    @ObservationIgnored private(set) var pauseSource: LiveTVCommandSource?
    /// The engine paused without being asked and the controller has not decided yet.
    @ObservationIgnored private var unrequestedPauseCheck: LiveTVTimerHandle?
    /// Recoveries performed this tune, for diagnostics.
    @ObservationIgnored private(set) var unrequestedPauseRecoveries = 0
    @ObservationIgnored private var recentUnrequestedRecoveries: [Double] = []
    /// The engine is positioning after a seek; the stall timer bounds it.
    @ObservationIgnored private(set) var isEngineSeeking = false
    /// The current load continues the same viewing (an archive seek's provider re-request):
    /// the viewer's play or pause choice carries over and no connecting status is shown.
    @ObservationIgnored private(set) var isContinuationLoad = false
    /// True between a continuation load starting and its first motion.
    @ObservationIgnored private(set) var continuationAwaitingMotion = false
    /// True once the current load's `load` call returned.
    @ObservationIgnored private(set) var hasLoadReturned = false
    @ObservationIgnored private var lastLoggedEnginePhase: String?

    private func log(_ event: String, _ detail: String = "") {
        eventLog.record(session: sessionSerial, request: generation, event, detail)
    }

    /// Build 14: an event from outside the controller (seeks, PiP ownership), tagged with this
    /// session and request.
    func record(_ event: String, _ detail: String = "") { log(event, detail) }

    init(scheduler: any LiveTVScheduling) {
        self.scheduler = scheduler
        #if os(iOS) || KYRO_STANDALONE_TESTS
        // Build 128: radio pauses when Live TV or Sports plays, and Live TV pauses when radio starts.
        KyroPlaybackExclusivity.shared.register(self, source: .liveTV) { [weak self] in
            self?.yieldToRadio()
        }
        #endif
    }

    #if os(iOS) || KYRO_STANDALONE_TESTS
    /// Radio started: pause a playing stream, abandon one still connecting.
    private func yieldToRadio() {
        switch state {
        case .playing, .buffering: togglePlayback(source: .exclusivity)
        case .connecting: stop(source: .exclusivity)
        case .paused, .stopped, .failed: break
        }
    }
    #endif

    private func announcePlaybackStart() {
        #if os(iOS) || KYRO_STANDALONE_TESTS
        KyroPlaybackExclusivity.shared.begin(self, source: .liveTV)
        #endif
    }

    /// Replaying the channel that is already active is a no-op, so a restarted SwiftUI task
    /// cannot throw away a healthy stream.
    /// Build 14: `continuation` marks a load that continues the same viewing (an archive seek's
    /// provider re-request). It keeps the viewer's play or pause choice and shows no connecting
    /// status; it is still bounded by the startup timeout.
    func play(channelID: String, url: URL, musicPlayback: LiveTVMusicPlayback = .standard,
              archive: LiveTVArchiveRequest? = nil, continuation: Bool = false) {
        // Build 165: the same channel live and from its archive are different streams.
        guard activeChannelID != channelID || activeArchive != archive || !holdsAudio else { return }
        #if os(iOS)
        tuneID &+= 1
        #endif
        requestedMusicPlayback = musicPlayback
        playsAudioOnly = musicPlayback == .audioOnly && archive == nil
        let continues = continuation && archive != nil && activeChannelID == channelID
            && (state == .playing || state == .buffering || state == .paused)
        if !continues {
            sessionSerial &+= 1
            unrequestedPauseRecoveries = 0
            recentUnrequestedRecoveries = []
        }
        start(channelID: channelID, url: url, archive: archive, continuation: continues,
              source: continues ? .continuation : .app)
    }

    func retry() {
        guard state == .failed, let channelID = activeChannelID, let url = activeURL else { return }
        #if os(iOS)
        tuneID &+= 1
        #endif
        sessionSerial &+= 1
        start(channelID: channelID, url: url, archive: activeArchive, source: .viewer)
    }

    /// Build 165: the same archive request at another address (the panel's other URL form).
    func restartArchive(url: URL) {
        guard let channelID = activeChannelID, let activeArchive else { return }
        start(channelID: channelID, url: url, archive: activeArchive, continuation: isContinuationLoad,
              source: .app)
    }

    /// Shows a failure for a channel without loading it, keeping Retry available.
    func refuse(channelID: String, url: URL, failure: LiveTVPlaybackFailure, musicPlayback: LiveTVMusicPlayback? = nil) {
        #if os(iOS)
        tuneID &+= 1
        #endif
        invalidateCurrentStream()
        output?.clear(final: false)
        pauseSource = nil
        log("refused", "failure=\(failure)")
        if let musicPlayback {
            requestedMusicPlayback = musicPlayback
            playsAudioOnly = musicPlayback == .audioOnly
        }
        activeChannelID = channelID
        activeArchive = nil
        activeURL = url
        hasStartedPlayback = false
        errorMessage = failure.message
        failureDetail = nil
        #if os(iOS)
        playbackFailure = failure
        #endif
        state = .failed
    }

    func togglePlayback(source: LiveTVCommandSource = .viewer) {
        switch state {
        case .playing, .buffering:
            systemPauseAwaitingResume = false
            interruptionMayResumeAutomatically = false
            cancelUnrequestedPauseCheck()
            cancelStallTimer()
            isEngineSeeking = false
            pauseSource = source
            state = .paused
            log("cmd_pause", "src=\(source.rawValue)")
            output?.pause()
        case .paused:
            if continuationAwaitingMotion, !sourceLostWhilePaused {
                // Build 14: a seek re-request that has not moved yet. Play continues it rather
                // than restarting it, and the startup bound still applies.
                resumeCommand(source: source, to: .buffering)
                armContinuationTimer()
            } else if hasStartedPlayback && !sourceLostWhilePaused {
                resumeCommand(source: source, to: .playing)
            } else if let channelID = activeChannelID, let url = activeURL {
                // Paused before the first frame, or the source died meanwhile: reconnect.
                log("cmd_reconnect", "src=\(source.rawValue) source_lost=\(sourceLostWhilePaused ? 1 : 0)")
                start(channelID: channelID, url: url, archive: activeArchive, source: source)
            }
        case .failed:
            retry()
        case .stopped, .connecting:
            break
        }
    }

    private func resumeCommand(source: LiveTVCommandSource, to next: LiveTVPlaybackState) {
        systemPauseAwaitingResume = false
        interruptionMayResumeAutomatically = false
        cancelUnrequestedPauseCheck()
        pauseSource = nil
        announcePlaybackStart()
        state = next
        log("cmd_resume", "src=\(source.rawValue)")
        output?.resume()
    }

    func stop(source: LiveTVCommandSource = .app) {
        if activeChannelID != nil { log("cmd_stop", "src=\(source.rawValue) state=\(state)") }
        invalidateCurrentStream()
        output?.clear(final: true)
        activeChannelID = nil
        activeArchive = nil
        activeURL = nil
        hasStartedPlayback = false
        systemPauseAwaitingResume = false
        interruptionMayResumeAutomatically = false
        pauseSource = nil
        state = .stopped
        errorMessage = nil
        failureDetail = nil
    }

    /// An audio interruption began or the output route disappeared. Live TV stays paused until
    /// the viewer resumes it, the same explicit-resume rule Silo applies to its transports.
    ///
    /// Build 14: the engine observes the same interruption and can publish its own pause first.
    /// That pause is then still unrequested and undecided; the interruption claims it here, so
    /// the recovery never resumes over an interruption and its end can still resume.
    func pauseForSystemInterruption(canResumeAutomatically: Bool = true) {
        let source: LiveTVCommandSource = canResumeAutomatically ? .interruption : .routeLost
        switch state {
        case .connecting, .playing, .buffering:
            systemPauseAwaitingResume = state != .connecting
            interruptionMayResumeAutomatically = systemPauseAwaitingResume && canResumeAutomatically
            pauseSource = source
            log("cmd_pause", "src=\(source.rawValue)")
            pauseForSystem()
        case .paused where pauseSource == .engineUnrequested:
            cancelUnrequestedPauseCheck()
            systemPauseAwaitingResume = true
            interruptionMayResumeAutomatically = canResumeAutomatically
            pauseSource = source
            log("pause_claimed", "src=\(source.rawValue)")
        case .stopped, .paused, .failed: break
        }
    }

    /// Resume only a stream that was playing before a standard interruption
    /// and only when AVAudioSession explicitly permits resumption.
    func resumeAfterSystemInterruption() {
        guard interruptionMayResumeAutomatically, systemPauseAwaitingResume, state == .paused else { return }
        resumeCommand(source: .interruption, to: .playing)
    }

    // MARK: Engine events, tagged with the generation current when the engine published them

    func phaseChanged(_ phase: LiveTVEnginePhase, generation: Int) {
        guard generation == self.generation, state != .stopped, state != .failed else {
            if generation != self.generation { eventLog.record(session: sessionSerial, request: generation, "stale_event", "phase=\(phase.journalLabel)") }
            return
        }
        if lastLoggedEnginePhase != phase.journalLabel {
            lastLoggedEnginePhase = phase.journalLabel
            log("engine_phase", "\(phase.journalLabel) state=\(state)")
        }
        switch phase {
        case .playing:
            isEngineSeeking = false
            if state == .paused {
                let fromWindow = isTransportInPictureInPicture()
                // The viewer's pause stands, including over an engine's automatic resume.
                // Build 14: an unrequested engine pause is not the viewer's; the engine's own
                // recovery (its stall re-assert) resuming it is accepted.
                guard systemPauseAwaitingResume || fromWindow || pauseSource == .engineUnrequested else {
                    log("engine_resume_refused", "pause_src=\(pauseSource?.rawValue ?? "none")")
                    markStarted()
                    continuationAwaitingMotion = false
                    output?.pause()
                    return
                }
                // AVKit's PiP Play reached the engine directly: after an interruption with no
                // ended event, or after a pause made in the window or in the app. The motion
                // shows the source is still alive.
                log("engine_resume_accepted", "src=\(fromWindow ? "pip" : (pauseSource?.rawValue ?? "none"))")
                cancelUnrequestedPauseCheck()
                systemPauseAwaitingResume = false
                interruptionMayResumeAutomatically = false
                sourceLostWhilePaused = false
                pauseSource = nil
                announcePlaybackStart()
            }
            markStarted()
            continuationAwaitingMotion = false
            isRetuneInFlight = false
            cancelStartupTimer()
            cancelStallTimer()
            if state != .playing { log("motion", "from=\(state)") }
            state = .playing
        case .seeking:
            // Build 14: a seek is not a rebuffer. Nothing visible changes; the stall timer bounds it.
            if state == .playing || state == .buffering {
                isEngineSeeking = true
                armStallTimer()
            }
        case .loading, .rebuffering, .stalled:
            // Connecting: the startup timer decides. Paused: the viewer's choice stands.
            if state == .playing {
                state = .buffering
                armStallTimer()
            }
        case .paused:
            // Build 14: nothing in Live TV asked for this. Before, the controller paused the
            // engine again on top of it (counting it as a user pause inside the engine and
            // ending the engine's own recovery) and then paused every later motion as well, so
            // the stream stayed paused until the viewer pressed Play.
            guard state == .playing || state == .buffering else { break }
            if isTransportInPictureInPicture() {
                // AVKit's Pause in the window is the viewer's.
                acceptExternalPause(source: .pictureInPicture)
            } else {
                acceptExternalPause(source: .engineUnrequested)
                scheduleUnrequestedPauseCheck()
            }
        case .ended:
            // Build 165: an archive that played to its end finished, it did not fail.
            if let activeArchive, hasStartedPlayback {
                onArchiveEvent?(.ended(activeArchive))
                return
            }
            fail(.streamEnded, detail: nil)
        case .failed(let failure, let detail):
            fail(failure, detail: detail)
        case .idle:
            // The echo of a stop or of the teardown that starts the next load.
            break
        }
    }

    /// The engine asks for a fresh acquisition after its own bounded recovery ran out.
    ///
    /// The request alone changes no state: in-place renewal can keep buffered video moving,
    /// and only the engine's own rebuffering or stalled phase means playback stopped. Retunes
    /// are spaced at least 20 s apart; an early request waits for the spacing instead of failing
    /// the channel. One recovery at a time, three per tune, then the channel fails with Retry.
    func liveSourceReset(generation: Int) {
        guard generation == self.generation, activeURL != nil else { return }
        KyroLifecycleJournal.record("livetv", "live_source_reset", "state=\(state) retunes=\(retuneCount)")
        switch state {
        case .paused:
            sourceLostWhilePaused = true
            return
        case .connecting, .playing, .buffering:
            break
        case .stopped, .failed:
            return
        }
        guard !isRetuneInFlight, deferredRetune == nil else { return }
        guard retuneCount < Self.retuneBudget else {
            fail(.sourceLost, detail: "retunes \(retuneCount)")
            return
        }
        let wait = lastRetuneAt.map { max(0, Self.retuneSpacingSeconds - (scheduler.now - $0)) } ?? 0
        guard wait > 0 else {
            performRetune()
            return
        }
        let current = self.generation
        deferredRetune = scheduler.schedule(after: wait) { [weak self] in
            self?.deferredRetuneFired(generation: current)
        }
    }

    func loadReturned(generation: Int) {
        guard generation == self.generation else { return }
        isRetuneInFlight = false
        hasLoadReturned = true
        // Build 14: a seek re-request made while the viewer had paused stays paused; the engine
        // autostarts every load, so hold it before any sound plays.
        if continuationAwaitingMotion, state == .paused {
            log("continuation_held_paused")
            output?.pause()
        }
    }

    /// The engine also publishes the same failure as a phase; the generation bump in `fail`
    /// makes whichever arrives second stale, so one failure is handled once.
    func loadFailed(_ error: LiveTVEngineLoadError, generation: Int) {
        guard generation == self.generation, state != .stopped, state != .failed else { return }
        fail(error.failure, detail: error.detail)
    }

    // MARK: Private

    private func start(channelID: String, url: URL, archive: LiveTVArchiveRequest? = nil,
                       continuation: Bool = false, source: LiveTVCommandSource = .app) {
        // Build 14: a continuation keeps the viewer's choice. An unrequested or system pause is
        // not the viewer's, so it does not carry into a new load.
        let keepsPause = continuation && state == .paused
            && (pauseSource == .viewer || pauseSource == .pictureInPicture || pauseSource == .exclusivity)
        if !keepsPause { announcePlaybackStart() }
        invalidateCurrentStream()
        isContinuationLoad = continuation
        continuationAwaitingMotion = continuation
        hasLoadReturned = false
        activeChannelID = channelID
        activeArchive = archive
        activeURL = url
        errorMessage = nil
        failureDetail = nil
        hasStartedPlayback = false
        sourceLostWhilePaused = false
        retuneCount = 0
        lastRetuneAt = nil
        guard let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme) else {
            output?.clear(final: false)
            errorMessage = "This channel uses an unsupported stream address."
            #if os(iOS)
            playbackFailure = .unsupportedStream
            #endif
            state = .failed
            return
        }
        if continuation {
            // The picture stays as it was while the new request connects: no connecting status,
            // and the transport control stays available.
            if keepsPause {
                state = .paused
            } else {
                pauseSource = nil
                systemPauseAwaitingResume = false
                interruptionMayResumeAutomatically = false
                state = .buffering
                armContinuationTimer()
            }
        } else {
            pauseSource = nil
            systemPauseAwaitingResume = false
            interruptionMayResumeAutomatically = false
            state = .connecting
            armContinuationTimer()
        }
        log("load", "src=\(source.rawValue) archive=\(archive == nil ? 0 : 1) continuation=\(continuation ? 1 : 0) paused=\(keepsPause ? 1 : 0)")
        output?.load(url, generation: generation)
    }

    /// The startup bound for a fresh connection, and for a continuation the viewer wants playing.
    private func armContinuationTimer() {
        cancelStartupTimer()
        let current = generation
        startupTimer = scheduler.schedule(after: Self.startupTimeoutSeconds) { [weak self] in
            self?.startupTimerFired(generation: current)
        }
    }

    private func pauseForSystem() {
        cancelStartupTimer()
        cancelStallTimer()
        cancelUnrequestedPauseCheck()
        isEngineSeeking = false
        state = .paused
        output?.pause()
    }

    private func markStarted() {
        if !hasStartedPlayback, let activeArchive { onArchiveEvent?(.started(activeArchive)) }
        hasStartedPlayback = true
    }

    /// Build 14: the engine is already paused; record why without pausing it again.
    private func acceptExternalPause(source: LiveTVCommandSource) {
        cancelStartupTimer()
        cancelStallTimer()
        isEngineSeeking = false
        systemPauseAwaitingResume = false
        interruptionMayResumeAutomatically = false
        pauseSource = source
        state = .paused
        log("engine_paused", "src=\(source.rawValue) active=\(isApplicationActive() ? 1 : 0)")
    }

    private func scheduleUnrequestedPauseCheck() {
        cancelUnrequestedPauseCheck()
        let current = generation
        unrequestedPauseCheck = scheduler.schedule(after: Self.unrequestedPauseGraceSeconds) { [weak self] in
            self?.unrequestedPauseCheckFired(generation: current)
        }
    }

    private func cancelUnrequestedPauseCheck() {
        unrequestedPauseCheck?.cancel()
        unrequestedPauseCheck = nil
    }

    /// One bounded resume of a pause nobody asked for: not in the background, not in Picture in
    /// Picture, not after an interruption claimed it, at most `unrequestedPauseRecoveryBudget` per
    /// tune and `unrequestedPauseRecoverySpacingSeconds` apart. Anything else stays paused for the
    /// viewer, with the reason in the log. Never a repeating timer: each resume needs a new pause.
    private func unrequestedPauseCheckFired(generation: Int) {
        guard generation == self.generation else { return }
        unrequestedPauseCheck = nil
        guard state == .paused, pauseSource == .engineUnrequested else { return }
        recentUnrequestedRecoveries.removeAll { scheduler.now - $0 >= Self.unrequestedPauseRecoveryWindowSeconds }
        let spacingOK = recentUnrequestedRecoveries.last.map { scheduler.now - $0 >= Self.unrequestedPauseRecoverySpacingSeconds } ?? true
        let reason: String? = if !isApplicationActive() { "background" }
            else if isTransportInPictureInPicture() { "pip" }
            else if sourceLostWhilePaused { "source_lost" }
            else if recentUnrequestedRecoveries.count >= Self.unrequestedPauseRecoveryBudget { "budget" }
            else if !spacingOK { "spacing" }
            else { nil }
        if let reason {
            log("recovery_skipped", "reason=\(reason) used=\(unrequestedPauseRecoveries)")
            return
        }
        unrequestedPauseRecoveries += 1
        recentUnrequestedRecoveries.append(scheduler.now)
        let next: LiveTVPlaybackState = hasStartedPlayback ? .buffering : .connecting
        resumeCommand(source: .recovery, to: next)
        // The resume is bounded the same way as any other wait for motion.
        if next == .buffering { armStallTimer() } else { armContinuationTimer() }
    }

    private func deferredRetuneFired(generation: Int) {
        guard generation == self.generation else { return }
        deferredRetune = nil
        switch state {
        case .connecting, .playing, .buffering: performRetune()
        case .paused: sourceLostWhilePaused = true
        case .stopped, .failed: break
        }
    }

    private func performRetune() {
        guard let url = activeURL, let output else { return }
        retuneCount += 1
        lastRetuneAt = scheduler.now
        isRetuneInFlight = true
        // A full reload clears the latch when its load returns or playback resumes.
        if output.recoverLiveSource(url, generation: generation) { isRetuneInFlight = false }
    }

    private func startupTimerFired(generation: Int) {
        guard generation == self.generation else { return }
        startupTimer = nil
        // Build 14: a continuation that the viewer wants playing is bounded the same way.
        guard state == .connecting || (continuationAwaitingMotion && state == .buffering) else { return }
        log("timeout", "kind=startup continuation=\(continuationAwaitingMotion ? 1 : 0)")
        fail(.startupTimeout, detail: nil)
    }

    private func armStallTimer() {
        guard state == .buffering || (isEngineSeeking && state == .playing), stallTimer == nil else { return }
        let current = generation
        stallTimer = scheduler.schedule(after: Self.stallTimeoutSeconds) { [weak self] in
            self?.stallTimerFired(generation: current)
        }
    }

    private func stallTimerFired(generation: Int) {
        guard generation == self.generation else { return }
        stallTimer = nil
        guard state == .buffering || (isEngineSeeking && state == .playing) else { return }
        log("timeout", "kind=\(isEngineSeeking ? "seek" : "stall")")
        fail(.stalled, detail: isEngineSeeking ? "seek" : nil)
    }

    private func fail(_ failure: LiveTVPlaybackFailure, detail: String?) {
        log("failed", "failure=\(failure) started=\(hasStartedPlayback ? 1 : 0)")
        #if os(iOS) || KYRO_STANDALONE_TESTS
        KyroLifecycleJournal.record("livetv", "session_failed", "\(failure) detail=\(detail ?? "none")")
        if !playsAudioOnly, requestedMusicPlayback.canFallBack(after: failure, detail: detail),
           let channelID = activeChannelID, let url = activeURL {
            playsAudioOnly = true
            KyroLifecycleJournal.record("livetv", "music_audio_fallback", "reason=audio_bridge")
            start(channelID: channelID, url: url)
            return
        }
        if let activeArchive, !hasStartedPlayback, onArchiveStartFailure?(activeArchive, failure) == true {
            return
        }
        #else
        KyroLifecycleJournal.record("livetv", "session_failed", "\(failure)")
        #endif
        invalidateCurrentStream()
        output?.clear(final: false)
        errorMessage = failure.message
        failureDetail = detail
        #if os(iOS)
        playbackFailure = failure
        #endif
        state = .failed
    }

    private func invalidateCurrentStream() {
        generation &+= 1
        cancelStartupTimer()
        cancelStallTimer()
        cancelUnrequestedPauseCheck()
        isEngineSeeking = false
        isContinuationLoad = false
        continuationAwaitingMotion = false
        lastLoggedEnginePhase = nil
        deferredRetune?.cancel()
        deferredRetune = nil
        isRetuneInFlight = false
    }

    private func cancelStartupTimer() {
        startupTimer?.cancel()
        startupTimer = nil
    }

    private func cancelStallTimer() {
        stallTimer?.cancel()
        stallTimer = nil
    }
}

/// Build 14: the session is what the archive seek coordinator drives.
extension LiveTVPlayerSession: LiveTVArchiveSeekSession {}

extension LiveTVPlaybackDiagnosticsReport {
    /// Build 14: the controller's state for the report header.
    @MainActor
    static func snapshot(of controller: LiveTVPlaybackController) -> Snapshot {
        Snapshot(state: "\(controller.state)", pauseSource: controller.pauseSource?.rawValue ?? "none",
                 session: controller.sessionSerial, request: controller.generation,
                 archive: controller.activeArchive != nil, continuation: controller.isContinuationLoad,
                 engineSeeking: controller.isEngineSeeking, recoveriesUsed: controller.unrequestedPauseRecoveries)
    }
}

/// The Live TV player session: one AetherEngine, created on first playback and kept for the
/// session's lifetime, so rotation, channel switches and reopening Live TV reuse one engine.
/// `LiveTVService` owns the only production instance. This type is AetherEngine-free; the
/// engine is reached through `LiveTVEngineDriving`.
@MainActor
@Observable
final class LiveTVPlayerSession: LiveTVPlaybackOutput {
    let controller: LiveTVPlaybackController
    private(set) var engine: (any LiveTVEngineDriving)?
    @ObservationIgnored private(set) var enginesCreated = 0

    var state: LiveTVPlaybackState { controller.state }
    var errorMessage: String? { controller.errorMessage }
    var failureDetail: String? { controller.failureDetail }
    var isPaused: Bool { controller.isPaused }
    var canRetry: Bool { controller.canRetry }
    var activeChannelID: String? { controller.activeChannelID }
    /// Build 165: the archive request playing, nil while live.
    var activeArchive: LiveTVArchiveRequest? { controller.activeArchive }
    /// Build 165: seconds into the loaded source. Polled by the overlay while it is visible.
    /// Build 12: while an archive seek is on its way this is where the viewer asked to be, so a
    /// second skip adds to the first and the position bar does not snap back while the engine moves.
    var playbackPosition: Double? { pendingArchivePosition ?? engine?.playbackPosition }

    /// Build 12: the engine position the newest archive seek asked for, until it lands, is replaced,
    /// or a new load starts. Observed, so the timeline redraws on the press, not on its next tick.
    private(set) var pendingArchivePosition: Double?
    @ObservationIgnored private var archiveSeekSerial = 0
    @ObservationIgnored private var preservingArchiveSeekForFormatFallback = false

    @ObservationIgnored private let makeEngine: @MainActor () throws -> any LiveTVEngineDriving
    @ObservationIgnored private let isOtherVideoActive: @MainActor () -> Bool
    @ObservationIgnored private let scheduler: any LiveTVScheduling
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    /// Build 12: the load being timed, and what the next load is for.
    @ObservationIgnored private(set) var loadTimeline: LiveTVLoadTimeline?
    @ObservationIgnored private var nextLoadPurpose: LiveTVLoadTimeline.Purpose?
    @ObservationIgnored private var firstFrameGrace: LiveTVTimerHandle?
    /// Receives one `load_timing` line per load. Tests replace it.
    @ObservationIgnored var onLoadTiming: (String) -> Void = { detail in
        KyroLifecycleJournal.record("livetv", "load_timing", detail)
    }
    @ObservationIgnored private var audioSessionClaim: AetherAudioSessionOwnership.Claim?
    @ObservationIgnored private var startupTrace: LiveTVStartupTrace?
    @ObservationIgnored private var playingReadyGeneration: Int?
    /// Fired only after the controller accepts a playing transition for its current generation.
    @ObservationIgnored var onPlayingReady: ((String, Int) -> Void)?
    #if os(iOS)
    @ObservationIgnored private(set) var playbackChannel: LiveTVChannel?
    #endif

    init(scheduler: any LiveTVScheduling,
         makeEngine: @escaping @MainActor () throws -> any LiveTVEngineDriving,
         isOtherVideoActive: @escaping @MainActor () -> Bool,
         isOwnPictureInPictureEngaged: @escaping @MainActor () -> Bool = { false }) {
        let controller = LiveTVPlaybackController(scheduler: scheduler)
        self.controller = controller
        self.scheduler = scheduler
        self.makeEngine = makeEngine
        self.isOtherVideoActive = isOtherVideoActive
        controller.output = self
        controller.isTransportInPictureInPicture = isOwnPictureInPictureEngaged
        audioSessionClaim = AetherAudioSessionOwnership.Claim(isHoldingAudio: { [weak controller] in
            controller?.holdsAudio ?? false
        })
    }

    func play(_ channel: LiveTVChannel, startupTrace: LiveTVStartupTrace? = nil) {
        // Build 165: the live stream of a channel playing from its archive is a new tune (Return to Live).
        if controller.activeChannelID == channel.id, controller.activeArchive == nil, controller.holdsAudio {
            startupTrace?.finish(.incomplete)
            return
        }
        #if os(iOS)
        playbackChannel = channel
        #endif
        self.startupTrace?.finish(.incomplete)
        // Only one video engine plays at a time: a Silo movie in Picture in Picture keeps its own.
        guard !isOtherVideoActive() else {
            startupTrace?.record("player_request_rejected_other_video_active")
            controller.refuse(channelID: channel.id, url: channel.streamURL, failure: .otherVideoActive,
                              musicPlayback: channel.musicPlayback)
            return
        }
        self.startupTrace = startupTrace
        let returnsToLive = controller.activeChannelID == channel.id && controller.activeArchive != nil
        nextLoadPurpose = returnsToLive ? .returnToLive : Self.livePurpose(startupTrace, holdsAudio: controller.holdsAudio)
        controller.play(channelID: channel.id, url: channel.streamURL, musicPlayback: channel.musicPlayback)
        nextLoadPurpose = nil
    }

    /// What a viewer tune is, for the load timeline: the startup trace's kind where there is one.
    private static func livePurpose(_ trace: LiveTVStartupTrace?, holdsAudio: Bool) -> LiveTVLoadTimeline.Purpose {
        #if os(iOS)
        if let trace {
            switch trace.kind {
            case .fresh: return .tune
            case .channelSwitch: return .channelSwitch
            case .sports: return .sports
            }
        }
        #endif
        return holdsAudio ? .channelSwitch : .tune
    }

    private static func archivePurpose(_ request: LiveTVArchiveRequest?) -> LiveTVLoadTimeline.Purpose {
        request?.kind == .startOver ? .startOver : .catchup
    }

    /// Build 165: plays `request` from the channel's archive through the same engine and session.
    /// The live stream stops first (one connection to the provider at a time).
    /// Build 14: `continuation` is an archive seek's provider re-request: the same viewing, so the
    /// viewer's pause carries over and no connecting status shows. The seek coordinator sets the
    /// landing target for the new request once it starts.
    func playArchive(_ channel: LiveTVChannel, url: URL, request: LiveTVArchiveRequest, continuation: Bool = false) {
        #if os(iOS)
        playbackChannel = channel
        #endif
        startupTrace?.finish(.incomplete)
        startupTrace = nil
        guard !isOtherVideoActive() else {
            controller.refuse(channelID: channel.id, url: url, failure: .otherVideoActive)
            return
        }
        nextLoadPurpose = Self.archivePurpose(request)
        controller.play(channelID: channel.id, url: url, archive: request, continuation: continuation)
        nextLoadPurpose = nil
    }

    /// Build 14: what the video surface shows. A continuation never shows connecting.
    var surfaceStatus: LiveTVSurfaceStatus { LiveTVSurfaceStatus(state: controller.state) }

    /// Build 14: the loaded archive can take a seek now (its load returned and nothing failed).
    var isArchiveSeekReady: Bool {
        guard controller.activeArchive != nil, let engine, controller.hasLoadReturned else { return false }
        return engine.isReadyForSeek
            && (controller.state == .playing || controller.state == .paused || controller.state == .buffering)
    }

    func recordPlaybackEvent(_ event: String, _ detail: String) { controller.record(event, detail) }

    /// Build 14: the engine's own position, without the pending seek target.
    var observedEnginePosition: Double? { engine?.playbackPosition }

    /// Build 165: another URL form for the archive request that just failed to start.
    func restartArchive(url: URL) {
        nextLoadPurpose = Self.archivePurpose(controller.activeArchive)
        // This is the same logical request. A minute-landing correction waiting for the
        // first playable item should survive a provider URL-format fallback.
        preservingArchiveSeekForFormatFallback = true
        defer {
            preservingArchiveSeekForFormatFallback = false
            nextLoadPurpose = nil
        }
        controller.restartArchive(url: url)
    }

    /// Build 165: a seek inside the loaded archive. False means a new request is needed.
    func seekArchive(toEnginePosition seconds: Double) async -> Bool {
        guard let serial = beginArchiveSeek(toEnginePosition: max(0, seconds)) else { return false }
        let outcome = await performArchiveSeek(serial: serial)
        // This entry point has no re-request of its own to hand the pending position to.
        if outcome == .refused || outcome == .unconfirmed, isLatestArchiveSeek(serial) { pendingArchivePosition = nil }
        return outcome == .landed
    }

    /// Build 12: records where the viewer asked to be and makes this the newest seek. Synchronous,
    /// so the position bar and a following skip see the target before any await. Nil when nothing
    /// seekable is loaded.
    /// A negative position lies before the request's start: only a new request reaches it, and
    /// `performArchiveSeek` refuses it without asking the engine.
    func beginArchiveSeek(toEnginePosition seconds: Double) -> Int? {
        guard controller.activeArchive != nil, engine != nil, seconds.isFinite else { return nil }
        archiveSeekSerial &+= 1
        pendingArchivePosition = seconds
        return archiveSeekSerial
    }

    /// Build 12: sends the newest seek to the engine. Latest wins: anything that began after it,
    /// and any load or stop, turns its answer into `.superseded`. A refusal keeps the pending
    /// position for the re-request that follows; a landing clears it.
    func performArchiveSeek(serial: Int) async -> LiveTVArchiveSeekOutcome {
        guard serial == archiveSeekSerial, let target = pendingArchivePosition, let engine,
              let request = controller.activeArchive else { return .superseded }
        guard target >= 0 else { return .refused }
        let generation = controller.generation
        let outcome = await engine.seekArchivePosition(to: target)
        guard serial == archiveSeekSerial, controller.generation == generation,
              controller.activeArchive == request else { return .superseded }
        // Build 14: a refused or unconfirmed seek keeps its target for the recovery that follows
        // (a re-request); the coordinator abandons it when no recovery happens.
        if outcome == .landed || outcome == .superseded { pendingArchivePosition = nil }
        return outcome
    }

    /// Build 12: no newer seek, load or stop has happened since `serial` began.
    func isLatestArchiveSeek(_ serial: Int) -> Bool {
        serial == archiveSeekSerial && pendingArchivePosition != nil
    }

    /// Build 12: gives up a refused seek whose re-request will not happen (the archive changed,
    /// or a bounded wait ran out), so the bar shows the engine's real position again.
    func abandonArchiveSeek(_ serial: Int) {
        guard serial == archiveSeekSerial else { return }
        pendingArchivePosition = nil
    }

    private func cancelArchiveSeeks() {
        archiveSeekSerial &+= 1
        if pendingArchivePosition != nil { pendingArchivePosition = nil }
    }

    func retry() {
        guard controller.canRetry, let channelID = controller.activeChannelID, let url = controller.activeURL else { return }
        startupTrace?.finish(.incomplete)
        guard !isOtherVideoActive() else {
            controller.refuse(channelID: channelID, url: url, failure: .otherVideoActive)
            return
        }
        nextLoadPurpose = .retry
        controller.retry()
        nextLoadPurpose = nil
    }

    func togglePlayback() {
        if controller.state == .failed { retry() } else { controller.togglePlayback() }
    }

    func stop(source: LiveTVCommandSource = .app) {
        startupTrace?.finish(.incomplete)
        startupTrace = nil
        controller.stop(source: source)
    }

    // MARK: LiveTVPlaybackOutput

    func load(_ url: URL, generation: Int) {
        startupTrace?.record("player_initialization_requested")
        finishLoadTimeline(.replaced)
        if !preservingArchiveSeekForFormatFallback { cancelArchiveSeeks() }
        let purpose = nextLoadPurpose ?? .other
        nextLoadPurpose = nil
        let isEngineWarm = (engine != nil)
        let initStartedAt = ProcessInfo.processInfo.systemUptime
        guard let engine = resolveEngine() else {
            startupTrace?.record("player_engine_initialization_failed")
            startupTrace = nil
            controller.loadFailed(LiveTVEngineLoadError(failure: .engineUnavailable, detail: nil), generation: generation)
            return
        }
        startupTrace?.record("player_engine_ready", detail: isEngineWarm ? "engine_warm" : "engine_cold_initialized")
        let engineInitMS: Double? = isEngineWarm ? nil : (ProcessInfo.processInfo.systemUptime - initStartedAt) * 1_000
        loadTask?.cancel()
        // Stop the outgoing stream first so nothing it publishes while the load task is being
        // scheduled is tagged with the new generation.
        #if os(iOS)
        let stopStartedAt = ProcessInfo.processInfo.systemUptime
        #endif
        engine.stop(final: false, releaseAudioSession: false)
        #if os(iOS)
        let stopMS = (ProcessInfo.processInfo.systemUptime - stopStartedAt) * 1_000
        #endif
        let route: LiveTVStreamRoute
        if let archive = controller.activeArchive {
            route = .archive(durationSeconds: max(60, archive.programmeEnd.timeIntervalSince(archive.requestStart)))
        } else {
            route = controller.playsAudioOnly ? .audioOnly : LiveTVStreamRoute(url: url)
        }
        if let liveTVEngine = engine as? AetherLiveTVEngine {
            liveTVEngine.prepareRuntimeDiagnostics(sessionID: startupTrace?.id ?? UUID(), generation: generation, route: route)
        }
        loadTimeline = LiveTVLoadTimeline(purpose: purpose, route: route, generation: generation,
                                          startedAt: scheduler.now, engineInitMS: engineInitMS)
        #if os(iOS)
        let trace = startupTrace
        trace?.recordEnginePreparation(route: route, stopMS: stopMS)
        let scheduledAt = ProcessInfo.processInfo.systemUptime
        #endif
        loadTask = Task { @MainActor [weak self] in
            guard !Task.isCancelled, self?.controller.generation == generation else { return }
            #if os(iOS)
            trace?.recordLoadDispatch(ms: (ProcessInfo.processInfo.systemUptime - scheduledAt) * 1_000)
            #endif
            do {
                try await engine.load(url, route: route)
                self?.markLoadTimeline(generation: generation, at: self?.scheduler.now ?? 0) { $0.loadReturned(at: $1) }
                self?.controller.loadReturned(generation: generation)
            } catch is CancellationError {
                // A newer load or a stop superseded this one; the successor owns the session.
            } catch let error as LiveTVEngineLoadError {
                guard let self, controller.generation == generation else { return }
                controller.loadFailed(error, generation: generation)
                if controller.state == .failed {
                    startupTrace?.record("playback_failed")
                    startupTrace = nil
                }
            } catch {
                guard let self, controller.generation == generation else { return }
                controller.loadFailed(LiveTVEngineLoadError(failure: .unknown, detail: nil), generation: generation)
                startupTrace?.record("playback_failed")
                startupTrace = nil
            }
        }
    }

    func recoverLiveSource(_ url: URL, generation: Int) -> Bool {
        if engine?.recoverLiveSource() == true { return true }
        nextLoadPurpose = .retune
        load(url, generation: generation)
        return false
    }

    func resume() { engine?.play() }

    func pause() { engine?.pause() }

    func clear(final: Bool) {
        // A final clear is a stop; any other is a failure or a refusal showing Retry.
        finishLoadTimeline(final ? .stopped : .failed)
        cancelArchiveSeeks()
        loadTask?.cancel()
        loadTask = nil
        guard let engine else { return }
        let release = final && (audioSessionClaim.map { AetherAudioSessionOwnership.canReleaseSharedSession(excluding: $0) } ?? false)
        engine.stop(final: final, releaseAudioSession: release)
    }

    // MARK: Private

    private func resolveEngine() -> (any LiveTVEngineDriving)? {
        if let engine { return engine }
        guard let created = try? makeEngine() else { return nil }
        created.onPhase = { [weak self] phase in
            // Timed when the engine publishes, not when the tagged event is handled.
            let publishedAt = self?.scheduler.now ?? 0
            self?.deliver { [weak self] controller, generation in
                let previous = controller.state
                controller.phaseChanged(phase, generation: generation)
                if phase == .playing, controller.state == .playing {
                    self?.markLoadTimeline(generation: generation, at: publishedAt) { $0.motion(at: $1) }
                }
                if phase == .playing, previous != .playing, controller.state == .playing {
                    self?.startupTrace?.record("playing_motion_ready")
                    self?.startupTrace = nil
                    if let channelID = controller.activeChannelID,
                       self?.playingReadyGeneration != generation {
                        self?.playingReadyGeneration = generation
                        self?.onPlayingReady?(channelID, generation)
                    }
                }
                if controller.state == .failed {
                    self?.startupTrace?.record("playback_failed")
                    self?.startupTrace = nil
                }
            }
        }
        created.onLiveSourceReset = { [weak self] in
            self?.deliver { controller, generation in controller.liveSourceReset(generation: generation) }
        }
        created.onSystemInterruption = { [weak self] in
            self?.deliver { controller, _ in controller.pauseForSystemInterruption() }
        }
        created.onSystemInterruptionEnded = { [weak self] in
            self?.deliver { controller, _ in controller.resumeAfterSystemInterruption() }
        }
        created.onAudioRouteLost = { [weak self] in
            self?.deliver { controller, _ in controller.pauseForSystemInterruption(canResumeAutomatically: false) }
        }
        if let reporter = created as? LiveTVFirstFrameReporting {
            reporter.onFirstFrame = { [weak self] in
                let publishedAt = self?.scheduler.now ?? 0
                self?.deliver { [weak self] _, generation in
                    self?.markLoadTimeline(generation: generation, at: publishedAt) { $0.firstFrame(at: $1) }
                }
            }
        }
        engine = created
        enginesCreated += 1
        return created
    }

    /// Build 12: applies a milestone to the load it belongs to and writes the line once the load
    /// is fully on screen. Motion without a first-frame signal waits a bounded grace for it.
    private func markLoadTimeline(generation: Int, at time: Double, _ mark: (inout LiveTVLoadTimeline, Double) -> Void) {
        guard var timeline = loadTimeline, timeline.generation == generation else { return }
        mark(&timeline, time)
        loadTimeline = timeline
        if timeline.isComplete {
            finishLoadTimeline(.completed)
        } else if timeline.motionAt != nil, firstFrameGrace == nil {
            firstFrameGrace = scheduler.schedule(after: LiveTVLoadTimeline.firstFrameGraceSeconds) { [weak self] in
                guard let self, self.loadTimeline?.generation == generation else { return }
                self.firstFrameGrace = nil
                self.finishLoadTimeline(.noFrame)
            }
        }
    }

    private func finishLoadTimeline(_ outcome: LiveTVLoadTimeline.Outcome) {
        firstFrameGrace?.cancel()
        firstFrameGrace = nil
        guard let timeline = loadTimeline else { return }
        loadTimeline = nil
        onLoadTiming(timeline.journalDetail(outcome))
    }

    /// Tags an engine event with the generation current when the engine published it, then
    /// handles it once the engine has finished its own state change, never re-entrantly.
    private func deliver(_ event: @escaping @MainActor (LiveTVPlaybackController, Int) -> Void) {
        let generation = controller.generation
        Task { @MainActor [weak self] in
            guard let self else { return }
            event(controller, generation)
        }
    }
}

/// Auto-hiding player controls. Controls hide after a short idle period, and only while video is
/// playing or buffering with no overlay open. Connecting, paused and failed always show them.
/// The model owns one cancellable, generation-tagged timer and never touches playback.
@MainActor
@Observable
final class LiveTVControlsVisibility {
    static let hideDelaySeconds: Double = 3

    private(set) var isVisible = true
    var isHideTimerArmed: Bool { hideTimer != nil }

    @ObservationIgnored private let scheduler: any LiveTVScheduling
    @ObservationIgnored private var hideTimer: LiveTVTimerHandle?
    @ObservationIgnored private var generation = 0
    @ObservationIgnored private var state: LiveTVPlaybackState = .stopped
    @ObservationIgnored private var isOverlayPresented = false
    /// Build 162: VoiceOver is running. Controls that vanish under a VoiceOver cursor cannot be
    /// reached, so they stay up and a tap does not hide them.
    @ObservationIgnored private var isAccessibilityPinned = false

    init(scheduler: any LiveTVScheduling) {
        self.scheduler = scheduler
    }

    /// Build 14: buffering hides like playing. Forcing the controls up on every rebuffer brought
    /// chrome back over the video each time the stream hiccuped, another transient pop-up.
    private var mayAutoHide: Bool {
        (state == .playing || state == .buffering) && !isOverlayPresented && !isAccessibilityPinned
    }

    /// Call when the playback state or the presence of a sheet changes, and when a player appears.
    /// A player opened over a stream that is already playing sees no state change; without this
    /// call on appear the model stays `stopped`, never hides and ignores taps (Build 161 full
    /// screen, device recording 2:49–2:58).
    func update(state: LiveTVPlaybackState, isOverlayPresented: Bool) {
        self.state = state
        self.isOverlayPresented = isOverlayPresented
        reevaluate()
    }

    /// Call when VoiceOver starts or stops.
    func setAccessibilityPinned(_ pinned: Bool) {
        guard pinned != isAccessibilityPinned else { return }
        isAccessibilityPinned = pinned
        reevaluate()
    }

    private func reevaluate() {
        if mayAutoHide {
            if isVisible, hideTimer == nil { armHideTimer() }
        } else {
            cancelHideTimer()
            isVisible = true
        }
    }

    /// A tap on the video: hide when shown, show when hidden. Ignored while the controls must stay up.
    func toggle() {
        guard mayAutoHide else { return }
        if isVisible {
            cancelHideTimer()
            isVisible = false
        } else {
            isVisible = true
            armHideTimer()
        }
    }

    /// Any use of a control restarts the idle period.
    func interact() {
        isVisible = true
        if mayAutoHide { armHideTimer() }
    }

    /// A channel change shows the controls again.
    func channelChanged() { interact() }

    /// The player is closing: no timer may outlive it.
    func cancel() {
        // A stopped state means a late interaction cannot re-arm anything until the next update.
        state = .stopped
        cancelHideTimer()
        isVisible = true
    }

    private func armHideTimer() {
        cancelHideTimer()
        let current = generation
        hideTimer = scheduler.schedule(after: Self.hideDelaySeconds) { [weak self] in
            self?.hideTimerFired(generation: current)
        }
    }

    private func hideTimerFired(generation: Int) {
        guard generation == self.generation else { return }
        hideTimer = nil
        guard mayAutoHide else { return }
        isVisible = false
    }

    private func cancelHideTimer() {
        generation &+= 1
        hideTimer?.cancel()
        hideTimer = nil
    }
}

/// Result of an M3U parse, including whether the channel cap stopped import while more entries remain.
struct LiveTVM3UParseResult: Sendable, Equatable {
    let channels: [LiveTVChannel]
    /// True when the parser reached `limit` and at least one later EXTINF+URL pair was still present.
    let hitChannelLimit: Bool
}

/// Live TV catalog capacity, shared by import, the channel snapshot and Sports Hub matching.
enum LiveTVCatalogLimits {
    /// Shared production cap for imports, persistence, browsing, and Sports Hub matching.
    static let productionMaximumChannels = 100_000
    static let maximumChannels = productionMaximumChannels
    static let maximumPlaylistBytes = 110 * 1024 * 1024
}

enum LiveTVM3UParser {
    /// Incremental parser over the downloaded bytes. It decodes one line and returns at most one
    /// store batch at a time, avoiding the former full UTF-8/Latin-1 string, split-line array, and
    /// channel array living together. Deduplication and stable-ID behavior match `parseResult`.
    struct StreamingScanner {
        private let data: Data
        private let providerID: UUID
        private let limit: Int
        private var cursor: Data.Index
        private var pending: (name: String, attributes: [String: String])?
        /// Build 165: `#EXTM3U` attributes, the playlist-wide catch-up defaults.
        private(set) var headerAttributes: [String: String] = [:]
        private var seenIDs = Set<String>()
        private var seenEntries = Set<String>()
        private var firstCategoryByIdentity: [String: String] = [:]
        private var accepted = 0
        private(set) var hitChannelLimit = false
        private(set) var isFinished = false

        init(data: Data, providerID: UUID, limit: Int = LiveTVCatalogLimits.maximumChannels) throws {
            guard limit > 0 else { throw LiveTVError.invalidPlaylist }
            self.data = data
            self.providerID = providerID
            self.limit = limit
            cursor = data.startIndex
        }

        mutating func nextBatch(maximumCount: Int = 1_024) throws -> [LiveTVChannel]? {
            guard !isFinished else { return nil }
            let target = min(max(1, maximumCount), 1_024)
            var channels: [LiveTVChannel] = []
            channels.reserveCapacity(target)
            while channels.count < target, let rawLine = nextLine() {
                if Task.isCancelled { throw CancellationError() }
                let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
                if line.hasPrefix("#EXTM3U") {
                    headerAttributes.merge(LiveTVM3UParser.parseAttributes(line)) { first, _ in first }
                    continue
                }
                if line.hasPrefix("#EXTINF:") {
                    let attributes = LiveTVM3UParser.parseAttributes(line)
                    let name = LiveTVM3UParser.displayName(in: line)?
                        .trimmingCharacters(in: .whitespacesAndNewlines)
                    pending = name.flatMap { $0.isEmpty ? nil : ($0, attributes) }
                    continue
                }
                guard !line.isEmpty, !line.hasPrefix("#"), let item = pending else { continue }
                pending = nil
                guard let url = LiveTVM3UParser.webURL(line) else { continue }
                if accepted >= limit {
                    hitChannelLimit = true
                    isFinished = true
                    break
                }

                let guideID = item.attributes["tvg-id"]?.nilIfBlank
                let foldedName = item.name.folding(
                    options: [.caseInsensitive, .diacriticInsensitive],
                    locale: Locale(identifier: "en_US_POSIX")
                ).lowercased()
                let stableSource = guideID?.lowercased() ?? foldedName
                let identity = "\(stableSource)\u{1F}\(foldedName)"
                let category = item.attributes["group-title"]?.nilIfBlank ?? "Other"
                #if os(iOS) || KYRO_CHANNEL_HOST_TESTS
                guard seenEntries.insert("\(identity)\u{1F}\(category)").inserted else { continue }
                let firstCategory = firstCategoryByIdentity[identity] ?? category
                firstCategoryByIdentity[identity] = firstCategory
                let isAlternateMembership = firstCategory != category
                #else
                guard seenEntries.insert(identity).inserted else { continue }
                let isAlternateMembership = false
                #endif
                var stableID = LiveTVM3UParser.channelID(providerID: providerID, key: stableSource)
                if isAlternateMembership {
                    stableID = LiveTVM3UParser.channelID(providerID: providerID,
                                                        key: "\(identity)|category:\(category)")
                }
                if !seenIDs.insert(stableID).inserted {
                    stableID = LiveTVM3UParser.channelID(
                        providerID: providerID, key: "\(stableSource)|name:\(foldedName)"
                    )
                    guard seenIDs.insert(stableID).inserted else { continue }
                }
                channels.append(LiveTVChannel(
                    id: stableID,
                    guideID: guideID,
                    name: item.name,
                    streamURL: url,
                    logoURL: item.attributes["tvg-logo"].flatMap(LiveTVM3UParser.webURL),
                    category: category,
                    archive: .m3u(attributes: item.attributes, header: headerAttributes)
                ))
                accepted += 1
            }
            if cursor >= data.endIndex { isFinished = true }
            return channels.isEmpty && isFinished ? nil : channels
        }

        private mutating func nextLine() -> String? {
            guard cursor < data.endIndex else { return nil }
            let start = cursor
            while cursor < data.endIndex, data[cursor] != 0x0A, data[cursor] != 0x0D {
                cursor = data.index(after: cursor)
            }
            let line = data[start..<cursor]
            if cursor < data.endIndex {
                let first = data[cursor]
                cursor = data.index(after: cursor)
                if first == 0x0D, cursor < data.endIndex, data[cursor] == 0x0A {
                    cursor = data.index(after: cursor)
                }
            }
            return String(data: line, encoding: .utf8) ?? String(data: line, encoding: .isoLatin1)
        }
    }

    static func parse(data: Data, providerID: UUID, limit: Int = LiveTVCatalogLimits.maximumChannels) throws -> [LiveTVChannel] {
        try parseResult(data: data, providerID: providerID, limit: limit).channels
    }

    static func parseResult(data: Data, providerID: UUID, limit: Int = LiveTVCatalogLimits.maximumChannels) throws -> LiveTVM3UParseResult {
        var scanner = try StreamingScanner(data: data, providerID: providerID, limit: limit)
        var channels: [LiveTVChannel] = []
        while let batch = try scanner.nextBatch() {
            channels.append(contentsOf: batch)
        }
        return LiveTVM3UParseResult(channels: channels, hitChannelLimit: scanner.hitChannelLimit)
    }

    private static func channelID(providerID: UUID, key: String) -> String {
        "\(providerID.uuidString):\(hex(SHA256.hash(data: Data("\(providerID.uuidString)|\(key)".utf8))))"
    }

    private static let hexDigits = Array("0123456789abcdef".utf8)

    /// Lowercase hex, byte-for-byte what `String(format: "%02x")` per byte produced, without
    /// 32 formatter calls per channel (1.3 million for a 40,000-channel playlist).
    static func hex<Bytes: Sequence>(_ bytes: Bytes) -> String where Bytes.Element == UInt8 {
        var output: [UInt8] = []
        output.reserveCapacity(64)
        for byte in bytes {
            output.append(hexDigits[Int(byte >> 4)])
            output.append(hexDigits[Int(byte & 0x0F)])
        }
        return String(decoding: output, as: UTF8.self)
    }

    private static func webURL(_ value: String) -> URL? {
        guard let components = URLComponents(string: value),
              ["http", "https"].contains(components.scheme?.lowercased() ?? ""),
              components.host != nil,
              let url = components.url else { return nil }
        return url
    }

    private static func displayName(in line: String) -> String? {
        var isQuoted = false
        for index in line.indices {
            if line[index] == "\"" { isQuoted.toggle() }
            if line[index] == ",", !isQuoted {
                return String(line[line.index(after: index)...])
            }
        }
        return nil
    }

    /// Compiled once: a 40,000-channel playlist would otherwise compile it 40,000 times.
    private static let attributePattern = try? NSRegularExpression(pattern: #"([A-Za-z0-9_-]+)="([^"]*)""#)

    static func parseAttributes(_ line: String) -> [String: String] {
        guard let regex = attributePattern else { return [:] }
        let range = NSRange(line.startIndex..<line.endIndex, in: line)
        var result: [String: String] = [:]
        for match in regex.matches(in: line, range: range) {
            guard let keyRange = Range(match.range(at: 1), in: line),
                  let valueRange = Range(match.range(at: 2), in: line) else { continue }
            result[String(line[keyRange]).lowercased()] = String(line[valueRange])
        }
        return result
    }
}

private extension String {
    var nilIfBlank: String? {
        let value = trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}

/// Safely removes obsolete IPTV VOD cache directories and preferences left over from Builds 98–111
/// (iOS) or 93–104 (tvOS) without touching Live TV channels, EPG, or Silo state.
enum LiveTVLegacyVODCleanup {
    static let defaultCacheFolderName = "IPTVVOD"
    static let preferenceKeyPrefix = "kyro.iptvvod."

    static func purgeObsoleteArtifacts(
        defaults: UserDefaults = .standard,
        cachesDirectory: URL? = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first,
        appSupportDirectory: URL? = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first,
        fileManager: FileManager = .default
    ) {
        for base in [cachesDirectory, appSupportDirectory].compactMap({ $0 }) {
            let legacyDir = base.appendingPathComponent(defaultCacheFolderName, isDirectory: true)
            if fileManager.fileExists(atPath: legacyDir.path) {
                try? fileManager.removeItem(at: legacyDir)
            }
        }
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix(preferenceKeyPrefix) {
            defaults.removeObject(forKey: key)
        }
    }
}
