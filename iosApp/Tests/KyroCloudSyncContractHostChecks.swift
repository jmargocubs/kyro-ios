#if KYRO_STANDALONE_TESTS
import Foundation

@main
enum KyroCloudSyncContractHostChecks {
    static func main() throws {
        let generation = UUID()
        let writerA = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!
        let writerB = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!
        let key = KyroCloudSyncContract.Key.radioBrowserFavorite(
            stationUUID: UUID(uuidString: "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee")!)
        let add = record(generation, key, .membership(true), 3, writerA)
        let delete = record(generation, key, .membership(false), 3, writerB)
        let newer = record(generation, key, .membership(true), 4, writerA, observedRevision: 3)

        try expect(KyroCloudSyncContract.merge([add], [delete]).first?.value == .membership(false),
                   "same-revision tombstone wins")
        try expect(KyroCloudSyncContract.merge([delete], [newer]).first?.value == .membership(true),
                   "intentional re-add advances observed tombstone")
        try expectThrows(.staleAddition) {
            _ = try KyroCloudSyncContract.merge([delete], [record(generation, key, .membership(true), 99, writerA)])
        }
        try expect(KyroCloudSyncContract.merge([add], [add]) == [add], "identical merge is idempotent")
        let profileGrid = KyroCloudSyncContract.Record(
            namespaceGeneration: generation,
            scope: .profile(serverPrincipal: "11111111-2222-4333-8444-555555555555",
                            account: "66666666-7777-4888-8999-aaaaaaaaaaaa",
                            profile: "bbbbbbbb-cccc-4ddd-8eee-ffffffffffff"),
            key: .radioLibraryGrid, value: .boolean(true), revision: 1, writerID: writerA)
        let productGrid = record(generation, .radioLibraryGrid, .boolean(false), 1, writerA)
        let firstOrdering = try KyroCloudSyncContract.merge([productGrid], [profileGrid])
        let reverseOrdering = try KyroCloudSyncContract.merge([profileGrid], [productGrid])
        try expect(firstOrdering == reverseOrdering, "same key across scopes has deterministic ordering")
        try expect(try KyroCloudSyncContract.encode(firstOrdering) == KyroCloudSyncContract.encode(reverseOrdering),
                   "same logical records encode in the same array order")

        let grid = KyroCloudSyncContract.Key.radioLibraryGrid
        let gridOn = record(generation, grid, .boolean(true), 3, writerA)
        let gridOff = record(generation, grid, .boolean(false), 3, writerB)
        try expectThrows(.conflictingPayload) { _ = try KyroCloudSyncContract.merge([gridOn], [gridOff]) }
        try expectThrows(.namespaceMismatch) {
            _ = try KyroCloudSyncContract.merge([add], [record(UUID(), key, .membership(true), 1, writerB)])
        }

        let bytes = try KyroCloudSyncContract.encode([add, delete])
        try expect(try KyroCloudSyncContract.decode(bytes) == [delete], "bounded canonical encode/decode")
        let golden = #"[{"schemaVersion":2,"namespaceGeneration":"11111111-2222-4333-8444-555555555555","scope":{"kind":"product"},"key":"radio.favorite.browser/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee","value":{"kind":"membership","boolean":true},"revision":1,"writerID":"66666666-7777-4888-8999-aaaaaaaaaaaa"}]"#
        let decodedGolden = try KyroCloudSyncContract.decode(Data(golden.utf8))
        try expect(decodedGolden.first?.key.wireValue == "radio.favorite.browser/aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee",
                   "shared v2 golden JSON fixture")
        try expectThrowsAny {
            _ = try KyroCloudSyncContract.decode(Data(#"[{"schemaVersion":2,"namespaceGeneration":"11111111-2222-4333-8444-555555555555","scope":{"kind":"product"},"key":"provider.url/https://private","value":{"kind":"membership","boolean":true},"revision":1,"writerID":"66666666-7777-4888-8999-aaaaaaaaaaaa"}]"#.utf8))
        }
        try expectThrows(.tooLarge) {
            _ = try KyroCloudSyncContract.decode(Data(repeating: 0, count: KyroCloudSyncContract.maximumEncodedBytes + 1))
        }
        let tooMany = (0...KyroCloudSyncContract.maximumRecordCount).map { index in
            record(generation, .radioBrowserFavorite(stationUUID: UUID()), .membership(true), 1,
                   UUID(uuidString: String(format: "00000000-0000-0000-0000-%012x", index))!)
        }
        try expectThrows(.tooManyRecords) { _ = try KyroCloudSyncContract.merge([], tooMany) }
        try expectThrows(.invalidRecord) {
            _ = try KyroCloudSyncContract.Record(namespaceGeneration: generation,
                                                scope: .profile(serverPrincipal: "https://private", account: "a", profile: "p"),
                                                key: key, value: .membership(true), revision: 1, writerID: writerA).validate()
        }

        let epoch = KyroCloudSyncContract.OperationEpoch(account: writerA, consent: 7)
        try expect(epoch.isCurrent(account: writerA, consent: 7), "current operation epoch accepted")
        try expect(!epoch.isCurrent(account: writerB, consent: 7), "account switch invalidates stale completion")
        try expect(!epoch.isCurrent(account: writerA, consent: 8), "consent change invalidates stale completion")

        let progress = KyroCloudSyncContract.RestoreProgress(stage: .applying, completedRecords: 2, totalRecords: 8)
        try expect(progress.isValid && progress.fraction == 0.25, "count-backed progress")
        try expect(KyroCloudSyncContract.RestoreProgress(stage: .reading, completedRecords: 0, totalRecords: nil).fraction == nil,
                   "unknown total has no invented percentage")
        let invalidProgress = KyroCloudSyncContract.RestoreProgress(stage: .applying, completedRecords: 9, totalRecords: 8)
        try expect(!invalidProgress.isValid && invalidProgress.fraction == nil,
                   "invalid counts cannot report misleading progress")
        print("KyroCloudSyncContractHostChecks: 20 checks passed")
    }

    private static func record(_ generation: UUID, _ key: KyroCloudSyncContract.Key,
                               _ value: KyroCloudSyncContract.Value, _ revision: UInt64, _ writer: UUID,
                               observedRevision: UInt64? = nil)
        -> KyroCloudSyncContract.Record {
        .init(namespaceGeneration: generation, scope: .product, key: key, value: value,
              revision: revision, observedRevision: observedRevision, writerID: writer)
    }

    private static func expect(_ condition: @autoclosure () throws -> Bool, _ description: String) throws {
        guard try condition() else { throw CheckFailure.failed(description) }
    }

    private static func expectThrows(_ expected: KyroCloudSyncContract.Error,
                                     _ operation: () throws -> Void) throws {
        do { try operation() } catch let error as KyroCloudSyncContract.Error where error == expected { return }
        throw CheckFailure.failed("expected \(expected)")
    }

    private static func expectThrowsAny(_ operation: () throws -> Void) throws {
        do { try operation() } catch { return }
        throw CheckFailure.failed("expected malformed/unknown record rejection")
    }

    enum CheckFailure: Error { case failed(String) }
}
#endif
