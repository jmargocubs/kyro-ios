#if KYRO_MIGRATION_HOST_TESTS
import Foundation
import SQLite3
import UniformTypeIdentifiers

/// Encrypted migration backup: envelope, export, merge rules and staged apply.
/// Synthetic data only; secrets live in dictionaries, not the Keychain.
@main
enum KyroMigrationHostChecks {
    nonisolated(unsafe) private static var count = 0
    private static func check(_ valid: Bool, _ message: String) {
        precondition(valid, message)
        count += 1
    }

    private final class Device {
        let suite = "kyro.migration.\(UUID())"
        let defaults: UserDefaults
        let support = URL.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        var secrets: [String: String] = [:]
        init() { defaults = UserDefaults(suiteName: suite)! }
        deinit { defaults.removePersistentDomain(forName: suite) }
        var store: KyroMigrationStore {
            KyroMigrationStore(defaults: defaults, support: support,
                               readSecret: { [unowned self] in secrets[$0] },
                               saveSecret: { [unowned self] in secrets[$0] = $1; return true })
        }
        func set(_ key: String, _ value: Any) {
            defaults.set(try! JSONSerialization.data(withJSONObject: value), forKey: key)
        }
        func json(_ key: String) -> Any { try! JSONSerialization.jsonObject(with: defaults.data(forKey: key)!) }
        func rows(_ key: String) -> [[String: Any]] { json(key) as! [[String: Any]] }
        func object(_ key: String) -> [String: Any] { json(key) as! [String: Any] }
        func database(_ path: String, _ sql: String) -> Int {
            let url = support.appendingPathComponent(path)
            try! FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            var db: OpaquePointer?, statement: OpaquePointer?
            sqlite3_open(url.path, &db)
            defer { sqlite3_finalize(statement); sqlite3_close(db) }
            precondition(sqlite3_exec(db, "PRAGMA journal_mode=WAL;" + sql, nil, nil, nil) == SQLITE_OK)
            sqlite3_prepare_v2(db, "SELECT count(*) FROM activity", -1, &statement, nil)
            sqlite3_step(statement)
            return Int(sqlite3_column_int(statement, 0))
        }
    }

