#if KYRO_MIGRATION_HOST_TESTS
import Foundation
import SQLite3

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
        let provider = UUID().uuidString, source = UUID().uuidString
        let secret = "http://user:hunter2@panel.example.invalid"
        let stats = "KyroRadioActivity/daily-v1.sqlite"
        let table = "CREATE TABLE IF NOT EXISTS activity(day INTEGER PRIMARY KEY, payload BLOB);"

        let old = Device()
        old.set("liveTV.providers.v1", [["id": provider, "name": "P", "channelCount": 9, "lastRefreshed": 1.0, "kind": "m3u"]])
        old.secrets["provider.\(provider)"] = secret
        old.set("kyrox.radio.customSources.v1", [["id": source, "name": "iHeart", "playlist": "https://real.example.com/a.m3u"]])
        old.set("kyrox.radio.favorites.v1", [["station": ["id": "s1"]], ["station": ["id": "s2"]]])
        old.set("kyrox.radio.history.v1", [["station": ["id": "s1"], "date": 50.0]])
        old.defaults.set(["c1", "c2"], forKey: "liveTV.favorites.v1")
        old.set("kyrox.podcasts.library.v1", [
            "shows": [["id": "old", "feed": "https://f.example.com/x", "title": "X", "publisher": "Pub", "artwork": "https://i.example.com/a"]],
            "saved": ["old:e1"], "history": [], "queue": ["entries": []]])
        old.set("kyrox.podcasts.progress.v1", [
            "old:e1": ["position": 10.0, "duration": 100.0, "played": false],
            "old:e2": ["position": 80.0, "duration": 100.0, "played": false],
            "old:e3": ["position": 5.0, "duration": 100.0, "played": false]])
        old.defaults.set("private", forKey: "kyro.unrelated.service.key")
        _ = old.database(stats, table + "INSERT INTO activity VALUES(1, x'01'); INSERT INTO activity VALUES(2, x'02');")

        let payload = try old.store.export(settings: Data("{}".utf8))
        check(payload.secrets == [provider: secret], "provider secret is exported")
        check(payload.values["kyro.unrelated.service.key"] == nil, "keys outside the whitelist stay behind")
        check(KyroMigrationStore.summary(payload).radioFavorites == 2, "summary counts")

        let password = "correct horse battery"
        let sealed = try KyroMigrationCrypto.seal(payload, password: password)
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
        let opened = try KyroMigrationCrypto.open(sealed, password: password)

        let new = Device()
        new.set("kyrox.radio.customSources.v1", [["id": source, "name": "iHeart", "enabled": false,
                                                  "playlist": "https://example.invalid/reenter-radio-feed"]])
        new.set("kyrox.radio.favorites.v1", [["station": ["id": "s3"]]])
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
        check(new.defaults.stringArray(forKey: "liveTV.favorites.v1") == ["c1", "c2"], "channel favorites")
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

        let before = new.defaults.data(forKey: "kyrox.podcasts.library.v1")
        try new.store.apply(opened, preferBackupProgress: false)
        check(new.rows("kyrox.radio.favorites.v1").count == 3 && new.rows("liveTV.providers.v1").count == 1
              && new.defaults.data(forKey: "kyrox.podcasts.library.v1") == before, "importing twice changes nothing")
        try new.store.apply(opened, preferBackupProgress: true)
        check(position("new:e1") == 10, "backup progress replaces only when chosen")

        let empty = Device()
        try empty.store.apply(opened, preferBackupProgress: false)
        check(empty.database(stats, "") == 2, "statistics copied to a fresh install")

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
}
#endif
