#if KYRO_LIVETV_HOST_TESTS
import Foundation

/// Provider-category-order host checks: cold M3U/Xtream import, cached reload/restart, refresh and
/// rollback, multiple providers, search grouping order, and legacy USA-first versus user overrides.
@MainActor
enum KyroLiveTVCategoryOrderHostChecks {
    private static var count = 0

    private static func check(_ valid: Bool, _ message: String) {
        precondition(valid, message)
        count += 1
    }

    static func run() async throws {
        try await coldImportAndReload()
        try await refreshAndRollback()
        try await multipleProviders()
        customOverrides()
        print("Live TV category order: \(count) checks passed.")
    }

    private static func makeDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("KyroCategoryOrder-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func m3u(_ rows: [(category: String, name: String)]) -> Data {
        var lines = ["#EXTM3U"]
        for row in rows {
            lines.append("#EXTINF:-1 tvg-id=\"\(row.name)\" group-title=\"\(row.category)\",\(row.name)")
            lines.append("https://stream.example.test/\(row.name).ts")
        }
        return Data((lines.joined(separator: "\n") + "\n").utf8)
    }

    private static func coldImportAndReload() async throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let storeDirectory = directory.appendingPathComponent("store", isDirectory: true)
        let store = try LiveTVChannelCatalogStore(directory: storeDirectory)
        let provider = UUID()
        let playlist = m3u([
            ("Sports", "Sports One"),
            ("USA | News", "News One"),
            ("Sports", "Sports Two"),
            ("Movies", "Movie One"),
            ("USA | News", "News Two")
        ])
        let imported = try await LiveTVChannelCatalogImporter.stageM3U(
            data: playlist, providerID: provider, in: store, limit: 100)
        try await store.promote(providerID: provider, generation: imported.generation,
                                expectedCount: imported.channelCount)
        let expected = ["Sports", "USA | News", "Movies"]
        check(await store.categories(providerID: provider).map(\.name) == expected,
              "cold M3U import keeps first appearance order, not alphabetical or USA-first")
        let summaries = await store.categorySummaries(providerID: provider)
        check(summaries.map(\.name) == expected,
              "category summaries use the same delivered M3U order")
        let offline = await store.offlineCatalog(providerID: provider, maximumChannels: 100)
        check(offline?.map(\.name) == ["Sports One", "News One", "Sports Two", "Movie One", "News Two"],
              "source channel order is preserved alongside category order")
        await store.close()

        let reopened = try LiveTVChannelCatalogStore(directory: storeDirectory)
        check(await reopened.categories(providerID: provider).map(\.name) == expected,
              "a reopened cached SQLite catalog preserves provider category order")
        check(await reopened.categorySummaries(providerID: provider).map(\.name) == expected,
              "a reopened cached summary preserves provider category order")

        let snapshotDirectory = directory.appendingPathComponent("snapshot", isDirectory: true)
        let snapshots = LiveTVChannelSnapshotStore(directory: snapshotDirectory)
        let channels = await reopened.offlineCatalog(providerID: provider, maximumChannels: 100) ?? []
        await snapshots.save(providerID: provider, channels: channels)
        let cached = await snapshots.loadCatalog(providerID: provider)
        check(cached?.categories == expected,
              "cached snapshot reload keeps first appearance category order")
        check(cached?.channels.map(\.name) == channels.map(\.name),
              "cached snapshot reload keeps channel order")
        await reopened.close()

