import Foundation

// Build 166: the provider's quality versions of one channel ("US: ESPN 4K", "US: ESPN FHD",
// "US: ESPN"), for the compact quality selector.
//
// These are separate provider channels, each with its own stream, guide ID and archive. They are
// not adaptive streaming levels: Kyro's live IPTV streams are single renditions, and AetherEngine
// does not expose adaptive level selection to the app. So the selector switches between channels,
// and the quality label is the provider's own tag, never a guess from the picture.
//
// Grouping is deliberately narrow. Two channels are versions of each other only when their names
// are identical apart from trailing quality tags (region prefix, network, number and feed words
// all equal), and they share a category or a guide ID, or one of them sits in a quality category
// ("4K", "UHD"). Similar names alone never group: "ESPN" and "ESPN 2", "ESPN" and "ESPN Deportes",
// "US: ESPN" and "CA: ESPN" all stay apart.

/// A quality tier named by the provider.
enum LiveTVQualityTier: Int, Comparable, Sendable {
    case standard = 0
    case hd = 1
    case fhd = 2
    case uhd = 3

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    var label: String {
        switch self {
        case .standard: "Standard"
        case .hd: "HD"
        case .fhd: "FHD"
        case .uhd: "4K"
        }
    }
}

/// A channel name split into its identity and its trailing quality tags.
struct LiveTVChannelQualityName: Equatable, Sendable {
    /// Lower-cased name without trailing quality tags, whitespace collapsed. Equal keys are the
    /// first condition for two channels being versions of each other.
    let key: String
    /// The name's words without the quality tags, as written, for the catalog search.
    let baseWords: [String]
    let tier: LiveTVQualityTier
    /// Other tags the provider wrote ("HEVC", "60FPS", "RAW", "HDR"), upper-cased, in name order.
    let extras: [String]
    /// False when the name carries no quality tag at all (an untagged channel reads as Standard).
    let isTagged: Bool

    /// "FHD", "4K HEVC", "Standard".
    var label: String { ([tier.label] + extras).joined(separator: " ") }

    static let tierTags: [String: LiveTVQualityTier] = [
        "4K": .uhd, "UHD": .uhd, "2160P": .uhd, "8K": .uhd,
        "FHD": .fhd, "1080P": .fhd, "1080": .fhd, "1080I": .fhd,
        "HD": .hd, "720P": .hd, "720": .hd, "ᴴᴰ": .hd,
        "SD": .standard, "480P": .standard, "576P": .standard
    ]
    static let extraTags: Set<String> = ["HEVC", "H265", "H.265", "60FPS", "50FPS", "HDR", "RAW", "ᴿᴬᵂ"]

    static func parse(_ name: String) -> Self {
        var words = name.split(whereSeparator: \.isWhitespace).map(String.init)
        var tiers: [LiveTVQualityTier] = []
        var extras: [String] = []
        var tagged = false
        // Trailing tags only: a quality word inside a name ("HD Movies Plus") is part of it.
        while words.count > 1, let last = words.last {
            let token = last.uppercased().trimmingCharacters(in: CharacterSet(charactersIn: "()[]|-"))
            if let tier = tierTags[token] {
                tiers.append(tier)
            } else if extraTags.contains(token) {
                extras.insert(token == "ᴿᴬᵂ" ? "RAW" : token.replacingOccurrences(of: ".", with: ""), at: 0)
            } else if token.isEmpty {
                // A bare separator left behind ("ESPN | FHD").
            } else {
                break
            }
            tagged = true
            words.removeLast()
        }
        let key = words.joined(separator: " ").lowercased()
        return Self(key: key, baseWords: words, tier: tiers.max() ?? .standard, extras: extras, isTagged: tagged)
    }
}

enum LiveTVChannelReliability: Equatable, Sendable {
    case unknownOrHealthy, unstable, failing

    var note: String? {
        switch self {
        case .unknownOrHealthy: nil
        case .unstable: "Unstable recently"
        case .failing: "Failed recently"
        }
    }
}

/// One selectable version of the playing channel.
struct LiveTVQualityVariant: Equatable, Identifiable, Sendable {
    let channel: LiveTVChannel
    let name: LiveTVChannelQualityName
    /// The version's own advertised archive, nil when it has none.
    var archive: LiveTVArchiveSupport?
    /// False until the archive capability has been read from the catalog.
    var isArchiveKnown: Bool
    var reliability: LiveTVChannelReliability = .unknownOrHealthy

    var id: String { channel.id }
    var label: String { name.label }

    /// "2 days of replay", "No replay", "Replay availability unknown".
    var replayText: String {
        guard isArchiveKnown else { return "Replay availability unknown" }
        guard let archive else { return "No replay" }
        guard archive.isPlaybackImplemented else { return "Replay not supported for this playlist" }
        guard let days = archive.days, days > 0 else { return "Replay availability unknown" }
        return days == 1 ? "1 day of replay" : "\(days) days of replay"
    }
}

enum LiveTVQualityVariants {
    /// Words in a category that mark it as a quality category ("US 4K", "UHD Channels").
    static let qualityCategoryWords: Set<String> = ["4K", "UHD", "FHD", "HD", "SD", "HEVC", "1080P", "2160P"]

