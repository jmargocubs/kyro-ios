// Complete migration backup, personal builds only. Public builds compile none of it.
#if (os(iOS) && (KYRO_ROOMS_EXPERIMENTAL || KYRO_PERSONAL_BUILD)) || KYRO_MIGRATION_HOST_TESTS
import CommonCrypto
import CryptoKit
import Foundation
import SQLite3
import UniformTypeIdentifiers

enum KyroMigrationFile {
    static let typeIdentifier = "com.cubbiestream.kyro.migration-backup"
    static let filenameExtension = "kyromigration"
    static let documentType = UTType(exportedAs: typeIdentifier, conformingTo: .data)
    // Build 167 exported as public.data without declaring the extension. A file
    // provider may still report a generic or dynamic type for that existing file.
    static let importerTypes: [UTType] = [documentType, .data, .item]

    /// Reads a local copy supplied by the Files picker, without changing the original.
    static func readPickerCopy(_ url: URL) throws -> Data {
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
        guard values.isRegularFile == true else { throw KyroMigrationError.notMigrationFile }
        let limit = KyroMigrationCrypto.maximumBytes
        if let size = values.fileSize, size > limit { throw KyroMigrationError.tooLarge }

        let file = try FileHandle(forReadingFrom: url)
        defer { try? file.close() }
        let data = try file.read(upToCount: limit + 1) ?? Data()
        guard data.count <= limit else { throw KyroMigrationError.tooLarge }
        // The picker accepts generic types; only a migration envelope reaches
        // the password step. Unlock still authenticates the entire envelope.
        guard data.starts(with: KyroMigrationCrypto.magic) else { throw KyroMigrationError.notMigrationFile }
        return data
    }
}

/// Everything a migration file carries. Encoded only inside the encrypted envelope.
struct KyroMigrationPayload: Codable {
    var version = 1
    var created = Date()
    /// Whitelisted preference values, each as a one-entry property list.
    var values: [String: Data] = [:]
    /// Whitelisted Application Support files.
    var files: [String: Data] = [:]
    /// Live TV source configuration (addresses and credentials) by provider ID.
    var secrets: [String: String] = [:]
    /// The ordinary .kyrosettings document, restored through its own review screen.
    var settings: Data? = nil
    /// Each profile's Letterboxd choices, keyed by portable owner fingerprints. Absent in older
    /// files; older builds ignore it.
    var letterboxd: [LetterboxdBackupEntry]? = nil
}

struct KyroMigrationSummary: Equatable {
    var providers = 0, radioSources = 0, radioFavorites = 0, radioHistory = 0
    var podcasts = 0, progress = 0, letterboxdProfiles = 0
}

enum KyroMigrationError: Error, Equatable, LocalizedError {
    case weakPassword, notMigrationFile, tooLarge, wrongPasswordOrDamaged, newerVersion, storage, providerConflict

    var errorDescription: String? {
        switch self {
        case .weakPassword: "Use a password of at least 10 characters."
        case .notMigrationFile: "This isn't a Kyro migration backup."
        case .tooLarge: "This migration backup is too large."
        case .wrongPasswordOrDamaged: "Wrong password, or the file is damaged. Nothing was changed."
        case .newerVersion: "This backup needs a newer version of Kyro."
        case .storage: "Kyro couldn't read or save the data. Unlock the device and try again."
        case .providerConflict: "A Live TV provider in this backup has a different configuration on this device. Use a backup made with the current provider configuration. No migration data was applied."
        }
    }
}

/// `KYROMIG1 | iterations | salt | AES-256-GCM(payload)`. The header is authenticated.
enum KyroMigrationCrypto {
    static let magic = Data("KYROMIG1".utf8)
    static let iterations: UInt32 = 600_000
    static let minimumPassword = 10
    static let maximumBytes = 64 * 1024 * 1024
    private static let headerLength = 8 + 4 + 16

