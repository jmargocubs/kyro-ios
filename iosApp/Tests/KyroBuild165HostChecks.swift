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
        try utilityRootThemeAndHeaders()
        try calendarFinalLayout()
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
        check(placement.contains(".siloPinnedTopHeader {"),
              "inline Search field is a sibling above results, not a floating safe-area inset")
        check(!placement.contains("safeAreaInset(edge: .top"),
              "inline Search field no longer uses a top safeAreaInset that can detach while scrolling")
        check(placement.contains("globalSearchField")
              && placement.contains("Dismiss search keyboard")
              && placement.contains("Clear search"),
              "inline field keeps query, Done and clear affordances")
        check(placement.contains("kyroSearchable(text: query")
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

    /// Build 165 follow-up: the Search header and field band showed charcoal
    /// because the themed backdrop covered only the results, and the Calendar
    /// week card floated over the agenda as a translucent top inset.
    private static func utilityRootThemeAndHeaders() throws {
        let extensions = try source("Extensions/ViewExtensions.swift")
        let helper = extensions.components(separatedBy: "func siloPinnedTopHeader").last?
            .components(separatedBy: "func kyroTabBarMinimizeOnScroll").first ?? ""
        check(helper.contains("VStack(spacing: 0)") && !helper.contains("safeAreaInset")
              && !helper.contains(".background("),
              "the shared pinned header is a transparent sibling band above the content")

        let search = try source("Screens/Search/SearchView.swift")
        let placement = search.components(separatedBy: "private struct SearchFieldPlacement").last ?? ""
        check(!placement.contains("kyroPageCanvas"), "the Search field band no longer paints a fixed charcoal")
        let body = search.components(separatedBy: "var body: some View {").dropFirst().first ?? ""
        let placementCall = body.range(of: ".modifier(SearchFieldPlacement(")
        let backdropCall = body.range(of: ".kyroPageBackground(feature: true)\n        .onSubmit")
        check(placementCall != nil && backdropCall != nil
              && placementCall!.lowerBound < backdropCall!.lowerBound,
              "iOS Search applies its themed backdrop outside the field placement, behind header, field and results")
        check(body.contains("#elseif os(macOS)\n        .kyroPageBackground(feature: true)"),
              "macOS keeps its backdrop; iOS no longer draws a second one under the results only")

        let calendar = try source("Screens/Calendar/CalendarView.swift")
        let phone = calendar.components(separatedBy: "private var phoneContent: some View").last?
            .components(separatedBy: "private func phoneWeekStrip").first ?? ""
        check(phone.contains(".siloPinnedTopHeader {") && phone.contains("phoneWeekStrip(proxy: proxy)")
              && !phone.contains("safeAreaInset(edge: .top"),
              "the Calendar week card is a pinned header above the agenda, not an inset it scrolls behind")
        check(calendar.contains("phoneContent\n            .kyroPageBackground()"),
              "Calendar keeps one themed backdrop behind the header and agenda")
        check(phone.contains(".kyroRememberRootScroll()") && phone.contains("CalendarFilterBar("),
              "Calendar keeps root scroll restoration and its scope filter")
        check(calendar.contains("onPreviousWeek: { viewModel.goToPreviousWeek() }")
              && calendar.contains("onNextWeek: { viewModel.goToNextWeek() }")
              && calendar.contains("onSelectDay: { selectDay($0, proxy: proxy) }"),
              "week navigation and day selection are unchanged")

        let content = try source("ContentView.swift")
        check(content.contains(".kyroTabBarMinimizeOnScroll(isEnabled: !pageDockHost.pageIsTooShortToMinimize)"),
              "the shell keeps one native tab-bar minimize policy for every page, Search and Calendar included")
        check(content.contains(".toolbar(statusColumn == nil && !isSettingsUtilityOpen ? .automatic : .hidden, for: .tabBar)"),
              "Settings keeps its intentional hidden tab bar")
        check(content.contains("ToolbarItem(placement: .topBarLeading) { KyroSidebarMenuButton() }"),
              "utility roots keep the sidebar button")
    }

    /// Build 165 Calendar & Requests utility-root pass: the empty large-title
    /// row, the global actions inside the week card, and the reserved blank
    /// caption line.
    private static func calendarFinalLayout() throws {
        let content = try source("ContentView.swift")
        check(content.contains("private var usesInlineUtilityNavigationBar: Bool {\n        activeUtilityRoot?.item == .destination(.calendar)\n            || activeUtilityRoot?.item == .destination(.requests)\n    }")
              && content.contains(".navigationBarTitleDisplayMode(\n                usesInlineUtilityNavigationBar ? .inline : .automatic\n            )"),
              "the shell gives Calendar and Requests utility roots an inline bar, with no empty large-title row")

        let calendar = try source("Screens/Calendar/CalendarView.swift")
        let card = calendar.components(separatedBy: "private func phoneWeekStrip").last?
            .components(separatedBy: "/// \"Today\" returns to the current week").first ?? ""
        check(!card.contains("TabTopBarActions") && !calendar.contains("openUtility")
              && !card.contains("switchProfile") && !card.contains("signOutAndReset"),
              "the week card drops the global More, Search, remote and profile actions")
        check(card.contains("viewModel.week.monthLabel") && card.contains("returnToToday(proxy: proxy)")
              && card.contains("CalendarWeekStrip(") && card.contains("eventCount: { viewModel.events(on: $0).count }"),
              "the card keeps month, Today, week paging, day selection and counts")
        check(card.contains("SidebarToggleButton()"), "the collapsed iPad sidebar keeps its toggle")
        check(card.contains(".frame(minHeight: 30)"), "showing Today does not change the card height")

        let phone = calendar.components(separatedBy: "private var phoneContent: some View").last?
            .components(separatedBy: "private func phoneWeekStrip").first ?? ""
        check(!phone.contains(".kyroScrollEdgeEffect()") && phone.contains(".siloPinnedTopHeader {"),
              "the agenda sits below the card with no soft top edge left from the old inset")
        check(calendar.contains("proxy.scrollTo(day, anchor: .top)") && calendar.contains("proxy.scrollTo(today, anchor: .top)"),
              "day selection and Today still scroll the chosen shelf to the top")

        let eventCard = try source("Screens/Calendar/CalendarEventCard.swift")
        check(eventCard.contains(".lineLimit(2, reservesSpace: reservesTitleLines)")
              && eventCard.contains("!HorizontalMediaRailLayout.isPhone"),
              "iPhone captions keep the episode line right under a one-line title; iPad and tvOS still reserve")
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
        // This suite is also a regression gate for every later build. Inspect
        // the iOS target, not a match from project defaults or another target.
        let lines = project.components(separatedBy: .newlines)
        guard let target = lines.firstIndex(of: "  Silo:") else {
            preconditionFailure("Missing iOS Silo target")
        }
        let settings = lines.dropFirst(target + 1).prefix {
            !$0.hasPrefix("  ") || $0.hasPrefix("   ") || $0.trimmingCharacters(in: .whitespaces).hasPrefix("#")
        }
        func value(_ key: String) -> String? {
            let prefix = "        \(key): "
            return settings.first(where: { $0.hasPrefix(prefix) })
                .map { String($0.dropFirst(prefix.count)).trimmingCharacters(in: CharacterSet(charactersIn: "\" ")) }
        }
        let build = value("CURRENT_PROJECT_VERSION").flatMap(Int.init)
        check(build.map { $0 > 0 } ?? false, "Rooms has a positive build number")
        let version = value("MARKETING_VERSION")?.split(separator: ".") ?? []
        check(version.count == 3 && version.allSatisfy { Int($0) != nil },
              "Rooms marketing version is independent of the build number")
    }
}
#endif