    static func isQualityCategory(_ category: String) -> Bool {
        category.uppercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber })
            .contains { qualityCategoryWords.contains(String($0)) }
    }

    /// Whether `candidate` is another version of `current` (see the file comment).
    static func isVersion(_ candidate: LiveTVChannel, of current: LiveTVChannel) -> Bool {
        guard candidate.id != current.id,
              String(candidate.id.prefix(36)) == String(current.id.prefix(36)) else { return false }
        let a = LiveTVChannelQualityName.parse(current.name), b = LiveTVChannelQualityName.parse(candidate.name)
        guard !a.key.isEmpty, a.key == b.key, a.isTagged || b.isTagged else { return false }
        if candidate.category == current.category { return true }
        if let guide = current.guideID?.trimmingCharacters(in: .whitespaces).lowercased(), !guide.isEmpty,
           guide == candidate.guideID?.trimmingCharacters(in: .whitespaces).lowercased() {
            return true
        }
        return isQualityCategory(candidate.category) || isQualityCategory(current.category)
    }

    /// The playing channel and its versions, best quality first. The playing channel is always
    /// present. Two candidates with the same label keep the first in provider order (the playing
    /// channel wins its own label), so the list never shows two identical rows.
    static func group(current: LiveTVChannel, candidates: [LiveTVChannel],
                      reliability: [String: LiveTVChannelReliability] = [:]) -> [LiveTVQualityVariant] {
        func makeVariant(_ channel: LiveTVChannel, name: LiveTVChannelQualityName) -> LiveTVQualityVariant {
            LiveTVQualityVariant(channel: channel, name: name, archive: channel.archive,
                                 isArchiveKnown: channel.archive != nil,
                                 reliability: reliability[channel.id] ?? .unknownOrHealthy)
        }
        func rank(_ variant: LiveTVQualityVariant) -> Int {
            let quality = variant.name.tier.rawValue * 2
            switch variant.reliability {
            case .unknownOrHealthy: return quality
            case .unstable: return quality - 3 // Behind the next lower healthy tier, not all lower tiers.
            case .failing: return quality - 10
            }
        }
        let currentName = LiveTVChannelQualityName.parse(current.name)
        var variants = [makeVariant(current, name: currentName)]
        var labels = [currentName.label: 0]
        for candidate in candidates where isVersion(candidate, of: current) {
            let name = LiveTVChannelQualityName.parse(candidate.name)
            let variant = makeVariant(candidate, name: name)
            if let index = labels[name.label] {
                if index != 0, rank(variant) > rank(variants[index]) { variants[index] = variant }
            } else {
                labels[name.label] = variants.count
                variants.append(variant)
            }
        }
        return variants.enumerated().sorted { lhs, rhs in
            if rank(lhs.element) != rank(rhs.element) { return rank(lhs.element) > rank(rhs.element) }
            if lhs.element.name.tier != rhs.element.name.tier { return lhs.element.name.tier > rhs.element.name.tier }
            if lhs.element.name.extras.count != rhs.element.name.extras.count {
                return lhs.element.name.extras.count < rhs.element.name.extras.count
            }
            return lhs.offset < rhs.offset
        }.map(\.element)
    }

    /// What choosing `variant` would do.
    enum Choice: Equatable, Sendable {
        /// It is the version playing.
        case current
        /// Live: tune it. Archive: play the same programme from its archive at the same point.
        case available
        /// The archived programme playing cannot be played on this version; the reason is shown and
        /// the row cannot be chosen. Kyro never quietly switches an archive back to live.
        case unavailableForArchive(String)
    }

    static func choice(for variant: LiveTVQualityVariant, playingChannelID: String,
                       archive: LiveTVArchiveRequest?, panelZoneKnown: Bool, now: Date) -> Choice {
        if variant.channel.id == playingChannelID { return .current }
        guard let archive else { return .available }
        guard variant.channel.streamID != nil else { return .unavailableForArchive("Can't play this programme") }
        guard variant.isArchiveKnown else { return .unavailableForArchive("Replay availability unknown") }
        let availability = LiveTVCatchupAvailability.evaluate(
            start: archive.programmeStart, end: archive.programmeEnd, now: now, support: variant.archive,
            panelZoneKnown: panelZoneKnown)
        switch availability {
        case .playable: return .available
        case .noArchive: return .unavailableForArchive("No replay for this programme")
        case .outsideRetention: return .unavailableForArchive("Programme is older than this version keeps")
        default: return .unavailableForArchive(availability.reason ?? "Can't play this programme")
        }
    }
}

extension LiveTVArchiveRequest {
    /// The same programme on another version of the channel, from `programmeOffset` (to the
    /// minute: Xtream addresses archives in whole minutes). Kind, title and times are unchanged,
    /// so the programme keeps its identity across the switch.
    func retargeted(channelID: String, streamID: Int, programmeOffset: TimeInterval) -> Self {
        let limit = max(0, programmeEnd.timeIntervalSince(programmeStart) - 60)
        return Self(kind: kind, channelID: channelID, streamID: streamID, programmeID: programmeID,
                    programmeTitle: programmeTitle, programmeStart: programmeStart, programmeEnd: programmeEnd,
                    startOffset: min(max(0, programmeOffset), limit))
    }
}