    static func seal(_ payload: KyroMigrationPayload, password: String) throws -> Data {
        guard password.count >= minimumPassword else { throw KyroMigrationError.weakPassword }
        var header = magic
        withUnsafeBytes(of: iterations.bigEndian) { header.append(contentsOf: $0) }
        let salt = SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) }
        header.append(salt)
        let key = try derive(password, salt: salt, iterations: iterations)
        let box = try AES.GCM.seal(JSONEncoder().encode(payload), using: key, authenticating: header)
        guard let combined = box.combined, header.count + combined.count <= maximumBytes else {
            throw KyroMigrationError.tooLarge
        }
        return header + combined
    }

    static func open(_ data: Data, password: String) throws -> KyroMigrationPayload {
        guard data.count <= maximumBytes else { throw KyroMigrationError.tooLarge }
        let data = Data(data)
        guard data.count > headerLength + 28, data.prefix(8) == magic else { throw KyroMigrationError.notMigrationFile }
        let count = data[8..<12].reduce(UInt32(0)) { $0 << 8 | UInt32($1) }
        // A crafted file must not choose a trivial or endless derivation.
        guard (100_000...5_000_000).contains(count) else { throw KyroMigrationError.wrongPasswordOrDamaged }
        let key = try derive(password, salt: data[12..<28], iterations: count)
        guard let box = try? AES.GCM.SealedBox(combined: data[headerLength...]),
              let plain = try? AES.GCM.open(box, using: key, authenticating: data[0..<headerLength]),
              let payload = try? JSONDecoder().decode(KyroMigrationPayload.self, from: plain) else {
            throw KyroMigrationError.wrongPasswordOrDamaged
        }
        guard payload.version == 1 else { throw KyroMigrationError.newerVersion }
        return payload
    }

    private static func derive(_ password: String, salt: Data, iterations: UInt32) throws -> SymmetricKey {
        let salt = [UInt8](salt)
        var key = [UInt8](repeating: 0, count: 32)
        let status = password.precomposedStringWithCanonicalMapping.withCString { text in
            CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), text, strlen(text), salt, salt.count,
                                 CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), iterations, &key, key.count)
        }
        guard status == kCCSuccess else { throw KyroMigrationError.storage }
        return SymmetricKey(data: key)
    }
}

/// Reads and merges this app's own stores. Importing only adds or fills; it never deletes.
struct KyroMigrationStore {
    let defaults: UserDefaults
    let support: URL
    let readSecret: (String) -> String?
    let saveSecret: (String, String) -> Bool
    /// The server's own ID for a server entry, so Letterboxd choices find the same profile on
    /// another installation.
    var verifiedServerID: (String) -> String? = { _ in nil }

    static let providersKey = "liveTV.providers.v1"
    private static let liveTVFavoritesKey = "liveTV.favorites.v1"
    private static let liveTVRecentsKey = "liveTV.recently-watched.v1"
    private static let categoryProviderPrefix = "kyro.liveTV.categoryPreferences.build78.provider."
    private static let sourcesKey = "kyrox.radio.customSources.v1"
    private static let libraryKey = "kyrox.podcasts.library.v1"
    private static let progressKey = "kyrox.podcasts.progress.v1"
    private static let listeningKey = "kyrox.podcasts.listening.v1"
    private static let positionsFile = "KyroPodcasts/positions.json"
    private static let songsFile = "KyroRadio/recently-played-songs.json"
    private static let radioStats = "KyroRadioActivity/daily-v1.sqlite"
    private static let podcastStats = "KyroPodcastActivity/Activity.sqlite3"

    static let keys: Set<String> = Set(
        ["customSources", "favorites", "history", "collections", "organization", "preferences", "libraryLayout",
         "discoverLayout", "dismissedRecommendations", "playerTheme", "audioEffects", "trackPreferences",
         "iptvMusic", "iptvHistory", "importedTVHistory", "musicChoiceOCRPrototype"].map { "kyrox.radio.\($0).v1" }
        + ["library", "progress", "listening", "preferences", "automation", "playlists", "segments",
           "discoverRegion"].map { "kyrox.podcasts.\($0).v1" }
        + ["kyrox.radio.iptvFavoriteMetadata.v1"]
        + ["kyro.podcasts.libraryLayout.v1", "kyrox.radio.libraryGrid.v1", "kyrox.podcasts.libraryGrid",
           providersKey, liveTVFavoritesKey, liveTVRecentsKey, "liveTV.watchGuide.style.v1"])
    static let prefixes = ["kyrox.radio.sourcePage.", "kyro.liveTV.categoryPreferences."]

