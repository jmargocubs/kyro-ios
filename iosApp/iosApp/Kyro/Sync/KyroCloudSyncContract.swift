#if os(iOS) || KYRO_STANDALONE_TESTS
import Foundation

/// Transport-independent contract shared by the iOS and tvOS clients. This is deliberately
/// not a CloudKit adapter: neither app currently has a verified iCloud container entitlement.
enum KyroCloudSyncContract {
    static let schemaVersion = 2
    static let maximumRecordCount = 20_000
    static let maximumEncodedBytes = 2 * 1_024 * 1_024

    enum Scope: Equatable, Hashable, Sendable, Codable {
        /// Public, provider-independent Kyro preferences (e.g. Radio Browser UUID favorites).
        case product
        /// Future server/profile data must include opaque authenticated identities, never URLs.
        case profile(serverPrincipal: String, account: String, profile: String)

        private enum CodingKeys: String, CodingKey { case kind, serverPrincipal, account, profile }
        private enum Kind: String, Codable { case product, profile }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            switch try container.decode(Kind.self, forKey: .kind) {
            case .product: self = .product
            case .profile:
                self = .profile(serverPrincipal: try container.decode(String.self, forKey: .serverPrincipal),
                                account: try container.decode(String.self, forKey: .account),
                                profile: try container.decode(String.self, forKey: .profile))
            }
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            switch self {
            case .product:
                try container.encode(Kind.product, forKey: .kind)
            case .profile(let server, let account, let profile):
                try container.encode(Kind.profile, forKey: .kind)
                try container.encode(server, forKey: .serverPrincipal)
                try container.encode(account, forKey: .account)
                try container.encode(profile, forKey: .profile)
            }
        }