    static func main() throws {
        let provider = UUID().uuidString, source = UUID().uuidString, orphan = UUID().uuidString
        let scopedCategory = "kyro.liveTV.categoryPreferences.build78.provider.\(provider)"
        let orphanCategory = "kyro.liveTV.categoryPreferences.build78.provider.\(orphan)"
        let secret = "http://user:hunter2@panel.example.invalid"
        let stats = "KyroRadioActivity/daily-v1.sqlite"
        let table = "CREATE TABLE IF NOT EXISTS activity(day INTEGER PRIMARY KEY, payload BLOB);"

        let old = Device()
        old.set("liveTV.providers.v1", [["id": provider, "name": "P", "channelCount": 9, "lastRefreshed": 1.0, "kind": "m3u"]])
        old.secrets["provider.\(provider)"] = secret
        old.set("kyrox.radio.customSources.v1", [["id": source, "name": "iHeart", "playlist": "https://real.example.com/a.m3u"]])
        old.set("kyrox.radio.favorites.v1", [["station": ["id": "s1"]], ["station": ["id": "s2"]]])
        old.set("kyrox.radio.history.v1", [["station": ["id": "s1"], "date": 50.0]])
        old.defaults.set(["\(provider):c1", "\(provider):c2", "\(orphan):shared", "unscoped"],
                         forKey: "liveTV.favorites.v1")
        old.set("liveTV.recently-watched.v1", [
            ["providerID": provider, "channelID": "\(provider):c1"],
            ["providerID": orphan, "channelID": "\(orphan):shared"],
            ["providerID": provider, "channelID": "\(orphan):shared"]])
        old.set(scopedCategory, ["pinned": ["Sports"]])
        old.set(orphanCategory, ["pinned": ["Unverified"]])
        old.set("kyrox.radio.iptvFavoriteMetadata.v1", [["station": ["id": "c1"]]])
        old.set("kyrox.podcasts.library.v1", [
            "shows": [["id": "old", "feed": "https://f.example.com/x", "title": "X", "publisher": "Pub", "artwork": "https://i.example.com/a"]],
            "saved": ["old:e1"], "history": [], "queue": ["entries": []]])
        old.set("kyrox.podcasts.progress.v1", [
            "old:e1": ["position": 10.0, "duration": 100.0, "played": false],
            "old:e2": ["position": 80.0, "duration": 100.0, "played": false],
            "old:e3": ["position": 5.0, "duration": 100.0, "played": false]])
        old.defaults.set("private", forKey: "kyro.unrelated.service.key")
        // Letterboxd choices of one profile, saved under this device's own account ID.
        let oldScope = LetterboxdScope(serverID: "entry-old", accountID: "old-device-account", profileID: "p1")
        let letterboxd = LetterboxdSettings(enabled: true, members: ["critic_one", "critic_two"], ownUsername: "me_here",
                                            modified: Date(timeIntervalSince1970: 100))
        old.defaults.set(try JSONEncoder().encode(letterboxd), forKey: LetterboxdBackup.keyPrefix + oldScope.storageSuffix)
        _ = old.database(stats, table + "INSERT INTO activity VALUES(1, x'01'); INSERT INTO activity VALUES(2, x'02');")

        var oldStore = old.store
        oldStore.verifiedServerID = { $0 == "entry-old" ? "silo-1" : nil }
        let payload = try oldStore.export(settings: Data("{}".utf8))
        check(payload.letterboxd?.count == 1 && KyroMigrationStore.summary(payload).letterboxdProfiles == 1,
              "Letterboxd choices are exported per profile")
        check(try JSONEncoder().encode(payload).range(of: Data("old-device-account".utf8)) == nil,
              "no device account ID travels")
        check(payload.secrets == [provider: secret], "provider secret is exported")
        check(payload.values["kyro.unrelated.service.key"] == nil, "keys outside the whitelist stay behind")
        check(KyroMigrationStore.summary(payload).radioFavorites == 2, "summary counts")

        let password = "correct horse battery"
        let sealed = try KyroMigrationCrypto.seal(payload, password: password)
        let pickerData = try checkPickerImport(sealed, in: old.support)
        check(sealed.range(of: Data("hunter2".utf8)) == nil && sealed.range(of: Data("real.example".utf8)) == nil,
              "no plaintext in the file")
        func error(_ data: Data, _ password: String) -> KyroMigrationError? {
            do { _ = try KyroMigrationCrypto.open(data, password: password); return nil }
            catch { return error as? KyroMigrationError }
        }
        check(error(sealed, "wrong password!!") == .wrongPasswordOrDamaged, "wrong password")
        var tampered = sealed
        tampered[tampered.count - 1] ^= 1
        check(error(tampered, password) == .wrongPasswordOrDamaged, "tampered body")
        tampered = sealed
        tampered[11] ^= 1
        check(error(tampered, password) == .wrongPasswordOrDamaged, "tampered header")
        check(error(Data("{\"schemaVersion\":2}".utf8), password) == .notMigrationFile, "ordinary backup is not a migration")
        do { _ = try KyroMigrationCrypto.seal(payload, password: "short"); check(false, "weak password") }
        catch { check(error as? KyroMigrationError == .weakPassword, "weak password") }
        let opened = try KyroMigrationCrypto.open(pickerData, password: password)

        let new = Device()
        new.set(orphanCategory, ["pinned": ["Keep local"]])
        new.set("kyrox.radio.customSources.v1", [["id": source, "name": "iHeart", "enabled": false,
                                                  "playlist": "https://example.invalid/reenter-radio-feed"]])
        new.set("kyrox.radio.favorites.v1", [["station": ["id": "s3"]]])
        new.set("kyrox.radio.iptvFavoriteMetadata.v1", [["station": ["id": "c2"]]])
        new.set("kyrox.radio.history.v1", [["station": ["id": "s1"], "date": 90.0]])
        new.set("kyrox.podcasts.library.v1", [
            "shows": [["id": "new", "feed": "https://f.example.com/x", "title": "Mine", "publisher": ""]],
            "saved": [], "history": [], "queue": ["entries": []]])
        new.set("kyrox.podcasts.progress.v1", [
            "new:e1": ["position": 60.0, "duration": 100.0, "played": false],
            "new:e2": ["position": 20.0, "duration": 100.0, "played": false]])
        _ = new.database(stats, table + "INSERT INTO activity VALUES(2, x'ff'); INSERT INTO activity VALUES(3, x'03');")

        let staging = KyroMigrationStaging(store: new.store)
        try staging.stage(opened, preferBackupProgress: false)
        let staged = try Data(contentsOf: new.support.appendingPathComponent("KyroMigration/pending.bin"))
        check(staged.range(of: Data("hunter2".utf8)) == nil, "staged copy is encrypted")
        check(new.defaults.data(forKey: "liveTV.providers.v1") == nil, "staging changes no store")
        staging.applyPending()
        check(!staging.isPending, "applied import is removed")

        check(new.secrets["provider.\(provider)"] == secret, "secret restored")
        let restored = new.rows("liveTV.providers.v1")
        check(restored.count == 1 && restored[0]["lastRefreshed"] == nil && restored[0]["channelCount"] as? Int == 0,
              "provider arrives needing a catalog refresh")
        check(new.rows("kyrox.radio.customSources.v1").map { $0["playlist"] as? String } == ["https://real.example.com/a.m3u"],
              "real source replaces the placeholder")
        check(new.rows("kyrox.radio.favorites.v1").count == 3, "favorites union")
        check(new.rows("kyrox.radio.history.v1").first?["date"] as? Double == 90, "newer history wins")
        check(new.defaults.stringArray(forKey: "liveTV.favorites.v1") == ["\(provider):c1", "\(provider):c2"],
              "only favorites from a validated backup provider are restored")
        check(new.rows("liveTV.recently-watched.v1").compactMap { $0["channelID"] as? String } == ["\(provider):c1"],
              "orphan or cross-provider history cannot be restored")
        check(new.object(scopedCategory)["pinned"] as? [String] == ["Sports"]
              && new.object(orphanCategory)["pinned"] as? [String] == ["Keep local"],
              "restore category pins only for a provider in the backup")
        check(new.rows("kyrox.radio.iptvFavoriteMetadata.v1").count == 2, "encrypted migration merges IPTV favorite metadata")
        let library = new.object("kyrox.podcasts.library.v1")
        let shows = library["shows"] as! [[String: Any]]
        check(shows.count == 1 && shows[0]["id"] as? String == "new" && shows[0]["title"] as? String == "Mine"
              && shows[0]["publisher"] as? String == "Pub" && shows[0]["artwork"] != nil, "same feed merges and fills metadata")
        check(library["saved"] as? [String] == ["new:e1"], "episode IDs follow the local show")
        func position(_ episode: String) -> Double? {
            (new.object("kyrox.podcasts.progress.v1")[episode] as? [String: Any])?["position"] as? Double
        }
        check(position("new:e1") == 60 && position("new:e2") == 80 && position("new:e3") == 5, "progress only moves forward")
        check(new.database(stats, "") == 3, "statistics add missing days")
        let newScope = LetterboxdScope(serverID: "entry-new", accountID: "new-device-account", profileID: "p1",
                                       verifiedServerID: "silo-1")
        check(LetterboxdBackup.pending(new.defaults).count == 1, "Letterboxd waits for its profile")
        let adopted = MainActor.assumeIsolated { LetterboxdSocialStore(defaults: new.defaults, scope: newScope).settings }
        check(adopted == letterboxd, "the same server profile adopts it under the new account ID")
        let other = LetterboxdScope(serverID: "entry-new", accountID: "new-device-account", profileID: "p2",
                                    verifiedServerID: "silo-1")
        check(MainActor.assumeIsolated { LetterboxdSocialStore(defaults: new.defaults, scope: other).settings } == .init(),
              "another profile never receives it")

        let before = new.defaults.data(forKey: "kyrox.podcasts.library.v1")
        try new.store.apply(opened, preferBackupProgress: false)
        check(new.rows("kyrox.radio.favorites.v1").count == 3 && new.rows("liveTV.providers.v1").count == 1
              && new.defaults.data(forKey: "kyrox.podcasts.library.v1") == before, "importing twice changes nothing")
        check(LetterboxdBackup.pending(new.defaults).count == 1
              && MainActor.assumeIsolated { LetterboxdSocialStore(defaults: new.defaults, scope: newScope).members }
                == ["critic_one", "critic_two", "me_here"], "a repeated import adds no duplicate members")
        try new.store.apply(opened, preferBackupProgress: true)
        check(position("new:e1") == 10, "backup progress replaces only when chosen")

        let empty = Device()
        try empty.store.apply(opened, preferBackupProgress: false)
        check(empty.database(stats, "") == 2, "statistics copied to a fresh install")

        let conflict = Device()
        conflict.set("liveTV.providers.v1", [["id": provider, "name": "Local", "kind": "m3u"]])
        conflict.secrets["provider.\(provider)"] = "https://other.example.invalid/catalog"
        conflict.defaults.set(["\(provider):local"], forKey: "liveTV.favorites.v1")
        let held = KyroMigrationStaging(store: conflict.store)
        do { try held.stage(opened, preferBackupProgress: false); check(false, "staged conflicting provider") }
        catch { check(error as? KyroMigrationError == .providerConflict && !held.isPending, "reject before staging") }
        do { try conflict.store.apply(opened, preferBackupProgress: false); check(false, "applied conflicting provider") }
        catch { check(error as? KyroMigrationError == .providerConflict, "reject the reused provider UUID") }
        check(conflict.defaults.stringArray(forKey: "liveTV.favorites.v1") == ["\(provider):local"]
              && conflict.defaults.data(forKey: "kyrox.podcasts.library.v1") == nil
              && conflict.secrets["provider.\(provider)"] == "https://other.example.invalid/catalog",
              "conflict leaves favorites, unrelated stores and credentials untouched")

        let same = Device()
        same.set("liveTV.providers.v1", [["id": provider, "name": "Renamed", "kind": "m3u"]])
        same.secrets["provider.\(provider)"] = #"{"kind":"m3u","playlistURL":"https://same.example.invalid/feed"}"#
        var reordered = opened
        reordered.secrets[provider] = #"{"playlistURL":"https://same.example.invalid/feed","kind":"m3u"}"#
        let rechecked = KyroMigrationStaging(store: same.store)
        try rechecked.stage(reordered, preferBackupProgress: false)
        same.secrets["provider.\(provider)"] = "changed-after-staging"
        rechecked.applyPending()
        check(rechecked.isPending && same.defaults.data(forKey: "kyrox.podcasts.library.v1") == nil
              && same.defaults.string(forKey: KyroMigrationStaging.resultKey) == KyroMigrationError.providerConflict.localizedDescription,
              "provider changed after review: hold the staged file without writing")
        same.secrets["provider.\(provider)"] = #"{"kind":"m3u","playlistURL":"https://same.example.invalid/feed"}"#
        rechecked.applyPending()
        check(!rechecked.isPending && same.rows("liveTV.providers.v1").first?["name"] as? String == "Renamed",
              "equivalent source configuration allows import and keeps local provider metadata")

        let locked = Device()
        let lockedStaging = KyroMigrationStaging(store: locked.store)
        try lockedStaging.stage(opened, preferBackupProgress: false)
        let key = locked.secrets.removeValue(forKey: KyroMigrationStaging.keyAccount)
        lockedStaging.applyPending()
        check(lockedStaging.isPending, "an unavailable Keychain keeps the import")
        locked.secrets[KyroMigrationStaging.keyAccount] = key
        lockedStaging.applyPending()
        check(!lockedStaging.isPending && locked.secrets["provider.\(provider)"] == secret, "and it applies later")

        old.secrets = [:]
        do { _ = try old.store.export(settings: nil); check(false, "missing secret") }
        catch { check(error as? KyroMigrationError == .storage, "export never silently omits a provider") }
        print("Migration: \(count) checks passed.")
    }

