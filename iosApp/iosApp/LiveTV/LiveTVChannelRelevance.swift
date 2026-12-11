import Foundation

/// Orders Live TV channel search matches by what the viewer most likely meant.
///
/// A network query ("ESPN") lists that network's own channel before its family ("ESPN2",
/// "ESPNU", "ESPN Deportes"), then other channels with the name, then numbered or titled event
/// feeds ("ESPN+ 23: …"), then channels matched only by category. Favorites, picture quality and
/// the provider's own order break ties. An explicit "+" query ("ESPN+") ranks those event feeds
/// as the network itself. Event feeds use guide evidence only: airing now, then upcoming or
/// unknown, then feeds the guide shows as finished. A feed without guide data is never treated
/// as inactive, and no stream is probed. The ranker reorders; it never drops a match.
enum LiveTVChannelRelevance {
    /// What the guide says about a channel right now.
    enum Schedule: Int, Sendable {
        case airing = 0, upcoming = 1, unknown = 2, finished = 3
    }

    struct Candidate: Sendable {
        let id: String
        let name: String
        let category: String
        let ordinal: Int
        let isFavorite: Bool
        let schedule: Schedule
        let guideID: String?

        init(id: String, name: String, category: String, ordinal: Int, isFavorite: Bool = false,
             schedule: Schedule = .unknown, guideID: String? = nil) {
            self.id = id
            self.guideID = guideID
            self.name = name
            self.category = category
            self.ordinal = ordinal
            self.isFavorite = isFavorite
            self.schedule = schedule
        }
    }

    /// Lower sorts first.
    enum Tier: Int, Comparable, Sendable {
        case network = 0, family, name, partial, eventFeed, category

        static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
    }

    struct Query: Sendable {
        let tokens: [String]
        var asksForPlus: Bool { tokens.contains("plus") }
        var isEmpty: Bool { tokens.isEmpty }

        init(_ text: String) { tokens = LiveTVChannelRelevance.tokens(text) }
    }

    /// How a channel name reads once provider prefixes and quality labels are set aside.
    struct NameShape: Sendable {
        let full: [String]
        let core: [String]
        let quality: Int
        let isEventFeed: Bool
    }

    // MARK: Ranking

    /// Above this many matches a search keeps the provider's order: the query is too broad to
    /// name one network, and ranking would delay the first page.
    static let maximumRankedMatches = 10_000

    /// `schedule` is asked only for event feeds, so a caller can bound guide reads; without it the
    /// candidate's own `schedule` is used.
    static func ranked(_ candidates: [Candidate], query text: String,
                       schedule: ((Candidate) -> Schedule)? = nil) -> [Candidate] {
        let query = Query(text)
        guard !query.isEmpty else { return candidates }
        // Provider categories repeat across a result set. Cache the classification only for
        // this ranking pass, so provider changes and successive searches share no state.
        var eventCategories: [String: Bool] = [:]
        let keyed = candidates.map { candidate in
            (candidate, key(for: candidate, query: query, schedule: schedule) {
                if let cached = eventCategories[candidate.category] { return cached }
                let result = categoryMarksEvents(candidate.category)
                eventCategories[candidate.category] = result
                return result
            })
        }
        return keyed.sorted { $0.1 < $1.1 }.map(\.0)
    }

    struct Key: Comparable, Sendable {
        let tier: Tier
        let schedule: Int
        let favorite: Int
        let quality: Int
        let ordinal: Int

        static func < (lhs: Self, rhs: Self) -> Bool {
            if lhs.tier != rhs.tier { return lhs.tier < rhs.tier }
            if lhs.schedule != rhs.schedule { return lhs.schedule < rhs.schedule }
            if lhs.favorite != rhs.favorite { return lhs.favorite < rhs.favorite }
            if lhs.quality != rhs.quality { return lhs.quality > rhs.quality }
            return lhs.ordinal < rhs.ordinal
        }
    }

    static func key(for candidate: Candidate, query: Query,
                    schedule lookup: ((Candidate) -> Schedule)? = nil) -> Key {
        key(for: candidate, query: query, schedule: lookup) { categoryMarksEvents(candidate.category) }
    }

