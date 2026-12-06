#if !os(tvOS)
import Foundation
import XCTest
#if !KYRO_STANDALONE_TESTS
@testable import Silo
#endif

/// Letterboxd in Settings Backup (.kyrosettings) and in the complete migration's Letterboxd
/// entries. Synthetic names and IDs only.
@MainActor
final class LetterboxdBackupTests: XCTestCase {
    private final class Journal: RestoreJournalStoring {
        var stored: RestoreJournal?
        func load() throws -> RestoreJournal? { stored }
        func save(_ journal: RestoreJournal) throws { stored = journal }
        func clear() throws { stored = nil }
    }

    private struct Failure: Error {}
    private let app = SettingsBackupAppInfo(version: "1", build: "1", platform: "iOS", idiom: "phone")
    private var suites: [String] = []

    override func tearDown() {
        for suite in suites { UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite) }
        suites = []
        super.tearDown()
    }

    private func defaults() throws -> UserDefaults {
        let suite = "LetterboxdBackupTests.\(UUID().uuidString)"
        suites.append(suite)
        return try XCTUnwrap(UserDefaults(suiteName: suite))
    }

    /// The same server profile as seen by two installations: different server entry and account IDs.
    private let phoneA = LetterboxdScope(serverID: "entry-lan", accountID: "device-a-account",
                                         profileID: "profile-1", verifiedServerID: "silo-server")
    private let phoneB = LetterboxdScope(serverID: "entry-remote", accountID: "device-b-account",
                                         profileID: "profile-1", verifiedServerID: "silo-server")
    private let sibling = LetterboxdScope(serverID: "entry-remote", accountID: "device-b-account",
                                          profileID: "profile-2", verifiedServerID: "silo-server")

    private func registry(_ store: LetterboxdSocialStore, failing: Bool = false) -> SettingsBackupRegistry {
        var settings = [LetterboxdBackup.setting(store: store)]
        if failing {
            settings.append(BackupSetting(id: "downloads.later", group: .downloads, title: "Later",
                                          validate: { _ in true }, read: { .bool(false) },
                                          write: { _ in throw Failure() }))
        }
        return SettingsBackupRegistry(settings: settings, deviceIdiom: "phone")
    }

    private func export(_ store: LetterboxdSocialStore, extra: Bool = false) throws -> Data {
        var groups: Set<SettingsBackupGroup> = [.letterboxd]
        if extra { groups.insert(.downloads) }
        let registry = extra ? SettingsBackupRegistry(settings: registry(store).settings + [
            BackupSetting(id: "downloads.later", group: .downloads, title: "Later",
                          validate: { _ in true }, read: { .bool(true) }, write: { _ in })], deviceIdiom: "phone")
            : registry(store)
        return try SettingsBackupExporter.export(registry: registry, groups: groups, app: app)
    }

    private func restore(_ data: Data, into store: LetterboxdSocialStore, failing: Bool = false,
                         journal: Journal = Journal()) throws -> (RestorePreview, RestoreOutcome) {
        let registry = registry(store, failing: failing)
        let preview = SettingsBackupPlanner.preview(try SettingsBackupCodec.decode(data), registry: registry)
        let outcome = SettingsBackupApplier(registry: registry, journal: journal)
            .apply(preview: preview, selectedGroups: Set(SettingsBackupGroup.allCases))
        return (preview, outcome)
    }

    private func status(_ preview: RestorePreview) -> RestoreItemStatus? {
        preview.groups.first { $0.group == .letterboxd }?.items.first?.status
    }

    private func configured(_ defaults: UserDefaults, _ scope: LetterboxdScope,
                            members: [String], own: String? = nil, clock: Date = Date(timeIntervalSince1970: 1_000)) -> LetterboxdSocialStore {
        let store = LetterboxdSocialStore(defaults: defaults, scope: scope, now: { clock })
        store.update { $0.enabled = true }
        for name in members { XCTAssertNil(store.add(name)) }
        if let own { XCTAssertNil(store.setOwnUsername(own)) }
        return store
    }

    // MARK: Settings backup

    func testRestoresToSameProfileOnAnotherInstallationAndSurvivesRestart() throws {
        let source = configured(try defaults(), phoneA, members: ["critic_one", "critic_two"], own: "me_here")
        let file = try export(source)
        let text = String(decoding: file, as: UTF8.self)
        for local in ["device-a-account", "entry-lan", "profile-1", "silo-server"] {
            XCTAssertFalse(text.contains(local), "no raw identifiers: \(local)")
        }
        XCTAssertFalse(text.contains("activity") || text.contains("ltrbxd"), "no cached activity or images")

        let newDefaults = try defaults()
        let target = LetterboxdSocialStore(defaults: newDefaults, scope: phoneB)
        let (preview, outcome) = try restore(file, into: target)
        XCTAssertEqual(status(preview), .willChange)
        guard case .applied = outcome else { return XCTFail("\(outcome)") }
        XCTAssertEqual(target.members, ["critic_one", "critic_two", "me_here"])
        XCTAssertTrue(target.settings.enabled)
        let relaunched = LetterboxdSocialStore(defaults: newDefaults, scope: phoneB)
        XCTAssertEqual(relaunched.settings, target.settings, "restored choices persist")
    }

    func testNeverRestoresIntoAnotherProfile() throws {
        let file = try export(configured(try defaults(), phoneA, members: ["critic_one"]))
        let target = LetterboxdSocialStore(defaults: try defaults(), scope: sibling)
        let (preview, outcome) = try restore(file, into: target)
        guard case .unsupported(let reason)? = status(preview) else { return XCTFail("\(String(describing: status(preview)))") }
        XCTAssertTrue(reason.contains("different profile"))
        XCTAssertEqual(outcome, .nothingToApply)
        XCTAssertEqual(target.settings, .init())

        let signedOut = LetterboxdSocialStore(defaults: try defaults(), scope: .unavailable)
        let (blocked, _) = try restore(file, into: signedOut)
        guard case .unsupported? = status(blocked) else { return XCTFail("no profile open") }
    }

    func testMergesDuplicatesWithinMemberLimit() throws {
        let names = (0..<20).map { "backup_\($0)" }
        let file = try export(configured(try defaults(), phoneA, members: names + ["shared_one"],
                                         clock: Date(timeIntervalSince1970: 2_000)))
        let target = configured(try defaults(), phoneB, members: ["shared_one", "local_a", "local_b", "local_c"],
                                own: "me_here", clock: Date(timeIntervalSince1970: 1_000))
        _ = try restore(file, into: target)
        XCTAssertEqual(Set(target.members).count, target.members.count)
        XCTAssertEqual(target.members.count, LetterboxdFeed.memberLimit)
        XCTAssertTrue(Set(["shared_one", "local_a", "local_b", "local_c", "me_here"]).isSubset(of: target.members),
                      "members already here keep their place")
        XCTAssertNotNil(target.add("one_more"), "the 24-member limit still holds")
    }

    func testKeepsChoicesChangedAfterTheBackup() throws {
        let file = try export(configured(try defaults(), phoneA, members: ["old_pick"],
                                         clock: Date(timeIntervalSince1970: 1_000)))
        let target = configured(try defaults(), phoneB, members: ["new_pick"], clock: Date(timeIntervalSince1970: 5_000))
        target.update { $0.enabled = false }
        let before = target.settings
        let (preview, outcome) = try restore(file, into: target)
        XCTAssertEqual(status(preview), .unchanged)
        XCTAssertEqual(outcome, .nothingToApply)
        XCTAssertEqual(target.settings, before)
    }

    func testExplicitlyClearedSettingsSurviveOlderAndUndatedBackups() throws {
        let date = Date(timeIntervalSince1970: 5_000)
        let storage = try defaults()
        let target = configured(storage, phoneB, members: ["new_pick"], clock: date)
        target.update {
            $0.enabled = false
            $0.members = []
            $0.ownUsername = nil
        }
        let cleared = target.settings
        XCTAssertEqual(cleared.modified, date)
        let older = try export(configured(try defaults(), phoneA, members: ["old_pick"],
                                          clock: Date(timeIntervalSince1970: 1_000)))
        let (_, outcome) = try restore(older, into: target)
        XCTAssertEqual(outcome, .nothingToApply)
        XCTAssertEqual(target.settings, cleared)
        XCTAssertEqual(LetterboxdBackup.merge(local: cleared, incoming: .init(enabled: true, members: ["old_pick"])), cleared)
        XCTAssertEqual(LetterboxdBackup.exportAll(from: storage).map(\.settings), [cleared])
    }

    func testFailedRestoreRollsBackAndUndoReverts() throws {
        let file = try export(configured(try defaults(), phoneA, members: ["critic_one"],
                                         clock: Date(timeIntervalSince1970: 3_000)), extra: true)
        let target = configured(try defaults(), phoneB, members: ["mine"], clock: Date(timeIntervalSince1970: 1_000))
        let before = target.settings
        let (_, failed) = try restore(file, into: target, failing: true)
        guard case .failed(_, _, let rollback) = failed else { return XCTFail("\(failed)") }
        XCTAssertTrue(rollback.isComplete)
        XCTAssertEqual(target.settings, before, "rolled back")

        let journal = Journal()
        _ = try restore(file, into: target, journal: journal)
        XCTAssertEqual(target.members, ["critic_one", "mine"])
        let report = SettingsBackupApplier(registry: registry(target), journal: journal).undo()
        XCTAssertEqual(report.reverted, [LetterboxdBackup.settingID])
        XCTAssertEqual(target.settings, before)
    }

    func testOlderFilesAndOlderSavedSettings() throws {
        let navigationOnly = try SettingsBackupCodec.makeDocument(
            groups: ["navigation": ["navigation.showAudiobooks": .bool(true)]],
            schemaVersion: 1, minReaderVersion: 1, app: app, now: Date())
        let target = configured(try defaults(), phoneB, members: ["mine"])
        let before = target.settings
        let (preview, _) = try restore(navigationOnly, into: target)
        XCTAssertNil(preview.groups.first { $0.group == .letterboxd })
        XCTAssertEqual(target.settings, before)

        let old = try JSONDecoder().decode(LetterboxdSettings.self,
                                           from: Data(#"{"enabled":true,"members":["a_b"]}"#.utf8))
        XCTAssertNil(old.modified)
        XCTAssertEqual(LetterboxdBackup.merge(local: old, incoming: .init(enabled: false, members: ["c_d"])).members,
                       ["a_b", "c_d"])
        XCTAssertNil(LetterboxdBackup.decode(.record(["enabled": .bool(true), "members": .array([.string("../x")]),
                                                      "owners": .array([.string(String(repeating: "a", count: 64))])])))
    }

    // MARK: Complete migration entries

    func testMigrationCarriesEveryProfileAndRemapsOnSignIn() throws {
        let old = try defaults()
        _ = configured(old, phoneA, members: ["critic_one"], own: "me_here")
        let otherProfile = LetterboxdScope(serverID: "entry-lan", accountID: "device-a-account",
                                           profileID: "profile-2", verifiedServerID: nil)
        _ = configured(old, otherProfile, members: ["kid_pick"])
        let entries = LetterboxdBackup.exportAll(from: old, verifiedServerID: { $0 == "entry-lan" ? "silo-server" : nil })
        XCTAssertEqual(entries.count, 2)
        let encoded = try JSONEncoder().encode(entries)
        XCTAssertNil(String(data: encoded, encoding: .utf8)?.range(of: "device-a-account"), "no device account IDs")

        let new = try defaults()
        LetterboxdBackup.stage(entries, into: new)
        LetterboxdBackup.stage(entries, into: new)
        XCTAssertEqual(LetterboxdBackup.pending(new).count, 2, "staging twice changes nothing")

        // Before sign-in nothing is adopted; the sibling profile only takes its own.
        XCTAssertEqual(LetterboxdSocialStore(defaults: new, scope: .unavailable).settings, .init())
        let mine = LetterboxdSocialStore(defaults: new, scope: phoneB)
        XCTAssertEqual(mine.members, ["critic_one", "me_here"])
        let kid = LetterboxdSocialStore(defaults: new, scope: sibling)
        XCTAssertEqual(kid.members, ["kid_pick"], "the second profile is matched by server and profile ID")
        XCTAssertTrue(LetterboxdBackup.pending(new).isEmpty)
        XCTAssertEqual(LetterboxdSocialStore(defaults: new, scope: phoneB).members, ["critic_one", "me_here"])

        // A later migration from the same file merges without duplicates.
        mine.update { $0.members.append("added_later") }
        LetterboxdBackup.stage(entries, into: new)
        mine.selectScope(.unavailable)
        mine.selectScope(phoneB)
        XCTAssertEqual(mine.members, ["added_later", "critic_one", "me_here"])
    }

    func testMigrationEntriesAreSanitized() throws {
        let owner = LetterboxdBackup.owners(servers: ["silo-server"], profile: "profile-1")
        let crafted = LetterboxdBackupEntry(owners: owner + ["not-a-fingerprint"], settings: .init(
            enabled: true, members: (0..<40).map { "name_\($0)" } + ["Name_1", "bad/../name"], ownUsername: "Me_Here"))
        let new = try defaults()
        LetterboxdBackup.stage([crafted, .init(owners: ["x"], settings: .init(enabled: true))], into: new)
        XCTAssertEqual(LetterboxdBackup.pending(new).count, 1)
        let store = LetterboxdSocialStore(defaults: new, scope: phoneB)
        XCTAssertEqual(store.members.count, LetterboxdFeed.memberLimit)
        XCTAssertEqual(store.settings.ownUsername, "me_here")
        XCTAssertFalse(store.members.contains { $0.contains("/") })
    }
}
#endif
