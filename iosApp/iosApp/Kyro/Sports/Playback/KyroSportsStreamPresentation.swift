import Foundation

/// What one stream row shows in the Sports Hub stream picker and the player's Other Streams
/// sheet. Built from matcher output and this session's playback results; it keeps two facts
/// apart: whether event metadata names the game (evidence), and whether the stream started
/// (status). Neither one proves what the video shows.
struct KyroSportsStreamRowModel: Identifiable, Equatable {
    enum Status: Equatable {
        case nowPlaying
        case connecting
        /// Started playing earlier in this session.
        case played
        case didNotPlay
        /// Strong event evidence; not tried yet.
        case eventMatch
        /// Some event evidence; not tried yet.
        case possibleMatch
        /// Picked from channel search.
        case fromSearch
        /// A channel of the listed network with no event evidence.
        case unconfirmed
    }

    let id: String
    let channelID: String
    /// Trimmed, single-spaced name for display. Long names truncate in the view.
    let displayName: String
    /// The catalog name, for accessibility and the long-press menu.
    let fullName: String
    let logoURL: URL?
    let programmeTitle: String?
    let programmeStart: Date?
    let programmeEnd: Date?
    let status: Status
    /// One short reason, instead of the matcher's scoring notes.
    let evidence: String
    let isCurrent: Bool
    /// Build 162: it did not play because the provider answered "not found" for it.
    var isUnavailableAtSource = false
    /// The ranking's pick: "Recommended" for a confirmed match, "Best possible match" otherwise.
    let recommendation: String?
    /// Kind of broadcast, quality (listed or measured) and feed, e.g. "Game feed · 4K HDR · listed".
    let broadcastDetail: String?

    var statusLabel: String {
        switch status {
        case .nowPlaying: "Now playing"
        case .connecting: "Connecting"
        case .played: "Played"
        case .didNotPlay: isUnavailableAtSource ? "Not live at provider" : "Didn't play"
        case .eventMatch: "Event match"
        case .possibleMatch: "Possible"
        case .fromSearch: "From search"
        case .unconfirmed: "Unconfirmed"
        }
    }

    /// Other Streams' tier: 0 started this session (or is starting), 1 untried, 2 failed.
    var switchingRank: Int {
        switch status {
        case .nowPlaying, .played, .connecting: 0
        case .eventMatch, .possibleMatch, .fromSearch, .unconfirmed: 1
        case .didNotPlay: 2
        }
    }

    /// Whether choosing the row does anything: the stream on screen only reacts when it failed.
    var isSelectable: Bool { !isCurrent || status == .didNotPlay }

    var accessibilityLabel: String {
        var parts = [fullName, statusLabel, evidence] + [recommendation, broadcastDetail].compactMap { $0 }
        if let programmeTitle { parts.insert("Showing \(programmeTitle)", at: 1) }
        return parts.joined(separator: ", ")
    }

    var accessibilityHint: String {
        if isCurrent { return status == .didNotPlay ? "Tries this stream again" : "Playing now" }
        return "Plays this stream"
    }

    init(match: KyroSportsStreamMatch, status playback: KyroSportsStreamStatus, isCurrent: Bool,
         currentProgramme: EPGProgram? = nil) {
        id = match.id
        channelID = match.channel.id
        fullName = match.channel.name
        displayName = Self.displayName(match.channel.name)
        logoURL = match.channel.logoURL
        // The matched listing first: it is the evidence. Otherwise what the guide says is on now.
        let programme = match.program ?? currentProgramme
        programmeTitle = programme.map { [$0.title, $0.subtitle].compactMap { $0 }.joined(separator: " · ") }
        programmeStart = programme?.start
        programmeEnd = programme?.end
        self.isCurrent = isCurrent
        evidence = Self.evidence(for: match)
        status = Self.status(match: match, playback: playback, isCurrent: isCurrent)
        recommendation = Self.recommendation(for: match)
        broadcastDetail = Self.broadcastDetail(for: match)
    }

    static func recommendation(for match: KyroSportsStreamMatch) -> String? {
        guard let broadcast = match.broadcast, match.source == .guide || match.source == .channelName else { return nil }
        if broadcast.isRememberedPick { return "You watched this" }
        guard broadcast.isRecommended else { return nil }
        return match.isAutoPlayEligible ? "Recommended" : "Best possible match"
    }