    private static func allowed(_ key: String) -> Bool {
        keys.contains(key) || prefixes.contains { key.hasPrefix($0) }
    }

    private func providerAccount(_ id: String) -> String { "provider.\(id)" }
    private func file(_ path: String) -> URL { support.appendingPathComponent(path) }

    // MARK: Export

    func export(settings: Data?) throws -> KyroMigrationPayload {
        var payload = KyroMigrationPayload()
        payload.settings = settings
        for (key, value) in defaults.dictionaryRepresentation() where Self.allowed(key) {
            payload.values[key] = try PropertyListSerialization.data(fromPropertyList: ["v": value], format: .binary, options: 0)
        }
        // Positions saved since the last complete snapshot belong to progress.
        if let recent = try? Data(contentsOf: file(Self.positionsFile)) {
            let merged = Self.object(local(Self.progressKey) as? Data).merging(Self.object(recent)) { $1 }
            payload.values[Self.progressKey] = try PropertyListSerialization.data(
                fromPropertyList: ["v": try Self.json(merged)], format: .binary, options: 0)
        }
        if let songs = try? Data(contentsOf: file(Self.songsFile)) { payload.files[Self.songsFile] = songs }
        for path in [Self.radioStats, Self.podcastStats] where FileManager.default.fileExists(atPath: file(path).path) {
            payload.files[path] = try Self.snapshot(file(path))
        }
        let letterboxd = LetterboxdBackup.exportAll(from: defaults, verifiedServerID: verifiedServerID)
        payload.letterboxd = letterboxd.isEmpty ? nil : letterboxd
        for provider in Self.array(local(Self.providersKey) as? Data) {
            guard let id = provider["id"] as? String else { continue }
            // A provider without its secret would arrive broken, so fail instead.
            guard let secret = readSecret(providerAccount(id)) else { throw KyroMigrationError.storage }
            payload.secrets[id] = secret
        }
        return payload
    }

    static func summary(_ payload: KyroMigrationPayload) -> KyroMigrationSummary {
        func data(_ key: String) -> Data? { value(payload, key) as? Data }
        return .init(providers: array(data(providersKey)).count, radioSources: array(data(sourcesKey)).count,
                     radioFavorites: array(data("kyrox.radio.favorites.v1")).count,
                     radioHistory: array(data("kyrox.radio.history.v1")).count,
                     podcasts: (object(data(libraryKey))["shows"] as? [Any])?.count ?? 0,
                     progress: object(data(progressKey)).count, letterboxdProfiles: payload.letterboxd?.count ?? 0)
    }

    /// A channel ID includes its provider UUID but not its account or endpoint.
    /// Never merge provider-bound data into a different catalog under the same UUID.
    @discardableResult
    func validateProviderIdentities(_ payload: KyroMigrationPayload) throws -> [String] {
        let localProviders = Self.array(local(Self.providersKey) as? Data)
        var localKinds: [UUID: String] = [:]
        for provider in localProviders {
            if let id = (provider["id"] as? String).flatMap(UUID.init(uuidString:)) {
                localKinds[id] = provider["kind"] as? String ?? "m3u"
            }
        }

        var seen = Set<UUID>()
        for provider in Self.array(Self.value(payload, Self.providersKey) as? Data) {
            guard let rawID = provider["id"] as? String, let id = UUID(uuidString: rawID), rawID == id.uuidString,
                  seen.insert(id).inserted, let backup = payload.secrets[rawID] else {
                throw KyroMigrationError.storage
            }
            let current = readSecret(providerAccount(id.uuidString))
            if let kind = localKinds[id] {
                guard current != nil else { throw KyroMigrationError.storage }
                guard kind == (provider["kind"] as? String ?? "m3u") else { throw KyroMigrationError.providerConflict }
            }
            if let current, !Self.sameSourceConfiguration(current, backup) {
                throw KyroMigrationError.providerConflict
            }
        }
        return seen.map(\.uuidString).sorted()
    }