    private static func key(for candidate: Candidate, query: Query,
                            schedule lookup: ((Candidate) -> Schedule)?, categoryIsEvent: () -> Bool) -> Key {
        let shape = shape(of: candidate.name)
        let isEvent = shape.isEventFeed || categoryIsEvent()
        let tier = tier(shape: shape, isEvent: isEvent, category: candidate.category, query: query)
        let usesSchedule = tier == .eventFeed || (isEvent && tier <= .partial)
        let schedule = usesSchedule ? (lookup?(candidate) ?? candidate.schedule).rawValue : 0
        return Key(tier: tier, schedule: schedule, favorite: candidate.isFavorite ? 0 : 1,
                   quality: shape.quality, ordinal: candidate.ordinal)
    }

    static func tier(shape: NameShape, isEvent: Bool, category: String, query: Query) -> Tier {
        let wanted = query.tokens
        let core = shape.core
        if isEvent {
            // An explicit "+" query asks for the feeds themselves.
            if query.asksForPlus, core.starts(with: wanted) || contains(shape.full, wanted) { return .network }
            if contains(core, wanted) || contains(shape.full, wanted) || partial(shape.full, wanted) {
                return .eventFeed
            }
            return .category
        }
        if core == wanted { return .network }
        if isFamily(core, of: wanted) { return .family }
        if contains(core, wanted) || contains(shape.full, wanted) { return .name }
        if partial(shape.full, wanted) { return .partial }
        return .category
    }

    /// "ESPN2", "ESPNU", "ESPNews", "ESPN Deportes", "ESPN 2 East": the network's own linear
    /// channels. A "+" suffix is a service, not a linear sibling.
    static func isFamily(_ core: [String], of wanted: [String]) -> Bool {
        guard !wanted.isEmpty, !core.isEmpty, !core.contains("plus") || wanted.contains("plus") else { return false }
        if core.starts(with: wanted) { return core.count - wanted.count <= 2 }
        guard wanted.count == 1, let first = core.first, first.hasPrefix(wanted[0]) else { return false }
        return first.count - wanted[0].count <= 4 && core.count <= 2
    }

    // MARK: Name shape

    static func shape(of name: String) -> NameShape {
        let full = tokens(name)
        let stripped = stripProviderPrefix(name)
        var core = stripped == name ? full : tokens(stripped)
        var quality = 1
        var sawQuality = false
        while let last = core.last, let value = qualityLabels[last], core.count > 1 {
            if !sawQuality { quality = value; sawQuality = true }
            core.removeLast()
        }
        if !sawQuality, let value = full.lazy.compactMap({ qualityLabels[$0] }).first { quality = value }
        return NameShape(full: full, core: core, quality: quality,
                         isEventFeed: looksLikeEventFeed(stripped: stripped, core: core))
    }

    /// "US: ", "USA | ", "[UK] ", "(CA) ", "|US| ", "US - ". Two or three capital letters or a
    /// short bracketed tag, so a network name such as "ESPN2:" is never taken for a prefix.
    static func stripProviderPrefix(_ name: String) -> String {
        var text = name.trimmingCharacters(in: .whitespaces)
        guard text.prefix(8).contains(where: prefixMarks.contains) else { return text }
        for _ in 0..<2 {
            guard let range = text.range(of: prefixPattern, options: .regularExpression),
                  range.upperBound < text.endIndex else { break }
            text = String(text[range.upperBound...]).trimmingCharacters(in: .whitespaces)
        }
        return text
    }

    private static let prefixMarks: Set<Character> = ["[", "(", "|", ":", "-", "–", "—", "»", "•"]

    private static let prefixPattern =
        #"^(\[[^\]]{1,12}\]|\([^)]{1,12}\)|\|[^|]{1,12}\||[A-Z]{2,3}\s*[:|\-–—»•]+)\s*"#

