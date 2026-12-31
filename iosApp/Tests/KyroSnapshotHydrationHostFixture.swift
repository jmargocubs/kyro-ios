#if KYRO_ROOMS_PERFORMANCE_HOST_TESTS
import Foundation

/// Real store file and queue implementation, with deliberately simplified Codable payloads.
enum KyroSnapshotHydrationHostFixture {
    static func run() throws -> (cold: [Double], warm: [Double], files: Int, cards: Int, bytes: Int) {
        let scope = ResponseSnapshotStore.Scope(serverId: "synthetic", localAccountId: "pseudonym", profileId: "fixture")
        let root = URL(fileURLWithPath: CommandLine.arguments.last!, isDirectory: true)
        let keys = [CacheKey.homeSections, CacheKey.recommendations] + (0..<30).map { "browse:fixture-\($0)" }
        var size = 0
        let cardCount = 90
        for (i, key) in keys.enumerated() {
            let payload = HydrationPayload(cards: (0..<cardCount).map { card in
                .init(id: "\(i)-\(card)", title: "Synthetic series \(i) episode \(card)",
                      overview: String(repeating: "Representative summary, season notes and profile progress. ", count: 8),
                      artwork: "https://example.invalid/fixture/\(i)/\(card).jpg",
                      tags: ["Series", "Fixture", "Day \(card % 7)"], progress: Double(card) / 90)
            })
            size += try JSONEncoder().encode(payload).count
            ResponseSnapshotStore.store(payload, forKey: key, scope: scope, in: root)
        }
        var hydrated: [String: Any] = [:]
        var decodeTimes: [Double] = [], modelTimes: [Double] = []
        // Drain setup writes before timing warm-filesystem re-decodes.
        precondition(ResponseSnapshotStore.load(scope: scope, in: root).count == 32)
        for _ in 0..<30 {
            let start = DispatchTime.now().uptimeNanoseconds
            hydrated = Dictionary(uniqueKeysWithValues: ResponseSnapshotStore.load(scope: scope, in: root).map { ($0.key, $0.value) })
            decodeTimes.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
            precondition(hydrated.count == keys.count)
        }
        for _ in 0..<100 {
            let start = DispatchTime.now().uptimeNanoseconds
            let count = keys.compactMap { (hydrated[$0] as? HydrationPayload)?.cards.count }.reduce(0, +)
            modelTimes.append(Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000)
            precondition(count == cardCount * keys.count)
        }
        return (decodeTimes, modelTimes, keys.count, cardCount * keys.count, size)
    }
}

// Standalone harness bindings only; no real identity, migration, account data or fixtures.
struct HydrationPayload: Codable, Sendable {
    struct Card: Codable, Sendable {
        let id: String
        let title: String
        let overview: String
        let artwork: String
        let tags: [String]
        let progress: Double
    }
    let cards: [Card]
}
typealias KyroHomeDocument = HydrationPayload
typealias SectionsResponse = HydrationPayload
typealias CatalogResponse = HydrationPayload
typealias LibrariesResponse = HydrationPayload
enum CacheKey {
    static let homeSections = "home:sections:v2"
    static let recommendations = "recommendations:discover"
    static let userLibraries = "libraries"
    static func librarySections(_ id: Int) -> String { "library:\(id):sections" }
}
enum CatalogFilterState {
    static func isLetterPage(cacheKey: String) -> Bool { false }
}
enum AccountScopedKeyAdoption {
    static let versionMarker = "v2"
    static func adoptDirectory(from: URL, to: URL, serverId: String, localAccountId: String) {}
}
#endif