    private static func sameSourceConfiguration(_ current: String, _ backup: String) -> Bool {
        if current == backup { return true }
        // Keychain configuration is JSON. Key order is incidental, but do not
        // guess whether differing URLs, credentials or unknown fields are equivalent.
        guard let a = try? JSONSerialization.jsonObject(with: Data(current.utf8)) as? NSDictionary,
              let b = try? JSONSerialization.jsonObject(with: Data(backup.utf8)) as? NSDictionary else { return false }
        return a == b
    }

    // MARK: Import

    /// Safe to run again after an interruption: every step merges into what is there.
    func apply(_ payload: KyroMigrationPayload, preferBackupProgress: Bool) throws {
        let providerIDs = try validateProviderIdentities(payload)
        let verifiedProviderIDs = Set(providerIDs)
        // Credentials first, so no provider is ever listed without them.
        for id in providerIDs {
            guard let secret = payload.secrets[id] else { throw KyroMigrationError.storage }
            if readSecret(providerAccount(id)) == nil, !saveSecret(providerAccount(id), secret) {
                throw KyroMigrationError.storage
            }
        }
        // A show subscribed here under another ID keeps its local ID.
        let aliases = showAliases(Self.object(Self.value(payload, Self.libraryKey) as? Data))
        func incoming(_ key: String) -> Any? {
            guard let value = Self.value(payload, key) else { return nil }
            if key == Self.liveTVFavoritesKey {
                return (value as? [String])?.filter { channel in
                    Self.channelProviderID(channel).map(verifiedProviderIDs.contains) ?? false
                }
            }
            if key == Self.liveTVRecentsKey, let data = value as? Data {
                let rows = Self.array(data).filter { row in
                    guard let provider = row["providerID"] as? String,
                          let channel = row["channelID"] as? String else { return false }
                    return verifiedProviderIDs.contains(provider) && Self.channelProviderID(channel) == provider
                }
                return try? Self.json(rows)
            }
            if key.hasPrefix(Self.categoryProviderPrefix),
               !verifiedProviderIDs.contains(String(key.dropFirst(Self.categoryProviderPrefix.count))) {
                return nil
            }
            guard !aliases.isEmpty, key.hasPrefix("kyrox.podcasts."), let data = value as? Data,
                  let object = try? JSONSerialization.jsonObject(with: data),
                  let renamed = try? Self.json(Self.rename(object, aliases)) else { return value }
            return renamed
        }
        let localDates = Self.object(local(Self.libraryKey) as? Data)["historyDates"] as? [String: Double] ?? [:]
        let backupDates = (incoming(Self.libraryKey) as? Data).map(Self.object)?["historyDates"] as? [String: Double] ?? [:]
        if let recent = try? Data(contentsOf: file(Self.positionsFile)) {
            let merged = Self.object(local(Self.progressKey) as? Data).merging(Self.object(recent)) { $1 }
            defaults.set(try Self.json(merged), forKey: Self.progressKey)
            try FileManager.default.removeItem(at: file(Self.positionsFile))
        }
        for key in payload.values.keys.sorted() where Self.allowed(key) {
            guard var value = incoming(key) else { continue }
            if key == Self.providersKey, let data = value as? Data {
                // The catalog isn't transferred; the app must download it again.
                let providers = Self.array(data).compactMap { provider -> [String: Any]? in
                    guard let id = provider["id"] as? String, readSecret(providerAccount(id)) != nil else { return nil }
                    var provider = provider
                    provider["lastRefreshed"] = nil
                    provider["catalogWasTruncated"] = nil
                    provider["channelCount"] = 0
                    return provider
                }
                value = try Self.json(providers)
            }
            if let current = local(key) {
                value = try merge(key, local: current, incoming: value, preferBackup: preferBackupProgress,
                                  localDates: localDates, backupDates: backupDates)
            }
            defaults.set(value, forKey: key)
        }
        // Each profile adopts its own Letterboxd choices when it next opens here.
        if let letterboxd = payload.letterboxd { LetterboxdBackup.stage(letterboxd, into: defaults) }
        for (path, data) in payload.files { try mergeFile(path, data) }
    }