        var stableSortComponent: String {
            switch self {
            case .product: "product"
            case .profile(let server, let account, let profile): "profile/\(server.lowercased())/\(account.lowercased())/\(profile.lowercased())"
            }
        }
    }

    enum Key: Equatable, Hashable, Sendable, Codable {
        case radioLibraryGrid
        case radioBrowserFavorite(stationUUID: UUID)

        var wireValue: String {
            switch self {
            case .radioLibraryGrid: "radio.libraryGrid"
            case .radioBrowserFavorite(let id): "radio.favorite.browser/\(id.uuidString.lowercased())"
            }
        }

        init?(wireValue: String) {
            if wireValue == "radio.libraryGrid" {
                self = .radioLibraryGrid
            } else if wireValue.hasPrefix("radio.favorite.browser/"),
                      let id = UUID(uuidString: String(wireValue.dropFirst("radio.favorite.browser/".count))) {
                self = .radioBrowserFavorite(stationUUID: id)
            } else {
                return nil
            }
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.singleValueContainer()
            guard let key = Key(wireValue: try container.decode(String.self)) else {
                throw DecodingError.dataCorruptedError(in: container, debugDescription: "Unknown sync key")
            }
            self = key
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.singleValueContainer()
            try container.encode(wireValue)
        }
    }

    enum Value: Equatable, Sendable, Codable {
        case boolean(Bool)
        /// `true` means membership; `false` is a retained deletion tombstone.
        case membership(Bool)
        /// Reset means use this installation's factory default, not an older cloud value.
        case reset

        private enum CodingKeys: String, CodingKey { case kind, boolean }
        private enum Kind: String, Codable { case boolean, membership, reset }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            switch try container.decode(Kind.self, forKey: .kind) {
            case .boolean: self = .boolean(try container.decode(Bool.self, forKey: .boolean))
            case .membership: self = .membership(try container.decode(Bool.self, forKey: .boolean))
            case .reset: self = .reset
            }
        }

        func encode(to encoder: Encoder) throws {
            var container = encoder.container(keyedBy: CodingKeys.self)
            switch self {
            case .boolean(let value):
                try container.encode(Kind.boolean, forKey: .kind)
                try container.encode(value, forKey: .boolean)
            case .membership(let value):
                try container.encode(Kind.membership, forKey: .kind)
                try container.encode(value, forKey: .boolean)
            case .reset:
                try container.encode(Kind.reset, forKey: .kind)
            }
        }
    }

    struct Record: Codable, Equatable, Sendable {
        let schemaVersion: Int
        let namespaceGeneration: UUID
        let scope: Scope
        let key: Key
        let value: Value
        let revision: UInt64
        /// Membership re-adds must name the tombstone revision they observed. Nil means
        /// “not an intentional re-add” and cannot resurrect a deleted favorite.
        let observedRevision: UInt64?
        let writerID: UUID

        init(namespaceGeneration: UUID, scope: Scope, key: Key, value: Value,
             revision: UInt64, observedRevision: UInt64? = nil, writerID: UUID) {
            self.schemaVersion = KyroCloudSyncContract.schemaVersion
            self.namespaceGeneration = namespaceGeneration
            self.scope = scope
            self.key = key
            self.value = value
            self.revision = revision
            self.observedRevision = observedRevision
            self.writerID = writerID
        }

        func validate() throws {
            guard schemaVersion == KyroCloudSyncContract.schemaVersion,
                  revision > 0,
                  writerID != UUID.zero,
                  namespaceGeneration != UUID.zero,
                  scope.isValid,
                  key.accepts(value) else { throw Error.invalidRecord }
            if case .membership(true) = value, let observedRevision,
               observedRevision >= revision { throw Error.invalidRecord }
        }

        fileprivate var stableSortKey: String {
            "\(namespaceGeneration.uuidString.lowercased())|\(scope.stableSortComponent)|\(key.wireValue)"
        }
    }

    enum Error: Swift.Error, Equatable {
        case invalidRecord
        case namespaceMismatch
        case conflictingPayload
        case staleAddition
        case tooManyRecords
        case tooLarge
    }

    /// Captured before any async restore work. A result may be applied only while both the signed-in
    /// account epoch and the user's consent epoch still match the captured values.
    struct OperationEpoch: Equatable, Sendable {
        let account: UUID
        let consent: UInt64
        func isCurrent(account: UUID, consent: UInt64) -> Bool {
            self.account == account && self.consent == consent
        }
    }

    /// Count-backed progress for a real restore. Percentages are unavailable until the transport
    /// reports a total; no timer or animation can manufacture progress.
    struct RestoreProgress: Equatable, Sendable {
        enum Stage: Equatable, Sendable { case checkingAccount, reading, validating, applying, complete }
        let stage: Stage
        let completedRecords: Int
        let totalRecords: Int?

        var fraction: Double? {
            guard isValid, let totalRecords, totalRecords > 0 else { return nil }
            return min(1, max(0, Double(completedRecords) / Double(totalRecords)))
        }

        var isValid: Bool {
            completedRecords >= 0 && (totalRecords.map { $0 >= completedRecords && $0 >= 0 } ?? true)
        }
    }

    /// Merge two replicas for the same namespace. No wall-clock ordering is used.
    static func merge(_ lhs: [Record], _ rhs: [Record]) throws -> [Record] {
        guard lhs.count + rhs.count <= maximumRecordCount else { throw Error.tooManyRecords }
        var winners: [RecordIdentity: Record] = [:]
        var generation: UUID?
        for record in lhs + rhs {
            try record.validate()
            if let generation, generation != record.namespaceGeneration { throw Error.namespaceMismatch }
            generation = record.namespaceGeneration
            let identity = RecordIdentity(generation: record.namespaceGeneration,
                                          scope: record.scope, key: record.key)
            if let existing = winners[identity] {
                guard existing.namespaceGeneration == record.namespaceGeneration else {
                    throw Error.namespaceMismatch
                }
                winners[identity] = try preferred(existing, record)
            } else {
                winners[identity] = record
            }
        }
        return winners.values.sorted { $0.stableSortKey < $1.stableSortKey }
    }

    /// Decoding is intentionally strict and bounded before JSON parsing.
    static func decode(_ data: Data) throws -> [Record] {
        guard data.count <= maximumEncodedBytes else { throw Error.tooLarge }
        let records = try JSONDecoder().decode([Record].self, from: data)
        guard records.count <= maximumRecordCount else { throw Error.tooManyRecords }
        for record in records { try record.validate() }
        return try merge([], records)
    }

    static func encode(_ records: [Record]) throws -> Data {
        let merged = try merge([], records)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let data = try encoder.encode(merged)
        guard data.count <= maximumEncodedBytes else { throw Error.tooLarge }
        return data
    }

    private struct RecordIdentity: Hashable {
        let generation: UUID
        let scope: Scope
        let key: Key
    }

    private static func preferred(_ lhs: Record, _ rhs: Record) throws -> Record {
        guard lhs.scope == rhs.scope, lhs.key == rhs.key,
              lhs.namespaceGeneration == rhs.namespaceGeneration else { throw Error.namespaceMismatch }
        if case .membership(true) = lhs.value, case .membership(false) = rhs.value,
           lhs.revision > rhs.revision, lhs.observedRevision != rhs.revision {
            throw Error.staleAddition
        }
        if case .membership(true) = rhs.value, case .membership(false) = lhs.value,
           rhs.revision > lhs.revision, rhs.observedRevision != lhs.revision {
            throw Error.staleAddition
        }
        if lhs.revision != rhs.revision { return lhs.revision > rhs.revision ? lhs : rhs }
        if lhs.value != rhs.value {
            // A deletion/reset must not be undone by an offline stale replica at the same revision.
            if lhs.value.isTombstone != rhs.value.isTombstone {
                return lhs.value.isTombstone ? lhs : rhs
            }
            throw Error.conflictingPayload
        }
        return lhs.writerID.uuidString < rhs.writerID.uuidString ? lhs : rhs
    }
}

private extension KyroCloudSyncContract.Scope {
    var isValid: Bool {
        switch self {
        case .product: true
        case .profile(let server, let account, let profile):
            UUID(uuidString: server) != nil && UUID(uuidString: account) != nil && UUID(uuidString: profile) != nil
        }
    }
}

private extension KyroCloudSyncContract.Key {
    func accepts(_ value: KyroCloudSyncContract.Value) -> Bool {
        switch (self, value) {
        case (.radioLibraryGrid, .boolean), (.radioLibraryGrid, .reset),
             (.radioBrowserFavorite, .membership), (.radioBrowserFavorite, .reset): true
        default: false
        }
    }
}

private extension KyroCloudSyncContract.Value {
    var isTombstone: Bool {
        if case .membership(false) = self { return true }
        if case .reset = self { return true }
        return false
    }
}

private extension UUID {
    static let zero = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
}
#endif
