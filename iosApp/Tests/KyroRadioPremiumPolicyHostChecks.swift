#if KYRO_STANDALONE_TESTS
import Foundation

/// Executable v1 design fixture only; deliberately unavailable to app targets.
private enum RadioSyncDesign {
    enum Key: Hashable { case libraryGrid, radioBrowserFavorite(UUID) }
    enum Value: Equatable { case enabled(Bool), favorite, deleted }
    struct Revision: Comparable {
        let counter: UInt64
        let writer: UUID
        static func < (lhs: Self, rhs: Self) -> Bool {
            if lhs.counter != rhs.counter { return lhs.counter < rhs.counter }
            return lhs.writer.uuidString < rhs.writer.uuidString
        }
    }
    struct Record: Equatable {
        let value: Value
        let revision: Revision
    }
    struct Batch {
        let schema: Int
        let records: [Key: Record]
    }
    enum Rejection: Error { case unsupportedSchema, invalidRecord, revisionCollision }

    /// The transport must apply this check atomically with an add. A former
    /// favorite cannot be revived by an add queued against an older snapshot.
    static func canCommitFavorite(_ baseline: Record?, current: Record?, proposed: Record) -> Bool {
        guard proposed.value == .favorite, baseline == current else { return false }
        return current.map { proposed.revision.counter > $0.revision.counter } ?? true
    }

    static func merge(_ local: [Key: Record], _ remote: Batch, optedIn: Bool) throws -> [Key: Record] {
        guard optedIn else { return local }
        guard remote.schema == 1 else { throw Rejection.unsupportedSchema }
        var merged = local
        for (key, candidate) in remote.records {
            switch (key, candidate.value) {
            case (.libraryGrid, .enabled), (.radioBrowserFavorite, .favorite), (_, .deleted): break
            default: throw Rejection.invalidRecord
            }
            guard let current = merged[key] else {
                merged[key] = candidate
                continue
            }
            if current.revision == candidate.revision, current != candidate { throw Rejection.revisionCollision }
            // Concurrent edits share a counter; deletion wins that tie.
            // An intentional re-add must observe the tombstone and advance.
            let takeCandidate: Bool
            if current.revision.counter == candidate.revision.counter, (current.value == .deleted) != (candidate.value == .deleted) {
                takeCandidate = candidate.value == .deleted
            } else {
                takeCandidate = current.revision < candidate.revision
            }
            if takeCandidate { merged[key] = candidate }
        }
        return merged
    }
}

enum KyroRadioPremiumPolicyHostChecks {
    static func run(_ check: (Bool, String) -> Void) throws {
        func layout(_ width: Double, pad: Bool = true, accessibility: Bool = false) -> KyroRadioDetailLayout {
            .init(width: width, isPad: pad, accessibilityText: accessibility)
        }
        check(layout(1000, pad: false) == .init(), "iPhone retains existing layout even in a wide window")
        check(layout(375).recentStationColumns == 1 && !layout(375).showsArtworkGrid, "narrow iPad pane uses one column")
        check(layout(420).recentStationColumns == 2 && layout(639).recentStationColumns == 2, "compact iPad uses two columns")
        check(layout(640).recentStationColumns == 3 && layout(899).showsArtworkGrid, "wide detail fits three columns and artwork grids")
        check(layout(900).recentStationColumns == 4 && layout(900).historySideInset == 88, "roomy detail uses four columns and centered History")
        check(layout(1200, accessibility: true).recentStationColumns == 1 &&
              !layout(1200, accessibility: true).showsArtworkGrid, "accessibility text avoids dense grids")
        check(layout(.infinity) == .init() && layout(-1) == .init() &&
              layout(721).historySideInset == 0 && layout(736).historySideInset == 8, "invalid geometry and inset quantization")

        typealias Sync = RadioSyncDesign
        let a = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let b = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
        let station = Sync.Key.radioBrowserFavorite(a)
        func record(_ value: Sync.Value, _ counter: UInt64, _ writer: UUID) -> Sync.Record {
            .init(value: value, revision: .init(counter: counter, writer: writer))
        }
        func merge(_ lhs: [Sync.Key: Sync.Record], _ rhs: [Sync.Key: Sync.Record],
                   version: Int = 1, enabled: Bool = true) throws -> [Sync.Key: Sync.Record] {
            try Sync.merge(lhs, .init(schema: version, records: rhs), optedIn: enabled)
        }
        let gridOn = record(.enabled(true), 2, a)
        let gridOff = record(.enabled(false), 2, b)
        let favorited = record(.favorite, 2, b)
        let tombstone = record(.deleted, 2, a)
        let readded = record(.favorite, 3, b)
        let left: [Sync.Key: Sync.Record] = [.libraryGrid: gridOn, station: tombstone]
        let right: [Sync.Key: Sync.Record] = [.libraryGrid: gridOff, station: favorited]
        let merged = try merge(left, right)
        let reversed = try merge(right, left)
        check(merged == reversed && merged[.libraryGrid] == gridOff && merged[station] == tombstone,
              "merge converges in both directions with stable writer tie-break and delete-wins")
        let replay = try merge(merged, right)
        let stale = try merge(replay, [station: record(.favorite, 1, b)])
        check(stale == merged, "replay and stale offline save cannot resurrect a tombstone")
        let new = try merge(merged, [station: readded])
        let afterOldDelete = try merge(new, [station: tombstone])
        check(afterOldDelete[station] == readded, "explicit re-add with newer revision survives old deletion")
        check(!Sync.canCommitFavorite(favorited, current: tombstone, proposed: readded) &&
              !Sync.canCommitFavorite(nil, current: tombstone, proposed: readded) &&
              Sync.canCommitFavorite(tombstone, current: tombstone, proposed: readded),
              "a queued add cannot bypass a tombstone even with a higher counter; explicit re-add can")
        let firstOrder = try merge(merge(left, right), [station: readded])
        let secondOrder = try merge(left, merge(right, [station: readded]))
        check(firstOrder == secondOrder, "three peers converge independent of delivery grouping")
        let disabled = try merge(left, right, version: 99, enabled: false)
        check(disabled == left, "opt-out applies no remote changes, including unknown schema")
        do {
            _ = try merge(left, right, version: 2)
            check(false, "unknown schema must not be applied")
        } catch Sync.Rejection.unsupportedSchema { check(true, "unknown schema rejected") }
        do {
            _ = try merge(left, [.libraryGrid: favorited])
            check(false, "key/value mismatch must not be applied")
        } catch Sync.Rejection.invalidRecord { check(true, "key/value mismatch rejected") }
        do {
            _ = try merge(left, [station: record(.favorite, 2, a)])
            check(false, "two payloads with the same revision must not be resolved silently")
        } catch Sync.Rejection.revisionCollision { check(true, "revision collision rejected") }
    }
}
#endif