    private func local(_ key: String) -> Any? { defaults.object(forKey: key) }

    /// Catalog IDs are only portable with their validated source in this backup.
    private static func channelProviderID(_ channel: String) -> String? {
        guard let separator = channel.firstIndex(of: ":"), channel.index(after: separator) < channel.endIndex else {
            return nil
        }
        return String(channel[..<separator])
    }

    private func merge(_ key: String, local: Any, incoming: Any, preferBackup: Bool,
                       localDates: [String: Double], backupDates: [String: Double]) throws -> Any {
        // Plain ID lists.
        if let mine = local as? [String], let theirs = incoming as? [String] {
            var seen = Set(mine)
            return mine + theirs.filter { seen.insert($0).inserted }
        }
        guard let mine = local as? Data, let theirs = incoming as? Data else { return incoming }
        let a = Self.object(mine), b = Self.object(theirs)
        switch key {
        case Self.providersKey:
            return try Self.json(Self.union(Self.array(mine), Self.array(theirs)) { $0["id"] as? String })
        case Self.sourcesKey:
            // Replace the disabled placeholder an ordinary restore leaves behind.
            let real = Self.array(mine).filter { !(($0["playlist"] as? String)?.hasPrefix("https://example.invalid/") ?? false) }
            return try Self.json(Self.union(real, Self.array(theirs)) { $0["id"] as? String })
        case "kyrox.radio.favorites.v1", "kyrox.radio.iptvFavoriteMetadata.v1":
            return try Self.json(Self.union(Self.array(mine), Self.array(theirs), id: Self.stationID))
        case "kyrox.radio.history.v1":
            return try Self.json(Self.newest(Self.array(mine) + Self.array(theirs), id: Self.stationID))
        case "kyrox.radio.iptvHistory.v1", Self.liveTVRecentsKey:
            let channel: ([String: Any]) -> String? = { "\($0["providerID"] ?? "")|\($0["channelID"] ?? "")" }
            return try Self.json(Self.newest(Self.array(mine) + Self.array(theirs), id: channel))
        case "kyrox.radio.collections.v1":
            var result = a
            var collections = a["collections"] as? [[String: Any]] ?? []
            for other in b["collections"] as? [[String: Any]] ?? [] {
                if let i = collections.firstIndex(where: { $0["id"] as? String == other["id"] as? String }) {
                    collections[i]["members"] = Self.union(
                        collections[i]["members"] as? [[String: Any]] ?? [],
                        other["members"] as? [[String: Any]] ?? []) { member in (try? Self.json(member["id"] ?? member))?.base64EncodedString() }
                } else {
                    collections.append(other)
                }
            }
            result["collections"] = collections
            return try Self.json(result)
        case "kyrox.podcasts.playlists.v1":
            var result = a
            result["playlists"] = Self.union(a["playlists"] as? [[String: Any]] ?? [],
                                             b["playlists"] as? [[String: Any]] ?? []) { $0["id"] as? String }
            for field in ["baselines", "appleShows"] {
                result[field] = (b[field] as? [String: Any] ?? [:]).merging(a[field] as? [String: Any] ?? [:]) { $1 }
            }
            return try Self.json(result)
        case Self.libraryKey:
            return try Self.json(Self.mergeLibrary(a, b))
        case Self.progressKey:
            var result = a
            for (episode, value) in b {
                guard let current = result[episode] as? [String: Any], let other = value as? [String: Any] else {
                    result[episode] = value
                    continue
                }
                if preferBackup || Self.isNewer(other, than: current, backupDates[episode], localDates[episode]) {
                    result[episode] = other
                }
            }
            return try Self.json(result)
        case Self.listeningKey:
            var result = a
            for field in ["episodes", "shows", "follows"] {
                result[field] = (b[field] as? [String: Any] ?? [:]).merging(a[field] as? [String: Any] ?? [:]) { $1 }
            }
            return try Self.json(result)
        case "kyrox.podcasts.segments.v1":
            return try Self.json(b.merging(a) { $1 })
        default:
            // Preferences and layouts are what a migration is meant to bring across.
            return incoming
        }
    }