    static func broadcastDetail(for match: KyroSportsStreamMatch) -> String? {
        var parts: [String] = []
        if let broadcast = match.broadcast, match.source != .broadcaster { parts.append(broadcast.kind.label) }
        if let quality = match.broadcast?.qualityLabel { parts.append(quality) }
        parts.append(contentsOf: explicitFeedLabels(match.channel.name))
        if match.broadcast?.isFailing == true {
            parts.append("Failed recently")
        } else if match.broadcast?.isUnstable == true {
            // This device's own history: two stalls within 2 h or two failures within 6 h, not yet
            // followed by two clean starts. It is why a higher-quality feed may sit lower.
            parts.append("Unstable recently")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    static func explicitFeedLabels(_ name: String) -> [String] {
        let words = KyroSportsStreamMatcher.phraseTokens(name)
        let home = ["home feed", "home broadcast", "home stream"].contains {
            KyroSportsStreamMatcher.contains($0.components(separatedBy: " "), in: words)
        }
        let away = ["away feed", "away broadcast", "away stream", "road feed"].contains {
            KyroSportsStreamMatcher.contains($0.components(separatedBy: " "), in: words)
        }
        let languageNames = ["spanish": "Spanish", "espanol": "Spanish", "french": "French", "francais": "French",
                             "english": "English", "portuguese": "Portuguese", "portugues": "Portuguese",
                             "german": "German", "deutsch": "German", "italian": "Italian"]
        let languages = Set(words.compactMap { languageNames[$0] })
        var labels: [String] = home == away ? [] : [home ? "Home feed" : "Away feed"]
        if languages.count == 1, let language = languages.first { labels.append("\(language) · listed") }
        return labels
    }

    static func status(match: KyroSportsStreamMatch, playback: KyroSportsStreamStatus, isCurrent: Bool) -> Status {
        switch playback {
        case .connecting: return .connecting
        case .failed: return .didNotPlay
        case .verified: return isCurrent ? .nowPlaying : .played
        case .untested:
            if isCurrent { return .nowPlaying }
            switch match.source {
            case .manual: return .fromSearch
            case .broadcaster: return .unconfirmed
            case .guide, .channelName: return match.isAutoPlayEligible ? .eventMatch : .possibleMatch
            }
        }
    }

    static func evidence(for match: KyroSportsStreamMatch) -> String {
        switch match.source {
        case .guide: match.isAutoPlayEligible ? "Guide lists this game" : "Guide may list this game"
        case .channelName: match.isAutoPlayEligible ? "Channel name lists this game" : "Channel name may list this game"
        case .manual: "Channel search; not matched to this game"
        case .broadcaster: "Network listed for this game"
        }
    }

    static func displayName(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}

/// The picker's groups: strong event matches first, then weaker event evidence, then accepted
/// matches beyond the initial list (shown collapsed, same evidence labels), then network channels
/// nothing ties to the event (shown collapsed). Generic channels never appear.
struct KyroSportsStreamSection: Identifiable, Equatable {
    enum Kind: String, Equatable {
        /// Other Streams only: the stream on screen, in a group of its own at the top.
        case nowPlaying
        case eventMatches
        case possibleMatches
        case moreMatches
        case networkChannels
    }

    let kind: Kind
    let rows: [KyroSportsStreamRowModel]
    var id: String { kind.rawValue }

    var title: String {
        switch kind {
        case .nowPlaying: "Now playing"
        case .eventMatches: "Matches this game"
        case .possibleMatches: "Possible matches"
        case .moreMatches: "More matches"
        case .networkChannels: "Network channels"
        }
    }

    /// Collapsed groups (more matches, network channels) open by themselves only when one of their
    /// streams is playing or was tried.
    var isCollapsible: Bool { kind == .moreMatches || kind == .networkChannels }

    var startsExpanded: Bool {
        !isCollapsible || rows.contains { $0.isCurrent || $0.status == .played || $0.status == .didNotPlay }
    }

    /// Only the bounded broadcaster list is searched; the compact picker shows six rows.
    func visibleNetworkRows(showAll: Bool, query: String = "") -> [KyroSportsStreamRowModel] {
        guard kind == .networkChannels else { return rows }
        guard showAll else { return Array(rows.prefix(KyroSportsStreamMatcher.initialBroadcasters)) }
        let terms = query.trimmingCharacters(in: .whitespacesAndNewlines)
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current)
        guard !terms.isEmpty else { return rows }
        return rows.filter {
            $0.fullName.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: .current).contains(terms)
        }
    }

    /// Other Streams' order for switching away from the stream on screen: that stream alone at the
    /// top, then the usual groups with streams that played this session ahead of untried ones and
    /// streams that failed last. Order within each tier is the matcher's. Only the list changes;
    /// automatic playback and fallback keep the matcher's own order.
    static func prioritizedForSwitching(_ sections: [KyroSportsStreamSection]) -> [KyroSportsStreamSection] {
        let current = sections.flatMap(\.rows).filter(\.isCurrent)
        let others = sections.compactMap { section -> KyroSportsStreamSection? in
            let rows = section.rows.filter { !$0.isCurrent }
                .enumerated()
                .sorted { ($0.element.switchingRank, $0.offset) < ($1.element.switchingRank, $1.offset) }
                .map(\.element)
            return rows.isEmpty ? nil : KyroSportsStreamSection(kind: section.kind, rows: rows)
        }
        guard !current.isEmpty else { return others }
        return [KyroSportsStreamSection(kind: .nowPlaying, rows: current)] + others
    }

    /// The player's Other Feeds, capped at the viewer's limit: the stream on screen always stays,
    /// then at most `limit` other feeds of this event, in the order shown (event matches, possible
    /// matches, more matches). Network channels are for switching channels, not feeds of this
    /// event, so they are listed apart and never counted.
    static func cappedFeeds(_ sections: [KyroSportsStreamSection], limit: Int) -> [KyroSportsStreamSection] {
        var remaining = max(limit, 0)
        return sections.compactMap { section in
            switch section.kind {
            case .nowPlaying, .networkChannels:
                return section
            case .eventMatches, .possibleMatches, .moreMatches:
                let rows = Array(section.rows.prefix(remaining))
                remaining -= rows.count
                return rows.isEmpty ? nil : KyroSportsStreamSection(kind: section.kind, rows: rows)
            }
        }
    }

    /// `overflow` is the matcher's bounded list of accepted matches beyond `matches`. A channel
    /// appears once, in the first group that lists it.
    static func make(
        matches: [KyroSportsStreamMatch],
        overflow: [KyroSportsStreamMatch] = [],
        broadcasters: [KyroSportsStreamMatch],
        status: (String) -> KyroSportsStreamStatus,
        currentChannelID: String?,
        currentProgrammes: [String: EPGProgram] = [:],
        unavailableAtSource: Set<String> = []
    ) -> [KyroSportsStreamSection] {
        var seen = Set<String>()
        func row(_ match: KyroSportsStreamMatch) -> KyroSportsStreamRowModel? {
            guard seen.insert(match.channel.id).inserted else { return nil }
            var model = KyroSportsStreamRowModel(match: match, status: status(match.channel.id),
                                                 isCurrent: match.channel.id == currentChannelID,
                                                 currentProgramme: currentProgrammes[match.channel.id])
            model.isUnavailableAtSource = model.status == .didNotPlay
                && unavailableAtSource.contains(match.channel.id)
            return model
        }
        let strong = matches.filter { $0.isAutoPlayEligible && $0.source != .manual }.compactMap(row)
        let possible = matches.filter { !$0.isAutoPlayEligible || $0.source == .manual }.compactMap(row)
        let more = overflow.prefix(KyroSportsStreamMatcher.maximumOverflowMatches).compactMap(row)
        let network = broadcasters.compactMap(row)
        return [
            KyroSportsStreamSection(kind: .eventMatches, rows: strong),
            KyroSportsStreamSection(kind: .possibleMatches, rows: possible),
            KyroSportsStreamSection(kind: .moreMatches, rows: more),
            KyroSportsStreamSection(kind: .networkChannels, rows: network),
        ].filter { !$0.rows.isEmpty }
    }
}

/// How many other feeds of the same event the player lists: the top 5 by default, or 10.
enum KyroSportsOtherFeedsLimit: String, CaseIterable, Identifiable, Sendable {
    case top5 = "5"
    case top10 = "10"

    static let defaultsKey = "kyro.sports.otherFeedsLimit.v1"
    static let standard = Self.top5

    var id: String { rawValue }
    var count: Int { self == .top10 ? 10 : 5 }
    var title: String { "Top \(count)" }

    static func load(from defaults: UserDefaults = .standard) -> Self {
        defaults.string(forKey: defaultsKey).flatMap(Self.init(rawValue:)) ?? .standard
    }

    /// The default is stored as absent, like the broadcast quality preference.
    func save(to defaults: UserDefaults = .standard) {
        if self == .standard { defaults.removeObject(forKey: Self.defaultsKey) } else { defaults.set(rawValue, forKey: Self.defaultsKey) }
    }
}
