#if KYRO_BUILD165_HOST_TESTS
import Foundation

/// Build 165: Global Search utility-root field stays pinned under the Search
/// header; IPTV radio favorites continue to resolve by content classification.
@main @MainActor
enum KyroBuild165HostChecks {
    private static var count = 0
    private static func check(_ valid: Bool, _ message: String) {
        precondition(valid, message)
        count += 1
    }

    static func main() throws {
        try searchFieldLayout()
        try radioFavoritesClassification()
        try versionMarkers()
        print("Build 165 search layout and radio favorites: \(count) checks passed.")
    }

    private static func source(_ path: String) throws -> String {
        try String(contentsOfFile: "iosApp/iosApp/" + path, encoding: .utf8)
    }

    private static func searchFieldLayout() throws {
        let search = try source("Screens/Search/SearchView.swift")
        let content = try source("ContentView.swift")

        let placement = search.components(separatedBy: "private struct SearchFieldPlacement").last ?? ""
        check(placement.contains("usesInlineField"), "utility-root Search still opts into the inline field")
        check(placement.contains("VStack(spacing: 0)"),
              "inline Search field is a sibling above results, not a floating safe-area inset")
        check(!placement.contains("safeAreaInset(edge: .top"),
              "inline Search field no longer uses a top safeAreaInset that can detach while scrolling")
        check(placement.contains("Color.siloPageCanvas"),
              "pinned Search chrome paints the page canvas behind the field")
        check(placement.contains("globalSearchField")
              && placement.contains("Dismiss search keyboard")
              && placement.contains("Clear search"),
              "inline field keeps query, Done and clear affordances")
        check(placement.contains("siloSearchable(text: query")
              && placement.contains("searchFocused(focus)"),
              "non-utility Search still uses the native searchable drawer")

        check(content.contains("usesInlineSearchField: true"),
              "utility-root Search enables the pinned inline field")
        check(search.contains("usesInlineSearchField: Bool = false"),
              "default Search hosts keep the native searchable field")
        check(search.contains(".scrollDismissesKeyboard(.interactively)")
              && search.contains("isSearchFieldFocused = false"),
              "keyboard dismissal on scroll, tap-outside, sidebar and sheets remains")
    }

    private static func radioFavoritesClassification() throws {
        let music = try source("Kyro/Radio/KyroIPTVMusic.swift")
        let shelves = try source("Kyro/Home/KyroHomeShelves.swift")
        let favoriteStations = music.components(separatedBy: "func favoriteStations()").last?
            .components(separatedBy: "// MARK: Manual management").first ?? ""
        check(favoriteStations.contains("classifiedCollection(of: channel)")
              && !favoriteStations.contains("collection(of: channel)"),
              "Radio favorites resolve with content classification")
        check(shelves.contains("music.classifiedCollection(of: $0) == nil")
              && shelves.contains("await music.favoriteStations()"),
              "Home excludes classified radio from Live TV favorites and loads IPTV radio favorites")
    }

    private static func versionMarkers() throws {
        let project = try String(contentsOfFile: "iosApp/project.yml", encoding: .utf8)
        check(project.contains("MARKETING_VERSION: \"1.0.165\""), "marketing version is 1.0.165")
        check(project.contains("CURRENT_PROJECT_VERSION: 165"), "build number is 165")
        check(!project.contains("MARKETING_VERSION: \"1.0.164\""), "no leftover 1.0.164 marketing version")
    }
}
#endif