    /// Dated listening wins by date; otherwise progress only moves forward.
    private static func isNewer(_ backup: [String: Any], than local: [String: Any],
                                _ backupDate: Double?, _ localDate: Double?) -> Bool {
        if let backupDate, let localDate { return backupDate > localDate }
        if localDate != nil { return false }
        let played = (backup["played"] as? Bool ?? false, local["played"] as? Bool ?? false)
        if played.0 != played.1 { return played.0 }
        return (backup["position"] as? Double ?? 0) > (local["position"] as? Double ?? 0)
    }

    private static func mergeLibrary(_ a: [String: Any], _ b: [String: Any]) -> [String: Any] {
        var result = a
        var shows = a["shows"] as? [[String: Any]] ?? []
        for other in b["shows"] as? [[String: Any]] ?? [] {
            if let i = shows.firstIndex(where: { $0["id"] as? String == other["id"] as? String }) {
                for (field, value) in other where isEmpty(shows[i][field]) { shows[i][field] = value }
            } else if shows.count < 150 {
                shows.append(other)
            }
        }
        result["shows"] = shows
        for field in ["saved", "favoriteShows"] {
            var seen = Set(a[field] as? [String] ?? [])
            result[field] = (a[field] as? [String] ?? []) + (b[field] as? [String] ?? []).filter { seen.insert($0).inserted }
        }
        let dates = (a["historyDates"] as? [String: Double] ?? [:]).merging(b["historyDates"] as? [String: Double] ?? [:]) { max($0, $1) }
        let episodeID: ([String: Any]) -> String? = { ($0["episode"] as? [String: Any])?["id"] as? String }
        let history = union(a["history"] as? [[String: Any]] ?? [], b["history"] as? [[String: Any]] ?? [], id: episodeID)
        // Stable: undated rows keep their order after dated ones.
        let ordered = history.enumerated().sorted {
            let x = episodeID($0.element).flatMap { dates[$0] } ?? 0, y = episodeID($1.element).flatMap { dates[$0] } ?? 0
            return x == y ? $0.offset < $1.offset : x > y
        }.map(\.element)
        result["history"] = Array(ordered.prefix(150))
        if !dates.isEmpty { result["historyDates"] = dates }
        result["retained"] = (b["retained"] as? [String: Any] ?? [:]).merging(a["retained"] as? [String: Any] ?? [:]) { $1 }
        // The local queue stays unless it is empty.
        if isEmpty((a["queue"] as? [String: Any])?["entries"]) { result["queue"] = b["queue"] ?? a["queue"] }
        return result
    }

    private static func isEmpty(_ value: Any?) -> Bool {
        if let text = value as? String { return text.isEmpty }
        if let list = value as? [Any] { return list.isEmpty }
        return value == nil
    }

    /// Backup show ID to local ID, for shows that match by feed address only.
    private func showAliases(_ incoming: [String: Any]) -> [String: String] {
        let mine = Self.object(local(Self.libraryKey) as? Data)["shows"] as? [[String: Any]] ?? []
        func addresses(_ show: [String: Any]) -> Set<String> {
            Set(["feed", "portableFeed"].compactMap { show[$0] as? String })
        }
        let known = Set(mine.compactMap { $0["id"] as? String })
        var result: [String: String] = [:]
        for show in incoming["shows"] as? [[String: Any]] ?? [] {
            guard let id = show["id"] as? String, !known.contains(id),
                  let match = mine.first(where: { !addresses($0).isDisjoint(with: addresses(show)) })?["id"] as? String else { continue }
            result[id] = match
        }
        return result
    }

