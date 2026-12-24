import Foundation

/// Pure category ordering rules for Live TV.
///
/// The default is the exact order the provider delivered: first appearance for M3U group titles
/// and the provider's category-list order for Xtream. Only an explicit user customization may
/// reorder it. Older automatic USA-first orders are recognized as automatic, not as a user choice.
enum LiveTVCategoryOrder {
    static func firstAppearance(_ categories: [String]) -> [String] {
        var seen = Set<String>()
        return categories.filter { seen.insert($0).inserted }
    }

    static func firstAppearance(of channels: [LiveTVChannel]) -> [String] {
        firstAppearance(channels.map(\.category))
    }

    /// The stored order only when it is an explicit user override.
    static func explicitOrder(order: [String]?, userCustomized: Bool?, categories: [String]) -> [String]? {
        guard let order, !order.isEmpty else { return nil }
        if userCustomized == true { return order }
        if userCustomized == false { return nil }
        // Older records have no marker. An order matching the former automatic USA-first
        // preference is treated as automatic; any other stored order remains a user override.
        return isLegacyAutomaticUSAPriority(order, categories: categories) ? nil : order
    }

    /// Provider order with an explicit user order applied; stale/unknown names are dropped and
    /// categories added by a refresh appear in their delivered position.
    static func ordered(_ categories: [String], order: [String]?, userCustomized: Bool?) -> [String] {
        let base = firstAppearance(categories)
        let available = Set(base)
        let explicit = explicitOrder(order: order, userCustomized: userCustomized, categories: base) ?? []
        var seen = Set<String>()
        return (explicit + base).filter { available.contains($0) && seen.insert($0).inserted }
    }

    /// Candidate orders produced by the former automatic USA-first preference. Kept so old saved
    /// records can be distinguished from deliberate user ordering without guessing intent.
    static func legacyUSAPriorityOrders(in categories: [String]) -> [[String]] {
        let source = firstAppearance(categories)
        let us = source.filter { isUSCategory($0) }
        let rest = source.filter { !isUSCategory($0) }
        let provider = us + rest
        let alphabetical = us.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
            + rest.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
        return provider == alphabetical ? [provider] : [provider, alphabetical]
    }

    static func isLegacyAutomaticUSAPriority(_ order: [String], categories: [String]) -> Bool {
        let source = firstAppearance(categories)
        let categorySet = Set(source)
        guard !order.isEmpty else { return false }
        let legacy = legacyUSAPriorityOrders(in: source)
        if legacy.contains(order) { return true }
        // Allow categories removed by the provider while comparing the remaining saved order.
        let present = order.filter { categorySet.contains($0) }
        guard !present.isEmpty else { return false }
        let presentSet = Set(present)
        return legacy.contains { $0.filter { presentSet.contains($0) } == present }
    }

    private static func isUSCategory(_ name: String) -> Bool {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let upper = trimmed.uppercased()
        guard !upper.isEmpty else { return false }
        if upper.hasPrefix("UNITED STATES") { return true }
        let head = upper.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).first.map(String.init) ?? ""
        return head == "US" || head == "USA"
    }
}
