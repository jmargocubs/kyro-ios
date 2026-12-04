import Foundation

/// How well a title matches what was typed. Search lists an exact or strong match first whatever
/// kind of thing it is, so a podcast's own name is not buried under loosely related movies.
enum KyroSearchMatch: Int, Comparable, Sendable {
    case none, partial, word, prefix, exact

    static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    /// Worth a place in Top Results.
    var isStrong: Bool { self >= .prefix }

    init(_ title: String, _ term: String) { self.init(title, normalized: Self.normalize(term)) }

    /// For scoring many titles against one query already passed through `normalize`.
    init(_ title: String, normalized term: String) {
        let title = Self.normalize(title)
        if term.isEmpty || title.isEmpty {
            self = .none
        } else if title == term {
            self = .exact
        } else if title.hasPrefix(term + " ") || (term.count >= 3 && title.hasPrefix(term)) {
            self = .prefix
        } else if " \(title)".contains(" " + term) {
            self = .word
        } else {
            self = title.contains(term) ? .partial : .none
        }
    }

    /// Letters and digits only, without accents, case, punctuation or a leading article.
    static func normalize(_ text: String) -> String {
        let folded = text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .replacingOccurrences(of: "'", with: "").replacingOccurrences(of: "\u{2019}", with: "")
            .replacingOccurrences(of: "&", with: " and ")
        var words = folded.split { !$0.isLetter && !$0.isNumber }
        if words.count > 1, words[0] == "the" { words.removeFirst() }
        return words.joined(separator: " ")
    }

    static func best(_ titles: some Sequence<String>, normalized term: String) -> Self {
        titles.reduce(.none) { max($0, Self($1, normalized: term)) }
    }
}

extension Sequence {
    /// Best matches first; equal ones keep the order the source gave them.
    func rankedByMatch(_ term: String, title: (Element) -> String) -> [Element] {
        let term = KyroSearchMatch.normalize(term)
        var groups: [KyroSearchMatch: [Element]] = [:]
        for element in self { groups[KyroSearchMatch(title(element), normalized: term), default: []].append(element) }
        return groups.sorted { $0.key > $1.key }.flatMap(\.value)
    }
}

/// The groups of results "All" lists, in their usual order.
enum KyroSearchGroup: String, CaseIterable, Identifiable, Sendable {
    case titles, channels, programs, sports, podcasts, radio

    var id: Self { self }

    /// Groups with something to show. Those that hold the typed words come before those a source
    /// returned as loosely related; otherwise the usual order stands, so results do not jump about.
    static func ordered(_ matches: [Self: KyroSearchMatch]) -> [Self] {
        let shown = allCases.filter { matches[$0] != nil }
        func isRelated(_ group: Self) -> Bool { (matches[group] ?? .none) >= .word }
        return shown.filter(isRelated) + shown.filter { !isRelated($0) }
    }
}