    private static func rename(_ value: Any, _ aliases: [String: String]) -> Any {
        func name(_ text: String) -> String {
            let parts = text.split(separator: ":", maxSplits: 1, omittingEmptySubsequences: false)
            guard let first = parts.first, let alias = aliases[String(first)] else { return text }
            return parts.count == 1 ? alias : alias + ":" + parts[1]
        }
        if let text = value as? String { return name(text) }
        if let list = value as? [Any] { return list.map { rename($0, aliases) } }
        if let object = value as? [String: Any] {
            return Dictionary(object.map { (name($0.key), rename($0.value, aliases)) }, uniquingKeysWith: { first, _ in first })
        }
        return value
    }

    // MARK: Files

    private func mergeFile(_ path: String, _ data: Data) throws {
        guard [Self.songsFile, Self.radioStats, Self.podcastStats].contains(path) else { return }
        let target = file(path)
        try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        if !FileManager.default.fileExists(atPath: target.path) {
            try data.write(to: target, options: .atomic)
        } else if path == Self.songsFile {
            let rows = Self.union(Self.array(try Data(contentsOf: target)), Self.array(data)) { $0["id"] as? String }
            let sorted = rows.sorted { ($0["date"] as? Double ?? 0) > ($1["date"] as? Double ?? 0) }
            try Self.json(Array(sorted.prefix(500))).write(to: target, options: .atomic)
        } else {
            try Self.mergeDatabase(data, into: target, tables: path == Self.radioStats ? ["activity"] : ["activity", "coverage"])
        }
    }

    /// A consistent in-memory copy, including anything still in the write-ahead log.
    private static func snapshot(_ url: URL) throws -> Data {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK else { throw KyroMigrationError.storage }
        var size: sqlite3_int64 = 0
        guard let bytes = sqlite3_serialize(db, "main", &size, 0) else { throw KyroMigrationError.storage }
        defer { sqlite3_free(bytes) }
        var data = Data(bytes: bytes, count: Int(size))
        // A write-ahead-log header can't be opened in memory; the pages are
        // already complete, so mark the copy as an ordinary journal database.
        if data.count > 19 { data[18] = 1; data[19] = 1 }
        return data
    }

    /// Adds rows the destination lacks, with the source held only in memory.
    private static func mergeDatabase(_ data: Data, into url: URL, tables: [String]) throws {
        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK,
              sqlite3_exec(db, "ATTACH ':memory:' AS source", nil, nil, nil) == SQLITE_OK,
              let buffer = sqlite3_malloc64(sqlite3_uint64(data.count)) else { throw KyroMigrationError.storage }
        data.copyBytes(to: buffer.assumingMemoryBound(to: UInt8.self), count: data.count)
        let flags = UInt32(SQLITE_DESERIALIZE_FREEONCLOSE | SQLITE_DESERIALIZE_READONLY)
        guard sqlite3_deserialize(db, "source", buffer.assumingMemoryBound(to: UInt8.self),
                                  sqlite3_int64(data.count), sqlite3_int64(data.count), flags) == SQLITE_OK else {
            throw KyroMigrationError.storage
        }
        for table in tables {
            // Coverage keeps the earlier start; activity keeps the local row.
            let sql = table == "coverage"
                ? "UPDATE main.coverage SET started = min(started, coalesce((SELECT min(started) FROM source.coverage), started))"
                : "INSERT OR IGNORE INTO main.\(table) SELECT * FROM source.\(table)"
            guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw KyroMigrationError.storage }
        }
    }

    // MARK: JSON

    private static func value(_ payload: KyroMigrationPayload, _ key: String) -> Any? {
        guard let data = payload.values[key] else { return nil }
        return (try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])?["v"]
    }
    private static func object(_ data: Data?) -> [String: Any] {
        data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] } ?? [:]
    }
    private static func array(_ data: Data?) -> [[String: Any]] {
        data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [[String: Any]] } ?? []
    }
    private static func json(_ value: Any) throws -> Data {
        try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .fragmentsAllowed])
    }
    private static func stationID(_ row: [String: Any]) -> String? { (row["station"] as? [String: Any])?["id"] as? String }

    /// Local rows first and unchanged; incoming rows with new IDs follow.
    private static func union(_ local: [[String: Any]], _ incoming: [[String: Any]],
                              id: ([String: Any]) -> String?) -> [[String: Any]] {
        var seen = Set(local.compactMap(id))
        return local + incoming.filter { row in id(row).map { seen.insert($0).inserted } ?? false }
    }
    private static func newest(_ rows: [[String: Any]], id: ([String: Any]) -> String?) -> [[String: Any]] {
        var seen = Set<String>()
        return rows.sorted { ($0["date"] as? Double ?? 0) > ($1["date"] as? Double ?? 0) }
            .filter { row in id(row).map { seen.insert($0).inserted } ?? false }
    }
}