        // Xtream: category list order is authoritative even when stream order differs.
        let xtreamStore = try LiveTVChannelCatalogStore(directory: directory.appendingPathComponent("xtream"))
        let xtreamProvider = UUID()
        let streams = Data(#"""
        [
          {"stream_id":1,"name":"Sports One","category_id":"1","container_extension":"ts"},
          {"stream_id":2,"name":"News One","category_id":"2","container_extension":"ts"},
          {"stream_id":3,"name":"Movie One","category_id":"3","container_extension":"ts"}
        ]
        """#.utf8)
        let xtream = try await LiveTVChannelCatalogImporter.stageXtream(
            data: streams, providerID: xtreamProvider, in: xtreamStore,
            server: "https://panel.example.test", username: "user", password: "pass",
            outputFormats: ["ts"], categories: ["1": "Sports", "2": "News", "3": "Movies"],
            categoryOrder: ["News", "Sports", "Movies"], limit: 100)
        try await xtreamStore.promote(providerID: xtreamProvider, generation: xtream.generation,
                                      expectedCount: xtream.channelCount)
        check(await xtreamStore.categories(providerID: xtreamProvider).map(\.name) == ["News", "Sports", "Movies"],
              "Xtream keeps the provider category-list order, not stream order")
        check(await xtreamStore.categorySummaries(providerID: xtreamProvider).map(\.name) == ["News", "Sports", "Movies"],
              "Xtream summary uses the provider category-list order")
        check(await xtreamStore.offlineCatalog(providerID: xtreamProvider, maximumChannels: 100)?.map(\.name)
                == ["Sports One", "News One", "Movie One"],
              "Xtream stream order is left untouched")

        // Search grouping keeps the order it received instead of sorting keys alphabetically.
        let searchChannels = channels
        let search = LiveTVChannelSearchModel()
        search.update(channels: searchChannels, query: "", category: nil, favoritesOnly: false,
                      favoriteIDs: [], debounce: .zero)
        await search.waitForCurrentSearch()
        check(search.orderedCategories == expected,
              "search groups preserve provider category order")
        await xtreamStore.close()
    }

    private static func refreshAndRollback() async throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try LiveTVChannelCatalogStore(directory: directory)
        let provider = UUID()
        let first = try await LiveTVChannelCatalogImporter.stageM3U(
            data: m3u([("Sports", "Sports A"), ("USA | News", "News A"), ("Movies", "Movie A")]),
            providerID: provider, in: store, limit: 100)
        try await store.promote(providerID: provider, generation: first.generation,
                                expectedCount: first.channelCount)
        let second = try await LiveTVChannelCatalogImporter.stageM3U(
            data: m3u([("Movies", "Movie B"), ("Sports", "Sports B"), ("USA | News", "News B")]),
            providerID: provider, in: store, limit: 100)
        try await store.promote(providerID: provider, generation: second.generation,
                                expectedCount: second.channelCount)
        check(await store.categories(providerID: provider).map(\.name) == ["Movies", "Sports", "USA | News"],
              "refresh uses the new provider's delivered category order")
        try await store.restoreActiveGeneration(providerID: provider, generation: first.generation)
        check(await store.categories(providerID: provider).map(\.name) == ["Sports", "USA | News", "Movies"],
              "rollback restores the previous generation's category order")
        try await store.promote(providerID: provider, generation: second.generation,
                                expectedCount: second.channelCount)
        try await store.setCategoryOrder(["USA | News", "Movies", "Sports"],
                                         providerID: provider, generation: second.generation)
        check(await store.categories(providerID: provider).map(\.name) == ["USA | News", "Movies", "Sports"],
              "an explicit provider category list replaces a derived order")
        await store.close()
    }

    private static func multipleProviders() async throws {
        let directory = makeDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = try LiveTVChannelCatalogStore(directory: directory)
        let a = UUID()
        let b = UUID()
        let first = try await LiveTVChannelCatalogImporter.stageM3U(
            data: m3u([("Sports", "Sports A"), ("USA | News", "News A")]),
            providerID: a, in: store, limit: 100)
        try await store.promote(providerID: a, generation: first.generation, expectedCount: first.channelCount)
        let second = try await LiveTVChannelCatalogImporter.stageM3U(
            data: m3u([("Movies", "Movie B"), ("News B", "News Channel B"), ("Sports", "Sports B")]),
            providerID: b, in: store, limit: 100)
        try await store.promote(providerID: b, generation: second.generation, expectedCount: second.channelCount)
        check(await store.categories(providerID: a).map(\.name) == ["Sports", "USA | News"],
              "provider A keeps its own delivered category order")
        check(await store.categories(providerID: b).map(\.name) == ["Movies", "News B", "Sports"],
              "provider B keeps its own delivered category order")
        try await store.remove(providerID: a)
        check(await store.categories(providerID: a).isEmpty,
              "removing a provider also removes its category order")
        check(await store.categories(providerID: b).map(\.name) == ["Movies", "News B", "Sports"],
              "another provider's category order is untouched by removal")
        await store.close()
    }

    private static func customOverrides() {
        let providerOrder = ["Sports", "USA | News", "Movies"]
        check(LiveTVCategoryOrder.ordered(providerOrder, order: nil, userCustomized: nil) == providerOrder,
              "default category order is exact provider order")
        check(LiveTVCategoryOrder.ordered(providerOrder, order: ["Movies", "Sports"], userCustomized: true)
                == ["Movies", "Sports", "USA | News"],
              "an explicit user order is retained ahead of the remaining provider order")
        let legacyProviderOrder = ["USA | News", "Sports", "Movies"]
        check(LiveTVCategoryOrder.ordered(providerOrder, order: legacyProviderOrder, userCustomized: nil)
                == providerOrder,
              "legacy automatic USA-first order is ignored in favor of provider order")
        let legacyAlphabetical = ["USA | News", "Movies", "Sports"]
        check(LiveTVCategoryOrder.ordered(providerOrder, order: legacyAlphabetical, userCustomized: nil)
                == providerOrder,
              "an alphabetical USA-first legacy order is also recognized as automatic")
        let explicitButStored = ["Movies", "USA | News", "Sports"]
        check(LiveTVCategoryOrder.ordered(providerOrder, order: explicitButStored, userCustomized: nil)
                == explicitButStored,
              "an old explicit non-USA-first order remains a user override")
        check(LiveTVCategoryOrder.ordered(providerOrder, order: legacyProviderOrder, userCustomized: true)
                == legacyProviderOrder,
              "an explicit user override equal to USA-first order is still respected")
        check(LiveTVCategoryOrder.ordered(providerOrder, order: ["Movies"], userCustomized: false)
                == providerOrder,
              "an automatic marker never overrides provider order")
        check(LiveTVCategoryOrder.firstAppearance(providerOrder + ["Sports", "News"]) == providerOrder + ["News"],
              "category deduplication keeps first appearance")
    }
}
#endif