    /// Numbered or titled feeds: "ESPN+ 23", "ESPN+ : Team vs Team", "NBA 07: …", "PPV 3 - Fight".
    static func looksLikeEventFeed(stripped: String, core: [String]) -> Bool {
        // A separator followed by more than a quality label ("ESPN | HD" is still the network).
        let hasSeparator = stripped.contains(":") || stripped.contains("|")
        if hasSeparator, let separator = stripped.range(of: #"[:|]\s*\S"#, options: .regularExpression) {
            let rest = tokens(String(stripped[separator.lowerBound...]))
            if !rest.allSatisfy({ qualityLabels[$0] != nil }) { return true }
        }
        let lowered = " \(core.joined(separator: " ")) "
        for marker in [" vs ", " v ", " at ", " ppv ", " event ", " events ", " evento ", " eventos "]
            where lowered.contains(marker) { return true }
        if let plus = core.firstIndex(of: "plus"), plus + 1 < core.count, Int(core[plus + 1]) != nil { return true }
        if stripped.contains("."), stripped.range(of: #"\b\d{1,2}[:.]\d{2}\s*(am|pm|et|pt|ct)?\b"#,
                          options: [.regularExpression, .caseInsensitive]) != nil { return true }
        return false
    }

    static func categoryMarksEvents(_ category: String) -> Bool {
        let words = tokens(category)
        if words.contains(where: eventCategoryWords.contains) { return true }
        let joined = " \(words.joined(separator: " ")) "
        return joined.contains(" league pass ") || joined.contains(" sunday ticket ")
    }

    private static let eventCategoryWords: Set<String> = ["ppv", "event", "events", "eventos", "plus", "replay", "replays"]

    /// Higher is better; 1 when the name gives no label.
    private static let qualityLabels: [String: Int] = [
        "sd": 0, "hd": 2, "720p": 2, "720": 2, "fhd": 3, "1080p": 3, "1080": 3, "1080i": 3,
        "uhd": 4, "4k": 4, "2160p": 4, "8k": 4, "hevc": 1, "h265": 1, "h264": 1,
        "50fps": 1, "60fps": 1, "hdr": 1, "raw": 1,
    ]

    // MARK: Text

    /// Lower-cased letters and digits without accents. "+" is the word "plus" so "ESPN+" and
    /// "ESPN" stay apart, and "&" is "and".
    static func tokens(_ text: String) -> [String] {
        var words: [String] = []
        var token: [UInt8] = []
        func finishWord() {
            guard !token.isEmpty else { return }
            words.append(String(decoding: token, as: UTF8.self))
            token.removeAll(keepingCapacity: true)
        }
        for byte in text.utf8 {
            switch byte {
            case 0x30...0x39, 0x61...0x7A: token.append(byte) // 0–9, a–z
            case 0x41...0x5A: token.append(byte + 0x20) // A–Z
            case 0x27: break // apostrophe joins the adjacent text
            case 0x26: finishWord(); words.append("and")
            case 0x2B: finishWord(); words.append("plus")
            case 0...0x7F: finishWord()
            // Re-tokenize the entire name: a non-ASCII scalar can combine with earlier bytes.
            default: return unicodeTokens(text)
            }
        }
        finishWord()
        return words
    }

    private static func unicodeTokens(_ text: String) -> [String] {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive],
                                  locale: Locale(identifier: "en_US_POSIX"))
            .replacingOccurrences(of: "+", with: " plus ")
            .replacingOccurrences(of: "&", with: " and ")
            .replacingOccurrences(of: "'", with: "")
            .replacingOccurrences(of: "\u{2019}", with: "")
        return folded.split { !$0.isLetter && !$0.isNumber }.map(String.init)
    }

    private static func contains(_ words: [String], _ wanted: [String]) -> Bool {
        guard !wanted.isEmpty, words.count >= wanted.count else { return false }
        return (0...(words.count - wanted.count)).contains { words[$0..<($0 + wanted.count)].elementsEqual(wanted) }
    }

    /// Typeahead: every earlier word present and some word starting with the last one.
    private static func partial(_ words: [String], _ wanted: [String]) -> Bool {
        guard let last = wanted.last else { return false }
        return wanted.dropLast().allSatisfy(words.contains) && words.contains { $0.hasPrefix(last) }
    }
}
