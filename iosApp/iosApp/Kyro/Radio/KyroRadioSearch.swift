#if os(iOS) || KYRO_STANDALONE_TESTS
import Foundation

/// Adapted from tvOS Experimental 11. Prepare station text once per catalog
/// generation; a keystroke only ranks prepared words, never decodes a stream URL.
enum KyroRadioSearch {
    static let pageSize = 40
    static let resultLimit = 300
    private static let leading: Set<String> = ["us", "usa", "ca", "uk", "en", "radio", "sxm", "sirius", "siriusxm", "xm"]
    private static let trailing: Set<String> = ["hd", "fhd", "sd", "uhd", "4k", "hevc", "raw", "backup"]
    private static let aliases = [
        ["christmas", "xmas", "holiday", "holidays", "navidad", "noel", "yule", "yuletide"],
        ["rnb", "randb"], ["hiphop", "rap"]
    ]

    struct Query: Sendable {
        let words: [String]
        let compact: String
        let variants: [[String]]
        init(_ text: String) {
            let words = KyroMusicClassifier.tokens(String(text.prefix(160)))
            self.words = words
            compact = words.joined()
            variants = words.enumerated().flatMap { index, word -> [[String]] in
                guard let group = aliases.first(where: { $0.contains(word) }) else { return [] }
                return group.filter { $0 != word }.map { alias in
                    var copy = words
                    copy[index] = alias
                    return copy
                }
            }
        }
        var isSearchable: Bool { compact.count >= 2 }
        var isSeasonal: Bool { words.contains { aliases[0].contains($0) } }
    }

    struct TextIndex: Sendable {
        let full: [String]
        let compact: String
        let core: String
        let metadata: [String]

        init(name: String, metadata: [String]) {
            full = KyroMusicClassifier.tokens(name)
            compact = full.joined()
            var core = full[...]
            while core.count > 1, let first = core.first, leading.contains(first) { core = core.dropFirst() }
            while core.count > 1, let last = core.last, trailing.contains(last) { core = core.dropLast() }
            self.core = core.joined()
            self.metadata = metadata.flatMap(KyroMusicClassifier.tokens)
        }

        func rank(_ query: Query, additionalMetadata: [String] = []) -> Int? {
            guard query.isSearchable else { return nil }
            if core == query.compact || compact == query.compact { return 0 }
            if core.hasPrefix(query.compact) || compact.hasPrefix(query.compact) { return 1 }
            if Self.matches(query.words, full) { return 2 }
            if compact.contains(query.compact) { return 3 }
            if query.variants.contains(where: { Self.matches($0, full) }) { return 4 }
            if !metadata.isEmpty || !additionalMetadata.isEmpty {
                if Self.matches(query.words, full, metadata, additionalMetadata)
                    || query.variants.contains(where: { Self.matches($0, full, metadata, additionalMetadata) }) { return 5 }
            }
            return nil
        }

        private static func matches(_ query: [String], _ words: [String], _ metadata: [String] = [],
                                    _ additional: [String] = []) -> Bool {
            query.allSatisfy { word in
                func matchesWord(_ candidate: String) -> Bool { word.count == 1 ? candidate == word : candidate.hasPrefix(word) }
                return words.contains(where: matchesWord) || metadata.contains(where: matchesWord) || additional.contains(where: matchesWord)
            }
        }
    }

    struct Page<Item: Sendable>: Sendable {
        let items: [Item]
        let total: Int
    }

    /// Six stable rank buckets avoid sorting the entire matching catalog.
    static func page<Item: Sendable>(_ items: [Item], rank: (Item) -> Int?) -> Page<Item> {
        var buckets = Array(repeating: [Item](), count: 6)
        var total = 0
        for (index, item) in items.enumerated() {
            if index.isMultiple(of: 128), Task.isCancelled { return .init(items: [], total: 0) }
            guard let score = rank(item) else { continue }
            total += 1
            if buckets[score].count < resultLimit { buckets[score].append(item) }
        }
        return .init(items: Array(buckets.joined().prefix(resultLimit)), total: total)
    }

    private static let musicWords: Set<String> = [
        "christmas", "xmas", "navidad", "noel", "yuletide", "jazz", "blues", "classical",
        "country", "bluegrass", "reggae", "soul", "disco", "oldies", "gospel", "hiphop",
        "ambient", "lofi", "techno", "soundtracks", "instrumental"
    ]
    private static let nonMusicWords: Set<String> = [
        "sport", "sports", "news", "talk", "kids", "children", "cartoons", "movie", "movies", "film", "films",
        "cinema", "series", "documentary", "weather", "shopping", "soccer", "football", "nfl", "nba"
    ]

    static func isPossibleMusic(name: String, category: String) -> Bool {
        let label = name + " " + category
        let words = Set(KyroMusicClassifier.tokens(label))
        return !words.isDisjoint(with: musicWords) && words.isDisjoint(with: nonMusicWords)
            && !KyroMusicClassifier.isTelevision(label) && !KyroMusicClassifier.isMusicTelevision(label)
    }
}
#endif