/// An import waits here until the next launch, before any store has loaded, so
/// running screens cannot overwrite it. The staged copy is encrypted with a
/// random key held in this app's Keychain.
struct KyroMigrationStaging {
    private struct Pending: Codable { var payload: KyroMigrationPayload; var preferBackupProgress: Bool }
    static let keyAccount = "migration.stagingKey"
    static let resultKey = "kyro.migration.lastResult"
    let store: KyroMigrationStore

    private var url: URL { store.support.appendingPathComponent("KyroMigration/pending.bin") }
    var isPending: Bool { FileManager.default.fileExists(atPath: url.path) }

    func stage(_ payload: KyroMigrationPayload, preferBackupProgress: Bool) throws {
        try store.validateProviderIdentities(payload)
        let key: SymmetricKey
        if let saved = store.readSecret(Self.keyAccount).flatMap({ Data(base64Encoded: $0) }) {
            key = SymmetricKey(data: saved)
        } else {
            key = SymmetricKey(size: .bits256)
            let text = key.withUnsafeBytes { Data($0).base64EncodedString() }
            guard store.saveSecret(Self.keyAccount, text) else { throw KyroMigrationError.storage }
        }
        let plain = try JSONEncoder().encode(Pending(payload: payload, preferBackupProgress: preferBackupProgress))
        guard let sealed = try AES.GCM.seal(plain, using: key).combined else { throw KyroMigrationError.storage }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        #if os(iOS)
        try sealed.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        #else
        try sealed.write(to: url, options: .atomic)
        #endif
    }

    /// On failure the staged import stays and is tried again at the next launch.
    func applyPending() {
        guard isPending else { return }
        // A locked Keychain or file leaves the import for later.
        guard let saved = store.readSecret(Self.keyAccount).flatMap({ Data(base64Encoded: $0) }),
              let sealed = try? Data(contentsOf: url) else { return }
        guard let box = try? AES.GCM.SealedBox(combined: sealed),
              let plain = try? AES.GCM.open(box, using: SymmetricKey(data: saved)),
              let pending = try? JSONDecoder().decode(Pending.self, from: plain) else {
            try? FileManager.default.removeItem(at: url)
            store.defaults.set("The pending migration couldn't be read. Import the file again.", forKey: Self.resultKey)
            return
        }
        do {
            try store.apply(pending.payload, preferBackupProgress: pending.preferBackupProgress)
            try FileManager.default.removeItem(at: url)
            store.defaults.set("Migration import finished. Open Live TV to reload channels.", forKey: Self.resultKey)
        } catch KyroMigrationError.providerConflict {
            // Re-check at launch because the local provider may have changed
            // after review. Keep the encrypted file and explain why it is held.
            store.defaults.set(KyroMigrationError.providerConflict.localizedDescription, forKey: Self.resultKey)
        } catch {
            store.defaults.set("The migration import didn't finish. It will be tried again next launch.", forKey: Self.resultKey)
        }
    }
}
#endif
