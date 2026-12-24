#if os(iOS) || KYRO_CHANNEL_HOST_TESTS
import Foundation
import SQLite3

/// Disk-backed provider catalog foundation. A generation is invisible until `promote` verifies
/// its contiguous ordinals and atomically switches `channel_active`. Callers fetch bounded pages
/// or individual IDs; no query returns an entire catalog of `LiveTVChannel` values.
actor LiveTVChannelCatalogStore {
    struct EPGAssociationValues: Sendable {
        let guideIDs: [String?]
        let names: [String]
    }

    struct ProgramAssociation: Sendable {
        let id: String
        let guideID: String?
        let name: String
        let ordinal: Int
    }
    enum StoreError: Error { case storage, invalidGeneration, invalidIdentity }
    struct CategorySummary: Sendable, Equatable {
        let name: String
        let channelCount: Int
        let favoriteCount: Int
        let artworkChannel: LiveTVChannel?
    }
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    private var database: OpaquePointer?

    static func defaultDirectory() -> URL {
        (FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true))
            .appendingPathComponent("Silo/LiveTV/ChannelCatalog", isDirectory: true)
    }

    init(directory: URL? = nil) throws {
        let root = directory ?? Self.defaultDirectory()
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        #if os(iOS)
        // M3U stream addresses may embed provider credentials. Keep the last-known-good catalog
        // outside purgeable Caches, explicitly exclude it from backup, and protect the database,
        // WAL and SHM files until the device has been unlocked once after boot.
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        var protectedRoot = root
        try protectedRoot.setResourceValues(values)
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                                               ofItemAtPath: root.path)
        #endif
        guard sqlite3_open_v2(root.appendingPathComponent("channels.sqlite").path, &database,
                              SQLITE_OPEN_CREATE | SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else {
            throw StoreError.storage
        }
        let db = database
        func initialize(_ sql: String) throws {
            guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else { throw StoreError.storage }
        }
        try initialize("PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL; PRAGMA busy_timeout=5000;")
        try initialize("""
            CREATE TABLE IF NOT EXISTS channel_items (
              provider TEXT NOT NULL, generation TEXT NOT NULL, ordinal INTEGER NOT NULL,
              id TEXT NOT NULL, guide_id TEXT, name TEXT NOT NULL, category TEXT NOT NULL,
              stream_url TEXT NOT NULL, logo_url TEXT, stream_id INTEGER,
              PRIMARY KEY(provider,generation,id), UNIQUE(provider,generation,ordinal)
            );
            CREATE TABLE IF NOT EXISTS channel_active (
              provider TEXT PRIMARY KEY, generation TEXT NOT NULL, channel_count INTEGER NOT NULL
            );
            CREATE TABLE IF NOT EXISTS channel_archive (
              provider TEXT NOT NULL, generation TEXT NOT NULL, id TEXT NOT NULL,
              source TEXT NOT NULL, days INTEGER, mode TEXT, template TEXT,
              PRIMARY KEY(provider,generation,id)
            );
            CREATE TABLE IF NOT EXISTS channel_favorites (
              provider TEXT NOT NULL, id TEXT NOT NULL, PRIMARY KEY(provider,id)
            );
            CREATE TABLE IF NOT EXISTS channel_categories (
              provider TEXT NOT NULL, generation TEXT NOT NULL, ordinal INTEGER NOT NULL,
              name TEXT NOT NULL, PRIMARY KEY(provider,generation,ordinal)
            );
            CREATE INDEX IF NOT EXISTS channel_categories_name
              ON channel_categories(provider,generation,name);
            CREATE INDEX IF NOT EXISTS channel_order ON channel_items(provider,generation,ordinal);
            CREATE INDEX IF NOT EXISTS channel_category ON channel_items(provider,generation,category,ordinal);
            CREATE INDEX IF NOT EXISTS channel_guide ON channel_items(provider,generation,guide_id,ordinal);
            CREATE INDEX IF NOT EXISTS channel_guide_normalized
              ON channel_items(provider,generation,lower(trim(guide_id)),ordinal);
            CREATE VIRTUAL TABLE IF NOT EXISTS channel_search USING fts5(
              name, category, content='channel_items', content_rowid='rowid',
              tokenize='unicode61 remove_diacritics 2'
            );
            CREATE TRIGGER IF NOT EXISTS channel_fts_insert AFTER INSERT ON channel_items BEGIN
              INSERT INTO channel_search(rowid,name,category) VALUES(new.rowid,new.name,new.category);
            END;
            CREATE TRIGGER IF NOT EXISTS channel_fts_delete AFTER DELETE ON channel_items BEGIN
              INSERT INTO channel_search(channel_search,rowid,name,category)
                VALUES('delete',old.rowid,old.name,old.category);
            END;
            """)
        // Optional acceleration. A full disk or busy migration must not make an existing
        // catalog unreadable; the summary query works with the ordinary category index too.
        try? initialize("""
            CREATE INDEX IF NOT EXISTS channel_category_artwork
              ON channel_items(provider,generation,category,ordinal) WHERE logo_url IS NOT NULL;
            """)
        Self.hardenFiles(in: root)
    }

    /// Protection is set on the directory, and again on each SQLite file once it exists, so the
    /// database, WAL and SHM never rely on class inheritance alone.
    static func hardenFiles(in root: URL) {
        #if os(iOS)
        for name in ["channels.sqlite", "channels.sqlite-wal", "channels.sqlite-shm"] {
            var url = root.appendingPathComponent(name)
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            try? FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUntilFirstUserAuthentication],
                                                   ofItemAtPath: url.path)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? url.setResourceValues(values)
        }
        #endif
    }

    deinit { if let database { sqlite3_close(database) } }
    func close() { if let database { sqlite3_close(database) }; database = nil }

    private func execute(_ sql: String) throws {
        guard sqlite3_exec(database, sql, nil, nil, nil) == SQLITE_OK else { throw StoreError.storage }
    }
    private func prepare(_ sql: String) throws -> OpaquePointer {
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK, let statement else {
            throw StoreError.storage
        }
        return statement
    }
    private func bind(_ text: String?, _ index: Int32, _ statement: OpaquePointer) {
        if let text { sqlite3_bind_text(statement, index, text, -1, Self.transient) }
        else { sqlite3_bind_null(statement, index) }
    }

    /// The caller assigns contiguous source ordinals before batching. Parsers must deduplicate
    /// IDs first; ignored duplicates leave ordinal gaps and make promotion fail safely.
    func stage(_ channels: [LiveTVChannel], providerID: UUID, generation: String,
               startingOrdinal: Int) throws -> Int {
        guard !channels.isEmpty else { return 0 }
        try execute("BEGIN IMMEDIATE")
        do {
            let statement = try prepare("""
                INSERT OR IGNORE INTO channel_items
                  (provider,generation,ordinal,id,guide_id,name,category,stream_url,logo_url,stream_id)
                VALUES(?,?,?,?,?,?,?,?,?,?)
                """)
            defer { sqlite3_finalize(statement) }
            // Build 165: advertised archive capability, one row per archived channel only, written
            // in the same transaction so a generation never has channels without their archive.
            let archive = try prepare("""
                INSERT OR REPLACE INTO channel_archive(provider,generation,id,source,days,mode,template)
                VALUES(?,?,?,?,?,?,?)
                """)
            defer { sqlite3_finalize(archive) }
            var inserted = 0
            for (offset, channel) in channels.enumerated() {
                if offset.isMultiple(of: 256) { try Task.checkCancellation() }
                guard channel.id.hasPrefix(providerID.uuidString + ":"),
                      ["http", "https"].contains(channel.streamURL.scheme?.lowercased() ?? "") else {
                    throw StoreError.invalidIdentity
                }
                sqlite3_reset(statement)
                sqlite3_clear_bindings(statement)
                bind(providerID.uuidString, 1, statement)
                bind(generation, 2, statement)
                sqlite3_bind_int64(statement, 3, sqlite3_int64(startingOrdinal + offset))
                bind(channel.id, 4, statement)
                bind(channel.guideID, 5, statement)
                bind(channel.name, 6, statement)
                bind(channel.category, 7, statement)
                bind(channel.streamURL.absoluteString, 8, statement)
                bind(channel.logoURL?.absoluteString, 9, statement)
                if let streamID = channel.streamID { sqlite3_bind_int64(statement, 10, sqlite3_int64(streamID)) }
                else { sqlite3_bind_null(statement, 10) }
                guard sqlite3_step(statement) == SQLITE_DONE else { throw StoreError.storage }
                let changed = Int(sqlite3_changes(database))
                inserted += changed
                if changed > 0, let support = channel.archive {
                    sqlite3_reset(archive)
                    sqlite3_clear_bindings(archive)
                    bind(providerID.uuidString, 1, archive)
                    bind(generation, 2, archive)
                    bind(channel.id, 3, archive)
                    bind(support.source.rawValue, 4, archive)
                    if let days = support.days { sqlite3_bind_int64(archive, 5, sqlite3_int64(days)) }
                    else { sqlite3_bind_null(archive, 5) }
                    bind(support.m3uMode, 6, archive)
                    bind(support.m3uTemplate, 7, archive)
                    guard sqlite3_step(archive) == SQLITE_DONE else { throw StoreError.storage }
                }
            }
            try execute("COMMIT")
            return inserted
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    /// Stores the exact category order delivered by the provider for this staged generation.
    /// Empty names are ignored; duplicates keep their first delivered position. Older generations
    /// without rows fall back to first-channel appearance, so existing SQLite files stay valid.
    func setCategoryOrder(_ names: [String], providerID: UUID, generation: String) throws {
        try Task.checkCancellation()
        var seen = Set<String>()
        let ordered = names.filter { !$0.isEmpty && seen.insert($0).inserted }.prefix(10_000)
        try execute("BEGIN IMMEDIATE")
        do {
            let deletion = try prepare("DELETE FROM channel_categories WHERE provider=? AND generation=?")
            bind(providerID.uuidString, 1, deletion)
            bind(generation, 2, deletion)
            guard sqlite3_step(deletion) == SQLITE_DONE else {
                sqlite3_finalize(deletion)
                throw StoreError.storage
            }
            sqlite3_finalize(deletion)
            let insertion = try prepare("""
                INSERT OR IGNORE INTO channel_categories(provider,generation,ordinal,name)
                VALUES(?,?,?,?)
                """)
            defer { sqlite3_finalize(insertion) }
            for (ordinal, name) in ordered.enumerated() {
                if ordinal.isMultiple(of: 1_024) { try Task.checkCancellation() }
                sqlite3_reset(insertion)
                sqlite3_clear_bindings(insertion)
                bind(providerID.uuidString, 1, insertion)
                bind(generation, 2, insertion)
                sqlite3_bind_int64(insertion, 3, sqlite3_int64(ordinal))
                bind(name, 4, insertion)
                guard sqlite3_step(insertion) == SQLITE_DONE else { throw StoreError.storage }
            }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    /// Refuses incomplete or non-contiguous imports. Promotion never deletes the old generation
    /// in its transaction; the reader-visible switch stays short even at 100,000 rows.
    func promote(providerID: UUID, generation: String, expectedCount: Int) throws {
        try Task.checkCancellation()
        guard expectedCount > 0 else { throw StoreError.invalidGeneration }
        try execute("BEGIN IMMEDIATE")
        do {
            let check = try prepare("""
                SELECT COUNT(*),MIN(ordinal),MAX(ordinal) FROM channel_items
                WHERE provider=? AND generation=?
                """)
            bind(providerID.uuidString, 1, check)
            bind(generation, 2, check)
            let valid = sqlite3_step(check) == SQLITE_ROW
                && sqlite3_column_int64(check, 0) == expectedCount
                && sqlite3_column_int64(check, 1) == 0
                && sqlite3_column_int64(check, 2) == expectedCount - 1
            sqlite3_finalize(check)
            guard valid else { throw StoreError.invalidGeneration }
            let statement = try prepare("""
                INSERT INTO channel_active(provider,generation,channel_count) VALUES(?,?,?)
                ON CONFLICT(provider) DO UPDATE SET generation=excluded.generation,
                  channel_count=excluded.channel_count
                """)
            bind(providerID.uuidString, 1, statement)
            bind(generation, 2, statement)
            sqlite3_bind_int64(statement, 3, sqlite3_int64(expectedCount))
            let result = sqlite3_step(statement)
            sqlite3_finalize(statement)
            guard result == SQLITE_DONE else { throw StoreError.storage }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    func activeGeneration(providerID: UUID) -> String? {
        guard let statement = try? prepare("SELECT generation FROM channel_active WHERE provider=?") else { return nil }
        defer { sqlite3_finalize(statement) }
        bind(providerID.uuidString, 1, statement)
        guard sqlite3_step(statement) == SQLITE_ROW,
              let raw = sqlite3_column_text(statement, 0) else { return nil }
        return String(cString: raw)
    }

    /// Restores the generation that was active before a source changed during promotion. The old
    /// rows are intentionally retained until the caller performs its post-promotion validation.
    func restoreActiveGeneration(providerID: UUID, generation: String?) throws {
        try execute("BEGIN IMMEDIATE")
        do {
            if let generation {
                let count = try prepare("SELECT COUNT(*) FROM channel_items WHERE provider=? AND generation=?")
                bind(providerID.uuidString, 1, count)
                bind(generation, 2, count)
                guard sqlite3_step(count) == SQLITE_ROW else {
                    sqlite3_finalize(count)
                    throw StoreError.invalidGeneration
                }
                let channelCount = Int(sqlite3_column_int64(count, 0))
                sqlite3_finalize(count)
                guard channelCount > 0 else { throw StoreError.invalidGeneration }
                let statement = try prepare("""
                    INSERT INTO channel_active(provider,generation,channel_count) VALUES(?,?,?)
                    ON CONFLICT(provider) DO UPDATE SET generation=excluded.generation,
                      channel_count=excluded.channel_count
                    """)
                bind(providerID.uuidString, 1, statement)
                bind(generation, 2, statement)
                sqlite3_bind_int64(statement, 3, sqlite3_int64(channelCount))
                let result = sqlite3_step(statement)
                sqlite3_finalize(statement)
                guard result == SQLITE_DONE else { throw StoreError.storage }
            } else {
                let statement = try prepare("DELETE FROM channel_active WHERE provider=?")
                bind(providerID.uuidString, 1, statement)
                let result = sqlite3_step(statement)
                sqlite3_finalize(statement)
                guard result == SQLITE_DONE else { throw StoreError.storage }
            }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    func count(providerID: UUID) -> Int {
        guard let statement = try? prepare("SELECT channel_count FROM channel_active WHERE provider=?") else { return 0 }
        defer { sqlite3_finalize(statement) }
        bind(providerID.uuidString, 1, statement)
        return sqlite3_step(statement) == SQLITE_ROW ? Int(sqlite3_column_int64(statement, 0)) : 0
    }

    /// Count for the same indexed predicate as `page`. UI state can describe the complete
    /// result without materializing it, and pagination can stop after the final bounded page.
    func count(providerID: UUID, query: String, category: String?, favoritesOnly: Bool,
               hiddenCategories: Set<String> = []) -> Int {
        let search = Self.expression(query)
        if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, search == nil { return 0 }
        let favoriteJoin = favoritesOnly ? " JOIN channel_favorites f ON f.provider=i.provider AND f.id=i.id" : ""
        let categoryFilter = category == nil ? "" : " AND i.category=?"
        let searchFilter = search == nil ? "" : " AND i.rowid IN (SELECT rowid FROM channel_search WHERE channel_search MATCH ?)"
        guard let statement = try? prepare("""
            SELECT COUNT(*) FROM channel_items i JOIN channel_active a
              ON i.provider=a.provider AND i.generation=a.generation
            \(favoriteJoin)
            WHERE i.provider=?\(categoryFilter)\(searchFilter)\(LiveTVCategoryVisibility.sqlExclusion(hiddenCategories))
            """) else { return 0 }
        defer { sqlite3_finalize(statement) }
        bind(providerID.uuidString, 1, statement)
        var next: Int32 = 2
        if let category { bind(category, next, statement); next += 1 }
        if let search { bind(search, next, statement) }
        guard sqlite3_step(statement) == SQLITE_ROW else { return 0 }
        return Int(sqlite3_column_int64(statement, 0))
    }

    /// Transitional 40K offline bridge. All pages run in one actor turn, so promotion cannot
    /// splice two generations into one restore. A read transaction also pins a WAL snapshot
    /// against another store connection promoting and pruning. Do not use this for a future
    /// 100K UI catalog.
    func offlineCatalog(providerID: UUID, maximumChannels: Int) -> [LiveTVChannel]? {
        guard (try? execute("BEGIN")) != nil else { return nil }
        defer { try? execute("ROLLBACK") }
        let expected = count(providerID: providerID)
        guard expected > 0, expected <= maximumChannels else { return nil }
        var channels: [LiveTVChannel] = []
        channels.reserveCapacity(expected)
        var offset = 0
        while offset < expected {
            guard !Task.isCancelled else { return nil }
            let batch = page(providerID: providerID, offset: offset, limit: 200)
            guard !batch.isEmpty else { return nil }
            channels.append(contentsOf: batch)
            offset += batch.count
        }
        guard channels.count == expected, (try? execute("COMMIT")) != nil else { return nil }
        return channels
    }

    func setFavorite(_ favorite: Bool, channelID: String, providerID: UUID) throws {
        guard channelID.hasPrefix(providerID.uuidString + ":") else { throw StoreError.invalidIdentity }
        let statement = try prepare(favorite
            ? "INSERT OR IGNORE INTO channel_favorites(provider,id) VALUES(?,?)"
            : "DELETE FROM channel_favorites WHERE provider=? AND id=?")
        defer { sqlite3_finalize(statement) }
        bind(providerID.uuidString, 1, statement)
        bind(channelID, 2, statement)
        guard sqlite3_step(statement) == SQLITE_DONE else { throw StoreError.storage }
    }

    /// Reconciles the existing UserDefaults favorites source of truth with the indexed table.
    /// Cancellation rolls back the entire provider replacement; no partial favorite list leaks.
    func replaceFavorites(_ ids: Set<String>, providerID: UUID) throws {
        let prefix = providerID.uuidString + ":"
        guard ids.allSatisfy({ $0.hasPrefix(prefix) }) else { throw StoreError.invalidIdentity }
        try execute("BEGIN IMMEDIATE")
        do {
            let removal = try prepare("DELETE FROM channel_favorites WHERE provider=?")
            bind(providerID.uuidString, 1, removal)
            let removed = sqlite3_step(removal)
            sqlite3_finalize(removal)
            guard removed == SQLITE_DONE else { throw StoreError.storage }
            let insertion = try prepare("INSERT INTO channel_favorites(provider,id) VALUES(?,?)")
            defer { sqlite3_finalize(insertion) }
            for (index, id) in ids.enumerated() {
                if index.isMultiple(of: 256) { try Task.checkCancellation() }
                sqlite3_reset(insertion)
                sqlite3_clear_bindings(insertion)
                bind(providerID.uuidString, 1, insertion)
                bind(id, 2, insertion)
                guard sqlite3_step(insertion) == SQLITE_DONE else { throw StoreError.storage }
            }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }

    private static func expression(_ query: String) -> String? {
        let terms = query.unicodeScalars.split { !CharacterSet.alphanumerics.contains($0) }
            .map { String(String.UnicodeScalarView($0)) }
        guard !terms.isEmpty else { return nil }
        let bounded = Array(terms.prefix(8))
        // Prefix-expanding a ubiquitous token such as "Channel" traverses its entire posting
        // list even when a later token is selective. Only the trailing, in-progress token needs
        // prefix matching for typeahead; preceding words are exact terms.
        return bounded.enumerated().map { index, term in
            "\"\(term)\"" + (index == bounded.count - 1 ? "*" : "")
        }.joined(separator: " AND ")
    }

    /// Unfiltered pages seek directly to their ordinal; category/favorites pages use their
    /// respective indexes. A supplied `afterOrdinal` supports constant-memory keyset scrolling.
    func page(providerID: UUID, query: String = "", category: String? = nil,
              favoritesOnly: Bool = false, offset: Int = 0, afterOrdinal: Int? = nil,
              limit: Int = 100, archiveOnly: Bool = false, hiddenCategories: Set<String> = [],
              preferSelectiveSearch: Bool = false) -> [LiveTVChannel] {
        let search = Self.expression(query)
        if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, search == nil { return [] }
        let favoriteJoin = favoritesOnly ? " JOIN channel_favorites f ON f.provider=i.provider AND f.id=i.id" : ""
        let categoryFilter = category == nil ? "" : " AND i.category=?"
        let archiveFilter = archiveOnly ? """
             AND i.stream_id IS NOT NULL AND EXISTS (
                SELECT 1 FROM channel_archive r WHERE r.provider=i.provider
                  AND r.generation=i.generation AND r.id=i.id AND r.source='xtream'
             )
            """ : ""
        let ftsFirst = preferSelectiveSearch && search.map(hasSmallSearchPostingList) == true
        // CROSS JOIN fixes the loop order for rare Sports terms: get the matching FTS rowids
        // before fetching/sorting the active provider's rows. A broad term keeps the existing
        // ordinal walk so a 200-row page does not have to fetch and sort thousands of hits.
        let source = ftsFirst ? """
            channel_search CROSS JOIN channel_items i ON i.rowid=channel_search.rowid
              CROSS JOIN channel_active a ON i.provider=a.provider AND i.generation=a.generation
            """ : "channel_items i JOIN channel_active a ON i.provider=a.provider AND i.generation=a.generation"
        let searchFilter = search == nil ? "" : (ftsFirst ? " AND channel_search MATCH ?"
            : " AND i.rowid IN (SELECT rowid FROM channel_search WHERE channel_search MATCH ?)")
        let directOrdinal = category == nil && search == nil && !favoritesOnly && !archiveOnly && hiddenCategories.isEmpty
        let ordinalFilter = afterOrdinal == nil && directOrdinal
            ? " AND i.ordinal>=?" : (afterOrdinal == nil ? "" : " AND i.ordinal>?")
        guard let statement = try? prepare("""
            SELECT i.id,i.guide_id,i.name,i.category,i.stream_url,i.logo_url,i.stream_id
            FROM \(source)
            \(favoriteJoin)
            WHERE i.provider=?\(categoryFilter)\(searchFilter)\(ordinalFilter)\(archiveFilter)\(LiveTVCategoryVisibility.sqlExclusion(hiddenCategories))
            ORDER BY i.ordinal LIMIT ? OFFSET ?
            """) else { return [] }
        defer { sqlite3_finalize(statement) }
        bind(providerID.uuidString, 1, statement)
        var next: Int32 = 2
        if let category { bind(category, next, statement); next += 1 }
        if let search { bind(search, next, statement); next += 1 }
        if let afterOrdinal {
            sqlite3_bind_int64(statement, next, sqlite3_int64(afterOrdinal))
            next += 1
        } else if directOrdinal {
            sqlite3_bind_int64(statement, next, sqlite3_int64(max(0, offset)))
            next += 1
        }
        sqlite3_bind_int(statement, next, Int32(min(max(limit, 1), 200)))
        sqlite3_bind_int(statement, next + 1,
                         Int32(afterOrdinal == nil && !directOrdinal ? max(0, offset) : 0))
        var channels: [LiveTVChannel] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            func value(_ column: Int32) -> String? {
                sqlite3_column_text(statement, column).map { String(cString: $0) }
            }
            guard let id = value(0), let name = value(2), let category = value(3),
                  let rawURL = value(4), let streamURL = URL(string: rawURL) else { continue }
            channels.append(LiveTVChannel(id: id, guideID: value(1), name: name, streamURL: streamURL,
                                          logoURL: value(5).flatMap(URL.init(string:)), category: category,
                                          streamID: sqlite3_column_type(statement, 6) == SQLITE_NULL
                                              ? nil : Int(sqlite3_column_int64(statement, 6))))
        }
        return channels
    }

    private func hasSmallSearchPostingList(_ expression: String) -> Bool {
        // A bounded existence probe, not a cap on results. It counts globally (including
        // inactive/foreign generations), so false 'dense' classifications only cost time.
        guard let statement = try? prepare("SELECT rowid FROM channel_search WHERE channel_search MATCH ? LIMIT 1 OFFSET 1024")
        else { return false }
        defer { sqlite3_finalize(statement) }
        bind(expression, 1, statement)
        return sqlite3_step(statement) == SQLITE_DONE
    }

    /// Light rows for ranking a search: every match of `page`'s predicate, in catalog order, without
    /// stream or logo URLs. Nil for an unusable query; stops at `limit` (the caller then keeps
    /// catalog order).
    struct SearchCandidate: Sendable {
        let id: String
        let guideID: String?
        let name: String
        let category: String
        let ordinal: Int
    }

    func searchCandidates(providerID: UUID, query: String, category: String? = nil,
                          favoritesOnly: Bool = false, limit: Int, hiddenCategories: Set<String> = []) -> [SearchCandidate]? {
        // The first SQLite step can evaluate a large FTS posting list before yielding a row.
        // Do not start that work for a search abandoned while waiting for this actor.
        guard !Task.isCancelled, let search = Self.expression(query) else { return nil }
        let favoriteJoin = favoritesOnly ? " JOIN channel_favorites f ON f.provider=i.provider AND f.id=i.id" : ""
        let categoryFilter = category == nil ? "" : " AND i.category=?"
        // As with Sports name pages, rare terms can read FTS rowids directly rather than
        // walking the active catalog. Dense terms keep the early-stop provider-order plan.
        let ftsFirst = hasSmallSearchPostingList(search)
        guard !Task.isCancelled else { return nil }
        let source = ftsFirst ? """
            channel_search CROSS JOIN channel_items i ON i.rowid=channel_search.rowid
              CROSS JOIN channel_active a ON i.provider=a.provider AND i.generation=a.generation
            """ : "channel_items i JOIN channel_active a ON i.provider=a.provider AND i.generation=a.generation"
        let searchFilter = ftsFirst ? "channel_search MATCH ?"
            : "i.rowid IN (SELECT rowid FROM channel_search WHERE channel_search MATCH ?)"
        guard let statement = try? prepare("""
            SELECT i.id,i.guide_id,i.name,i.category,i.ordinal
            FROM \(source)
            \(favoriteJoin)
            WHERE i.provider=?\(categoryFilter)\(LiveTVCategoryVisibility.sqlExclusion(hiddenCategories))
              AND \(searchFilter)
            ORDER BY i.ordinal LIMIT ?
            """) else { return nil }
        defer { sqlite3_finalize(statement) }
        bind(providerID.uuidString, 1, statement)
        var next: Int32 = 2
        if let category { bind(category, next, statement); next += 1 }
        bind(search, next, statement)
        sqlite3_bind_int(statement, next + 1, Int32(max(limit, 1)))
        var rows: [SearchCandidate] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            if rows.count.isMultiple(of: 1_024), Task.isCancelled { return nil }
            guard let id = sqlite3_column_text(statement, 0), let name = sqlite3_column_text(statement, 2),
                  let category = sqlite3_column_text(statement, 3) else { continue }
            rows.append(SearchCandidate(id: String(cString: id),
                                        guideID: sqlite3_column_text(statement, 1).map { String(cString: $0) },
                                        name: String(cString: name), category: String(cString: category),
                                        ordinal: Int(sqlite3_column_int64(statement, 4))))
        }
        return Task.isCancelled ? nil : rows
    }

    #if os(iOS)
    /// Radio's text-only projection of one active generation. No stream, logo,
    /// archive data or schema changes. Count and generation are kept by Live TV.
    func radioSearchRows(providerID: UUID) -> [SearchCandidate]? {
        guard let statement = try? prepare("""
            SELECT i.id,i.guide_id,i.name,i.category,i.ordinal
            FROM channel_items i JOIN channel_active a
              ON i.provider=a.provider AND i.generation=a.generation
            WHERE i.provider=? ORDER BY i.ordinal
            """) else { return nil }
        defer { sqlite3_finalize(statement) }
        bind(providerID.uuidString, 1, statement)
        var rows: [SearchCandidate] = []
        while true {
            if rows.count.isMultiple(of: 128), Task.isCancelled { return nil }
            let step = sqlite3_step(statement)
            if step == SQLITE_DONE { return rows }
            guard step == SQLITE_ROW, let id = sqlite3_column_text(statement, 0),
                  let name = sqlite3_column_text(statement, 2),
                  let category = sqlite3_column_text(statement, 3) else { return nil }
            rows.append(.init(id: String(cString: id), guideID: sqlite3_column_text(statement, 1).map { String(cString: $0) },
                              name: String(cString: name), category: String(cString: category),
                              ordinal: Int(sqlite3_column_int64(statement, 4))))
        }
    }
    #endif

    func channel(providerID: UUID, id: String, hiddenCategories: Set<String> = []) -> LiveTVChannel? {
        guard id.hasPrefix(providerID.uuidString + ":") else { return nil }
        guard let statement = try? prepare("""
            SELECT i.guide_id,i.name,i.category,i.stream_url,i.logo_url,i.stream_id
            FROM channel_items i JOIN channel_active a
              ON i.provider=a.provider AND i.generation=a.generation
            WHERE i.provider=? AND i.id=?\(LiveTVCategoryVisibility.sqlExclusion(hiddenCategories)) LIMIT 1
            """) else { return nil }
        defer { sqlite3_finalize(statement) }
        bind(providerID.uuidString, 1, statement)
        bind(id, 2, statement)
        guard sqlite3_step(statement) == SQLITE_ROW else { return nil }
        func value(_ column: Int32) -> String? {
            sqlite3_column_text(statement, column).map { String(cString: $0) }
        }
        guard let name = value(1), let category = value(2),
              let rawURL = value(3), let streamURL = URL(string: rawURL) else { return nil }
        return LiveTVChannel(id: id, guideID: value(0), name: name, streamURL: streamURL,
                             logoURL: value(4).flatMap(URL.init(string:)), category: category,
                             streamID: sqlite3_column_type(statement, 5) == SQLITE_NULL
                                 ? nil : Int(sqlite3_column_int64(statement, 5)))
    }

    func contains(providerID: UUID, id: String) -> Bool {
        guard id.hasPrefix(providerID.uuidString + ":"), let statement = try? prepare("""
            SELECT 1 FROM channel_items i JOIN channel_active a
              ON i.provider=a.provider AND i.generation=a.generation
            WHERE i.provider=? AND i.id=? LIMIT 1
            """) else { return false }
        defer { sqlite3_finalize(statement) }
        bind(providerID.uuidString, 1, statement)
        bind(id, 2, statement)
        return sqlite3_step(statement) == SQLITE_ROW
    }

    /// Resolves a small identity set without scanning or materializing the catalog. Results retain
    /// caller order, which preserves recently-watched ordering; missing or stale IDs are omitted.
    func channels(providerID: UUID, ids: [String], limit: Int = 200,
                  hiddenCategories: Set<String> = []) -> [LiveTVChannel] {
        let bounded = Array(ids.prefix(min(max(limit, 1), 200)))
        guard !bounded.isEmpty else { return [] }
        var resolved: [String: LiveTVChannel] = [:]
        resolved.reserveCapacity(bounded.count)
        for id in bounded {
            if let channel = channel(providerID: providerID, id: id, hiddenCategories: hiddenCategories) { resolved[id] = channel }
        }
        return bounded.compactMap { resolved[$0] }
    }

    /// Compact guide association snapshot built directly from SQLite rows. This avoids retaining
    /// stream URLs, artwork URLs, categories, IDs, or full channel values merely to filter XMLTV.
    func epgAssociationValues(providerID: UUID) -> EPGAssociationValues? {
        guard let statement = try? prepare("""
            SELECT i.guide_id,i.name FROM channel_items i JOIN channel_active a
              ON i.provider=a.provider AND i.generation=a.generation
            WHERE i.provider=? ORDER BY i.ordinal
            """) else { return nil }
        defer { sqlite3_finalize(statement) }
        bind(providerID.uuidString, 1, statement)
        var guideIDs: [String?] = []
        var names: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guideIDs.append(sqlite3_column_text(statement, 0).map { String(cString: $0) })
            guard let raw = sqlite3_column_text(statement, 1) else { continue }
            names.append(String(cString: raw))
        }
        return names.isEmpty ? nil : EPGAssociationValues(guideIDs: guideIDs, names: names)
    }

    func programAssociations(providerID: UUID, hiddenCategories: Set<String> = []) -> [ProgramAssociation] {
        guard let statement = try? prepare("""
            SELECT i.id,i.guide_id,i.name,i.ordinal FROM channel_items i JOIN channel_active a
              ON i.provider=a.provider AND i.generation=a.generation
            WHERE i.provider=?\(LiveTVCategoryVisibility.sqlExclusion(hiddenCategories)) ORDER BY i.ordinal
            """) else { return [] }
        defer { sqlite3_finalize(statement) }
        bind(providerID.uuidString, 1, statement)
        var result: [ProgramAssociation] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let rawID = sqlite3_column_text(statement, 0),
                  let rawName = sqlite3_column_text(statement, 2) else { continue }
            result.append(.init(id: String(cString: rawID),
                                guideID: sqlite3_column_text(statement, 1).map { String(cString: $0) },
                                name: String(cString: rawName),
                                ordinal: Int(sqlite3_column_int64(statement, 3))))
        }
        return result
    }

    /// Offset of a stable channel anchor in the same predicate/order used by `page`.
    func offset(providerID: UUID, channelID: String, query: String = "", category: String? = nil,
                favoritesOnly: Bool = false, hiddenCategories: Set<String> = []) -> Int? {
        guard channelID.hasPrefix(providerID.uuidString + ":") else { return nil }
        let search = Self.expression(query)
        if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, search == nil { return nil }
        let favoriteJoin = favoritesOnly ? " JOIN channel_favorites f ON f.provider=i.provider AND f.id=i.id" : ""
        let categoryFilter = category == nil ? "" : " AND i.category=?"
        let searchFilter = search == nil ? "" : " AND i.rowid IN (SELECT rowid FROM channel_search WHERE channel_search MATCH ?)"
        guard let target = try? prepare("""
            SELECT i.ordinal FROM channel_items i JOIN channel_active a
              ON i.provider=a.provider AND i.generation=a.generation
            \(favoriteJoin)
            WHERE i.provider=? AND i.id=?\(categoryFilter)\(searchFilter)\(LiveTVCategoryVisibility.sqlExclusion(hiddenCategories)) LIMIT 1
            """) else { return nil }
        bind(providerID.uuidString, 1, target)
        bind(channelID, 2, target)
        var next: Int32 = 3
        if let category { bind(category, next, target); next += 1 }
        if let search { bind(search, next, target) }
        guard sqlite3_step(target) == SQLITE_ROW else { sqlite3_finalize(target); return nil }
        let ordinal = Int(sqlite3_column_int64(target, 0))
        sqlite3_finalize(target)

        guard let count = try? prepare("""
            SELECT COUNT(*) FROM channel_items i JOIN channel_active a
              ON i.provider=a.provider AND i.generation=a.generation
            \(favoriteJoin)
            WHERE i.provider=? AND i.ordinal<?\(categoryFilter)\(searchFilter)\(LiveTVCategoryVisibility.sqlExclusion(hiddenCategories))
            """) else { return nil }
        defer { sqlite3_finalize(count) }
        bind(providerID.uuidString, 1, count)
        sqlite3_bind_int64(count, 2, sqlite3_int64(ordinal))
        next = 3
        if let category { bind(category, next, count); next += 1 }
        if let search { bind(search, next, count) }
        return sqlite3_step(count) == SQLITE_ROW ? Int(sqlite3_column_int64(count, 0)) : nil
    }

    /// A guide ID may legitimately map to several provider channels. Keep the lookup bounded
    /// and provider/generation-scoped rather than building a process-wide EPG association map.
    func channelIDs(providerID: UUID, guideID: String, limit: Int = 200) -> [String] {
        guard let statement = try? prepare("""
            SELECT i.id FROM channel_items i JOIN channel_active a
              ON i.provider=a.provider AND i.generation=a.generation
            WHERE i.provider=? AND i.guide_id=? ORDER BY i.ordinal LIMIT ?
            """) else { return [] }
        defer { sqlite3_finalize(statement) }
        bind(providerID.uuidString, 1, statement)
        bind(guideID, 2, statement)
        sqlite3_bind_int(statement, 3, Int32(min(max(limit, 1), 200)))
        var ids: [String] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            if let raw = sqlite3_column_text(statement, 0) { ids.append(String(cString: raw)) }
        }
        return ids
    }

    /// Channels whose normalized guide ID (trimmed, lower-cased: `EPGChannelKey.guideID`) is in
    /// `keys`. Bounded by `limit`; used by Sports matching to retrieve the channels airing an event
    /// that the guide names, which channel-name search cannot find (a game on a generic "ESPN").
    func channels(providerID: UUID, guideKeys: [String], limit: Int = 400,
                  hiddenCategories: Set<String> = []) -> [LiveTVChannel] {
        let keys = Array(Set(guideKeys)).prefix(500)
        guard !keys.isEmpty else { return [] }
        var result: [LiveTVChannel] = []
        let bound = min(max(limit, 1), 1_000)
        var start = keys.startIndex
        while start < keys.endIndex, result.count < bound {
            let end = keys.index(start, offsetBy: 100, limitedBy: keys.endIndex) ?? keys.endIndex
            let chunk = Array(keys[start..<end])
            start = end
            let marks = Array(repeating: "?", count: chunk.count).joined(separator: ",")
            // ORDER BY ... LIMIT otherwise favors the ordinal scan even when almost none of
            // the active catalog matches. Seek on the same normalized expression, then sort
            // the matching rows; keep provider order and the existing chunk and result limits.
            guard let statement = try? prepare("""
                SELECT i.id,i.guide_id,i.name,i.category,i.stream_url,i.logo_url,i.stream_id
                FROM channel_items i INDEXED BY channel_guide_normalized JOIN channel_active a
                  ON i.provider=a.provider AND i.generation=a.generation
                WHERE i.provider=? AND lower(trim(i.guide_id)) IN (\(marks))\(LiveTVCategoryVisibility.sqlExclusion(hiddenCategories))
                ORDER BY i.ordinal LIMIT ?
                """) else { continue }
            defer { sqlite3_finalize(statement) }
            bind(providerID.uuidString, 1, statement)
            for (offset, key) in chunk.enumerated() { bind(key, Int32(offset + 2), statement) }
            sqlite3_bind_int(statement, Int32(chunk.count + 2), Int32(bound - result.count))
            while sqlite3_step(statement) == SQLITE_ROW {
                func value(_ column: Int32) -> String? {
                    sqlite3_column_text(statement, column).map { String(cString: $0) }
                }
                guard let id = value(0), let name = value(2), let category = value(3),
                      let rawURL = value(4), let streamURL = URL(string: rawURL) else { continue }
                result.append(LiveTVChannel(id: id, guideID: value(1), name: name, streamURL: streamURL,
                                            logoURL: value(5).flatMap(URL.init(string:)), category: category,
                                            streamID: sqlite3_column_type(statement, 6) == SQLITE_NULL
                                                ? nil : Int(sqlite3_column_int64(statement, 6))))
            }
        }
        return result
    }

    func categories(providerID: UUID) -> [(name: String, count: Int)] {
        guard let statement = try? prepare("""
            WITH active AS (SELECT generation FROM channel_active WHERE provider=?1),
            ordered AS (
              SELECT name, ordinal FROM channel_categories
              WHERE provider=?1 AND generation=(SELECT generation FROM active)
            ),
            grouped AS (
              SELECT category AS name, COUNT(*) AS channel_count, MIN(ordinal) AS first_ordinal
              FROM channel_items
              WHERE provider=?1 AND generation=(SELECT generation FROM active)
              GROUP BY category
            )
            SELECT g.name, g.channel_count
            FROM grouped g
            LEFT JOIN ordered o ON o.name=g.name
            ORDER BY CASE WHEN o.ordinal IS NULL THEN 1 ELSE 0 END,
                     o.ordinal, g.first_ordinal, g.name
            """) else { return [] }
        defer { sqlite3_finalize(statement) }
        bind(providerID.uuidString, 1, statement)
        var result: [(String, Int)] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            if let raw = sqlite3_column_text(statement, 0) {
                result.append((String(cString: raw), Int(sqlite3_column_int64(statement, 1))))
            }
        }
        return result
    }

    /// One bounded row per category, including the first logo in provider order and favorite
    /// counts. The Categories screen never needs to scan the channel catalog in Swift.
    func categorySummaries(providerID: UUID) -> [CategorySummary] {
        readCategorySummaries(providerID: providerID, sql: Self.categorySummarySQL)
    }

    // Keep the full-catalog group on the covering category index. Count favorites starting
    // from the much smaller favorites table, and resolve artwork in ordinal order only once
    // per category. All three use the same active generation in the same SQLite statement.
    static let categorySummarySQL = """
        WITH active AS (SELECT generation FROM channel_active WHERE provider=?1),
        ordered AS (
          SELECT name, ordinal FROM channel_categories
          WHERE provider=?1 AND generation=(SELECT generation FROM active)
        ),
        grouped AS (
          SELECT category,COUNT(*) AS channel_count,MIN(ordinal) AS first_ordinal
          FROM channel_items WHERE provider=?1 AND generation=(SELECT generation FROM active)
          GROUP BY category
        ), favorites AS (
          SELECT i.category,COUNT(*) AS favorite_count
          FROM channel_favorites f CROSS JOIN channel_items i ON i.provider=f.provider AND i.id=f.id
          WHERE f.provider=?1 AND i.generation=(SELECT generation FROM active)
          GROUP BY i.category
        )
        SELECT g.category,g.channel_count,COALESCE(f.favorite_count,0),
               i.id,i.guide_id,i.name,i.stream_url,i.logo_url,i.stream_id
        FROM grouped g
        LEFT JOIN ordered o ON o.name=g.category
        LEFT JOIN favorites f ON f.category=g.category
        LEFT JOIN channel_items i ON i.provider=?1 AND i.generation=(SELECT generation FROM active)
          AND i.ordinal=(SELECT logo.ordinal FROM channel_items logo WHERE logo.provider=?1
            AND logo.generation=(SELECT generation FROM active) AND logo.category=g.category
            AND logo.logo_url IS NOT NULL ORDER BY logo.ordinal LIMIT 1)
        ORDER BY CASE WHEN o.ordinal IS NULL THEN 1 ELSE 0 END,
                 o.ordinal, g.first_ordinal, g.category
        """

    #if KYRO_SPORTS_SQLITE_CATEGORY_TESTS
    func legacyCategorySummaries(providerID: UUID) -> [CategorySummary] {
        readCategorySummaries(providerID: providerID, sql: Self.legacyCategorySummarySQL)
    }

    static let legacyCategorySummarySQL = """
            WITH grouped AS (
              SELECT i.category AS category, COUNT(*) AS channel_count,
                     SUM(CASE WHEN f.id IS NULL THEN 0 ELSE 1 END) AS favorite_count,
                     MIN(i.ordinal) AS first_ordinal,
                     MIN(CASE WHEN i.logo_url IS NULL THEN NULL ELSE i.ordinal END) AS artwork_ordinal
              FROM channel_items i JOIN channel_active a
                ON i.provider=a.provider AND i.generation=a.generation
              LEFT JOIN channel_favorites f ON f.provider=i.provider AND f.id=i.id
              WHERE i.provider=?1 GROUP BY i.category
            )
            SELECT g.category,g.channel_count,g.favorite_count,
                   i.id,i.guide_id,i.name,i.stream_url,i.logo_url,i.stream_id
            FROM grouped g
            LEFT JOIN channel_items i ON i.provider=?1 AND i.generation=(
              SELECT generation FROM channel_active WHERE provider=?1
            ) AND i.ordinal=g.artwork_ordinal
            ORDER BY g.first_ordinal
            """
    #endif

    private func readCategorySummaries(providerID: UUID, sql: String) -> [CategorySummary] {
        guard let statement = try? prepare(sql) else { return [] }
        defer { sqlite3_finalize(statement) }
        bind(providerID.uuidString, 1, statement)
        var result: [CategorySummary] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            func value(_ column: Int32) -> String? {
                sqlite3_column_text(statement, column).map { String(cString: $0) }
            }
            guard let name = value(0) else { continue }
            var artwork: LiveTVChannel?
            if let id = value(3), let channelName = value(5), let rawURL = value(6),
               let streamURL = URL(string: rawURL) {
                artwork = LiveTVChannel(id: id, guideID: value(4), name: channelName,
                                        streamURL: streamURL, logoURL: value(7).flatMap(URL.init(string:)),
                                        category: name,
                                        streamID: sqlite3_column_type(statement, 8) == SQLITE_NULL
                                            ? nil : Int(sqlite3_column_int64(statement, 8)))
            }
            result.append(CategorySummary(name: name,
                                          channelCount: Int(sqlite3_column_int64(statement, 1)),
                                          favoriteCount: Int(sqlite3_column_int64(statement, 2)),
                                          artworkChannel: artwork))
        }
        return result
    }

    /// Build 166: channels whose name holds every word of `words` as a whole token, for the
    /// quality selector's version lookup. Exact tokens (no prefix expansion) on the name column
    /// only, bounded, in provider order; the caller applies the strict version rule.
    func channels(providerID: UUID, nameContainingAll words: [String], limit: Int = 120,
                  hiddenCategories: Set<String> = []) -> [LiveTVChannel] {
        let terms = words.joined(separator: " ").unicodeScalars
            .split { !CharacterSet.alphanumerics.contains($0) }
            .map { String(String.UnicodeScalarView($0)).replacingOccurrences(of: "\"", with: "") }
            .filter { !$0.isEmpty }
        guard !terms.isEmpty else { return [] }
        let match = terms.prefix(8).map { "name:\"\($0)\"" }.joined(separator: " AND ")
        guard let statement = try? prepare("""
            SELECT i.id,i.guide_id,i.name,i.category,i.stream_url,i.logo_url,i.stream_id
            FROM channel_items i JOIN channel_active a
              ON i.provider=a.provider AND i.generation=a.generation
            WHERE i.provider=? AND i.rowid IN (SELECT rowid FROM channel_search WHERE channel_search MATCH ?)\(LiveTVCategoryVisibility.sqlExclusion(hiddenCategories))
            ORDER BY i.ordinal LIMIT ?
            """) else { return [] }
        defer { sqlite3_finalize(statement) }
        bind(providerID.uuidString, 1, statement)
        bind(match, 2, statement)
        sqlite3_bind_int(statement, 3, Int32(min(max(limit, 1), 200)))
        var result: [LiveTVChannel] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            func value(_ column: Int32) -> String? {
                sqlite3_column_text(statement, column).map { String(cString: $0) }
            }
            guard let id = value(0), let name = value(2), let category = value(3),
                  let rawURL = value(4), let streamURL = URL(string: rawURL) else { continue }
            result.append(LiveTVChannel(id: id, guideID: value(1), name: name, streamURL: streamURL,
                                        logoURL: value(5).flatMap(URL.init(string:)), category: category,
                                        streamID: sqlite3_column_type(statement, 6) == SQLITE_NULL
                                            ? nil : Int(sqlite3_column_int64(statement, 6))))
        }
        return result
    }

    /// Guide badge projection: only local capability, never archive URLs, templates or programmes.
    /// Limit each statement to one catalog page of IDs, outside the guide's render path.
    func catchUpBadgeIDs(providerID: UUID, channelIDs: [String]) -> Set<String> {
        var result: Set<String> = []
        let provider = providerID.uuidString
        for start in stride(from: 0, to: channelIDs.count, by: 200) {
            guard !Task.isCancelled else { return [] }
            let page = channelIDs[start..<min(start + 200, channelIDs.count)]
            let slots = Array(repeating: "?", count: page.count).joined(separator: ",")
            guard let statement = try? prepare("""
                SELECT i.id FROM channel_items i
                JOIN channel_active a ON a.provider=i.provider AND a.generation=i.generation
                JOIN channel_archive r ON r.provider=i.provider AND r.generation=i.generation AND r.id=i.id
                WHERE i.provider=? AND i.stream_id IS NOT NULL AND r.source='xtream' AND i.id IN (\(slots))
                """) else { return [] }
            defer { sqlite3_finalize(statement) }
            bind(provider, 1, statement)
            for (index, id) in page.enumerated() { bind(id, Int32(index + 2), statement) }
            while sqlite3_step(statement) == SQLITE_ROW {
                if let id = sqlite3_column_text(statement, 0) { result.insert(String(cString: id)) }
            }
        }
        return result
    }

    /// Build 165: one channel's advertised archive in the active generation, or nil.
    func archiveSupport(providerID: UUID, channelID: String) -> LiveTVArchiveSupport? {
        guard channelID.hasPrefix(providerID.uuidString + ":"), let statement = try? prepare("""
            SELECT r.source,r.days,r.mode,r.template FROM channel_archive r JOIN channel_active a
              ON r.provider=a.provider AND r.generation=a.generation
            WHERE r.provider=? AND r.id=? LIMIT 1
            """) else { return nil }
        defer { sqlite3_finalize(statement) }
        bind(providerID.uuidString, 1, statement)
        bind(channelID, 2, statement)
        guard sqlite3_step(statement) == SQLITE_ROW,
              let raw = sqlite3_column_text(statement, 0),
              let source = LiveTVArchiveSource(rawValue: String(cString: raw)) else { return nil }
        let days = sqlite3_column_type(statement, 1) == SQLITE_NULL ? nil : Int(sqlite3_column_int64(statement, 1))
        return LiveTVArchiveSupport(
            source: source, days: days,
            m3uMode: sqlite3_column_text(statement, 2).map { String(cString: $0) },
            m3uTemplate: sqlite3_column_text(statement, 3).map { String(cString: $0) })
    }

    /// Build 165: counts of archived channels in the active generation, for diagnostics. Grouped
    /// in SQL, so it reads no channel rows.
    func archiveSummary(providerID: UUID) -> LiveTVArchiveSummary {
        var summary = LiveTVArchiveSummary()
        guard let statement = try? prepare("""
            SELECT r.source,COALESCE(r.days,0),COALESCE(r.mode,''),COUNT(*) FROM channel_archive r
            JOIN channel_active a ON r.provider=a.provider AND r.generation=a.generation
            WHERE r.provider=? GROUP BY 1,2,3
            """) else { return summary }
        defer { sqlite3_finalize(statement) }
        bind(providerID.uuidString, 1, statement)
        while sqlite3_step(statement) == SQLITE_ROW {
            let source = sqlite3_column_text(statement, 0).map { String(cString: $0) } ?? ""
            let days = Int(sqlite3_column_int64(statement, 1))
            let mode = sqlite3_column_text(statement, 2).map { String(cString: $0) } ?? ""
            let count = Int(sqlite3_column_int64(statement, 3))
            summary.channelCount += count
            if source == LiveTVArchiveSource.xtream.rawValue { summary.xtreamCount += count } else { summary.m3uCount += count }
            summary.byDays[days, default: 0] += count
            if !mode.isEmpty { summary.m3uModes[mode, default: 0] += count }
        }
        return summary
    }

    /// Removes only generations not referenced by `channel_active`, including crash orphans.
    /// Each transaction deletes at most 1,024 rows, then yields to reader requests.
    func pruneOrphans() async throws {
        var cursor: sqlite3_int64 = 0
        while true {
            try Task.checkCancellation()
            let selection = try prepare("""
                SELECT i.rowid FROM channel_items i WHERE i.rowid>? AND NOT EXISTS (
                  SELECT 1 FROM channel_active a WHERE a.provider=i.provider
                    AND a.generation=i.generation
                ) ORDER BY i.rowid LIMIT 1024
                """)
            sqlite3_bind_int64(selection, 1, cursor)
            var ids: [sqlite3_int64] = []
            var result = sqlite3_step(selection)
            while result == SQLITE_ROW {
                ids.append(sqlite3_column_int64(selection, 0))
                result = sqlite3_step(selection)
            }
            sqlite3_finalize(selection)
            guard result == SQLITE_DONE else { throw StoreError.storage }
            guard let last = ids.last else {
                try await pruneOrphanArchiveRows()
                try await pruneOrphanCategoryRows()
                return
            }
            cursor = last
            try execute("BEGIN IMMEDIATE")
            do {
                let deletion = try prepare("DELETE FROM channel_items WHERE rowid=?")
                defer { sqlite3_finalize(deletion) }
                for id in ids {
                    sqlite3_reset(deletion)
                    sqlite3_bind_int64(deletion, 1, id)
                    guard sqlite3_step(deletion) == SQLITE_DONE else { throw StoreError.storage }
                }
                try execute("COMMIT")
            } catch {
                try? execute("ROLLBACK")
                throw error
            }
            await Task.yield()
        }
    }

    /// Archive rows of inactive generations, 1,024 per transaction like the channel rows.
    private func pruneOrphanArchiveRows() async throws {
        while true {
            try Task.checkCancellation()
            try execute("""
                DELETE FROM channel_archive WHERE rowid IN (
                  SELECT r.rowid FROM channel_archive r WHERE NOT EXISTS (
                    SELECT 1 FROM channel_active a WHERE a.provider=r.provider AND a.generation=r.generation
                  ) LIMIT 1024)
                """)
            guard sqlite3_changes(database) == 1024 else { return }
            await Task.yield()
        }
    }

    /// Category-order rows of inactive generations, 1,024 per transaction.
    private func pruneOrphanCategoryRows() async throws {
        while true {
            try Task.checkCancellation()
            try execute("""
                DELETE FROM channel_categories WHERE rowid IN (
                  SELECT c.rowid FROM channel_categories c WHERE NOT EXISTS (
                    SELECT 1 FROM channel_active a WHERE a.provider=c.provider AND a.generation=c.generation
                  ) LIMIT 1024)
                """)
            guard sqlite3_changes(database) == 1024 else { return }
            await Task.yield()
        }
    }

    func remove(providerID: UUID) throws {
        try execute("BEGIN IMMEDIATE")
        do {
            for table in ["channel_active", "channel_favorites", "channel_categories", "channel_items", "channel_archive"] {
                let statement = try prepare("DELETE FROM \(table) WHERE provider=?")
                bind(providerID.uuidString, 1, statement)
                let result = sqlite3_step(statement)
                sqlite3_finalize(statement)
                guard result == SQLITE_DONE else { throw StoreError.storage }
            }
            try execute("COMMIT")
        } catch {
            try? execute("ROLLBACK")
            throw error
        }
    }
}
#endif