    private static func checkPickerImport(_ sealed: Data, in directory: URL) throws -> Data {
        let plist = try Data(contentsOf: URL(fileURLWithPath: "iosApp/iosApp/Info.plist"))
        let info = try PropertyListSerialization.propertyList(from: plist, format: nil) as? [String: Any]
        let declarations = info?["UTExportedTypeDeclarations"] as? [[String: Any]]
        let type = KyroMigrationFile.documentType
        let declaration = declarations?.first { $0["UTTypeIdentifier"] as? String == type.identifier }
        let tags = declaration?["UTTypeTagSpecification"] as? [String: [String]]
        check(tags?["public.filename-extension"] == ["kyromigration"], "iOS declares the Build 167 extension")
        let conforms = declaration?["UTTypeConformsTo"] as? [String]
        check(conforms?.contains(UTType.data.identifier) == true && conforms?.contains(UTType.content.identifier) == true,
              "Files recognizes the declaration as a data document")
        let accepted = KyroMigrationFile.importerTypes
        check([type, .data, .item].allSatisfy { reported in accepted.contains { reported.conforms(to: $0) } },
              "picker accepts declared backups and generic provider types")

        // A synthetic fixture sealed by the legacy exporter at a8c80aaf,
        // not by the implementation under test.
        let legacyCopy = directory.appendingPathComponent("Kyro-Complete-Migration.kyromigration")
        check(legacyCopy.pathExtension == KyroMigrationFile.filenameExtension, "new exports keep the legacy extension")
        let legacyData = Data(base64Encoded: """
            S1lST01JRzEACSfAIU3K4YLZ8dbQojpSWEppfMjIBcTHrt9LYxp/TQDbLA7ya/NpRZ+0hpgCGPZ99LG5qdNDAWotfqny2dUVP33h9MPjlFuQWXrx3bQFGPPsJIurKqARlFjUSF+dE9bFm8TrIfvt87tN++JtSllyWupyjlqM9jEi9JI8+ZXtErTNscd/q9cRSNRunCQXYtfQddI93Ot4KVAvGSV2k5s=
            """)!
        try legacyData.write(to: legacyCopy)
        let legacyPayload = try KyroMigrationCrypto.open(
            KyroMigrationFile.readPickerCopy(legacyCopy), password: "legacy fixture password")
        check(legacyPayload.settings == Data("legacy synthetic settings".utf8), "the legacy envelope unlocks as-is")

        let currentCopy = directory.appendingPathComponent("Kyro Migration.\(KyroMigrationFile.filenameExtension)")
        try sealed.write(to: currentCopy)
        let pickerData = try KyroMigrationFile.readPickerCopy(currentCopy)
        check(pickerData == sealed, "the picker copy reaches unlock byte-for-byte")

        let invalid = directory.appendingPathComponent("Not a backup.kyromigration")
        try Data("{}".utf8).write(to: invalid)
        func readError(_ url: URL) -> KyroMigrationError? {
            do { _ = try KyroMigrationFile.readPickerCopy(url); return nil }
            catch { return error as? KyroMigrationError }
        }
        check(readError(invalid) == .notMigrationFile, "renaming another file does not make it a migration")
        check(readError(directory) == .notMigrationFile, "directories aren't migration backups")

        let oversized = try FileHandle(forWritingTo: invalid)
        try oversized.truncate(atOffset: UInt64(KyroMigrationCrypto.maximumBytes) + 1)
        try oversized.close()
        check(readError(invalid) == .tooLarge, "oversized files are rejected before unlock")
        return pickerData
    }
}
#endif
