#if KYRO_ROOMS_HOST_TESTS
import Foundation

/// The Rooms layout: which sections a room shows, what it remembers, hidden features, saved data,
/// the grouped sidebar, the Home it arranges, and its backup entry. Source contracts pin the wiring
/// that needs the app to run.
@main @MainActor
enum KyroRoomsHostChecks {
    private static var count = 0
    private static func check(_ valid: Bool, _ message: String) {
        precondition(valid, message)
        count += 1
    }

    static func main() throws {
        rooms()
        savedPreferences()
        store()
        sidebar()
        home()
        backup()
        try contracts()
        print("Rooms: \(count) checks passed.")
    }

    private static func rooms() {
        check(KyroRoom.allCases.map(\.title) == ["Home", "Watch", "Live", "Listen"], "four rooms, in order")
        check(Set(KyroRoom.allSections).count == KyroRoom.allSections.count, "a destination belongs to one room")
        check(Set(KyroGlobalDestination.allCases).subtracting(KyroRoom.allSections) == [.favorites],
              "every destination has a room; Favorites opens as a page")

        var preferences = KyroRoomsPreferences()
        check(preferences.layout == .standard, "nobody is moved to Rooms")
        check(preferences.section(for: .live, current: .home) == .liveTV, "a room opens on its first section")
        preferences.remember(.sports)
        check(preferences.section(for: .live, current: .home) == .sports, "then on the one used last")
        check(preferences.section(for: .live, current: .liveTV) == .liveTV, "and stays put while it is on screen")

        preferences.setHidden(.sports, true)
        check(preferences.section(for: .live, current: .home) == .liveTV, "a hidden section is never opened by its room")
        check(preferences.sections(of: .live, current: .sports) == [.liveTV, .sports],
              "a link to a hidden feature still has a place to land")
        preferences.setHidden(.liveTV, true)
        check(preferences.rooms(current: .home) == [.home, .watch, .listen], "a room with nothing to show leaves the tab bar")
        check(preferences.rooms(current: .sports).contains(.live), "unless one of its pages is open")
        preferences.setHidden(.home, true)
        check(!preferences.isHidden(.home), "Home cannot be hidden")
        for section in KyroRoom.optionalSections { preferences.setHidden(section, true) }
        check(preferences.rooms(current: .home) == [.home], "Home is left when everything else is hidden")
        preferences.showEverything()
        check(preferences.rooms(current: .home) == KyroRoom.allCases, "one action brings everything back")
        check(preferences.section(for: .live, current: .home) == .sports, "hiding forgets nothing")
    }

    private static func savedPreferences() {
        var preferences = KyroRoomsPreferences(layout: .rooms, hidden: [.radio])
        preferences.remember(.series)
        let data = try! JSONEncoder().encode(preferences)
        check(try! JSONDecoder().decode(KyroRoomsPreferences.self, from: data) == preferences, "preferences survive a relaunch")
        let newer = Data(#"{"layout":"carousel","hidden":["radio","vr",  "home"],"lastSections":{"live":"sports","x":"y"}}"#.utf8)
        let decoded = try! JSONDecoder().decode(KyroRoomsPreferences.self, from: newer)
        check(decoded.layout == .standard && decoded.isHidden(.radio) && !decoded.isHidden(.home),
              "values from a later build are skipped")
        check(decoded.section(for: .live, current: .home) == .sports, "the ones it knows are kept")
        check((try? JSONDecoder().decode(KyroRoomsPreferences.self, from: Data("{}".utf8))) == KyroRoomsPreferences(),
              "empty data is the default")
    }

    private static func defaults() -> UserDefaults {
        let name = "kyro.rooms.checks.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    private static func store() {
        let defaults = defaults()
        let navigation = KyroGlobalNavigationStore(defaults: defaults)
        let standardTabs = navigation.tabDestinations
        let store = KyroRoomsStore(defaults: defaults, navigation: navigation, isSupported: true)
        check(!store.isActive && navigation.tabDestinations == standardTabs, "Standard is unchanged until the user picks Rooms")
        check(store.shows(.sports), "Standard hides nothing")

        store.preferences.layout = .rooms
        check(store.isActive && Set(navigation.tabDestinations) == Set(KyroRoom.allSections),
              "every section opens as a tab, so links and widgets keep working")
        check(navigation.selectedDestination == .home, "changing the layout returns to Home")
        navigation.selectedDestination = .sports
        check(store.currentRoom == .live, "the room follows the page")
        navigation.selectedDestination = .home
        check(store.preferences.section(for: .live, current: .home) == .sports, "a room reopens where it was left")
        store.preferences.setHidden(.radio, true)
        check(!store.shows(.radio) && store.shows(.podcasts), "a hidden feature is not offered")

        let relaunched = KyroRoomsStore(defaults: defaults, navigation: KyroGlobalNavigationStore(defaults: defaults), isSupported: true)
        check(relaunched.isActive && !relaunched.shows(.radio), "the choice is kept")
        check(!KyroRoomsStore(defaults: defaults, navigation: KyroGlobalNavigationStore(defaults: defaults), isSupported: false).isActive,
              "iPad and Mac keep their own layout")

        store.preferences.layout = .standard
        check(navigation.tabDestinations == standardTabs && store.shows(.radio), "switching back restores the user's tabs")
    }

    private static func sidebar() {
        let all = KyroSidebarDestination.allCases
        let groups = KyroRoomSidebarGroup.groups(all) { _ in false }
        check(groups.map(\.title) == [nil, "Watch", "Live", "Listen", "Kyro X"], "the sidebar follows the rooms")
        let listed = groups.flatMap(\.destinations)
        check(Set(listed) == Set(all) && listed.count == all.count, "every destination is listed once")
        check(groups.filter(\.holdsLibraries).map(\.title) == ["Watch"], "server libraries list under Watch")
        let hidden = KyroRoomSidebarGroup.groups(all) { $0 == .radio }.flatMap(\.destinations)
        check(!hidden.contains(.radio) && hidden.count == all.count - 1, "a hidden feature leaves the sidebar")
        let reordered = KyroRoomSidebarGroup.groups([.podcasts, .radio]) { _ in false }
        check(reordered.first { $0.title == "Listen" }?.destinations == [.podcasts, .radio], "the user's order is kept")
    }

    private static func home() {
        let sections = [KyroHomeSiloSection(id: "new", type: "recently_added"),
                        KyroHomeSiloSection(id: "resume", type: "continue_watching")]
        let untouched = KyroHomeArrangement()
        let rooms = untouched.forRooms.entries(for: sections)
        check(Array(rooms.prefix(3)) == [.silo("resume"), .kyro(.continuePodcasts), .kyro(.myTeams)],
              "Home leads with what to continue")
        check(rooms.last == .silo("new") && !rooms.contains(.kyro(.upcomingSports)), "server rows follow; repeats stay off")
        check(untouched.entries(for: sections).first == .silo("resume") && !untouched.entries(for: sections).contains(.kyro(.continuePodcasts)),
              "the standard Home is unchanged")

        let custom = KyroHomeArrangement(tokens: ["silo:new", "kyro:favoriteLiveTV"], hidden: [.sportsToday])
        check(Array(custom.forRooms.entries(for: sections).prefix(2)) == [.silo("new"), .kyro(.favoriteLiveTV)]
              && custom.forRooms.hidden == [.sportsToday] && custom.forRooms.shownOptIn.isEmpty,
              "a Home the user arranged is kept as it is")

        var emptied = untouched.forRooms
        for shelf in KyroHomeShelf.allCases where shelf.isOptIn { emptied.setHidden(shelf, true) }
        emptied.setHidden(.upcomingSports, false)
        emptied.isRoomsCustomized = true
        let saved = try! JSONDecoder().decode(KyroHomeArrangement.self, from: JSONEncoder().encode(emptied))
        check(saved.forRooms.shownOptIn.isEmpty && !saved.isDefault, "shelves turned off in Rooms stay off")
        let old = try! JSONDecoder().decode(KyroHomeArrangement.self, from: Data(#"{"hidden":["myTeams"],"hiddenSilo":[]}"#.utf8))
        check(old.hidden == [.myTeams] && !old.isRoomsCustomized, "arrangements saved before Rooms still load")
    }

    private static func backup() {
        let defaults = defaults()
        let store = KyroRoomsStore(defaults: defaults, navigation: KyroGlobalNavigationStore(defaults: defaults), isSupported: true)
        let setting = KyroRoomsBackup.setting(store: store)
        store.preferences.layout = .rooms
        store.preferences.setHidden(.sports, true)
        let exported = setting.read()!
        store.preferences.showEverything()
        try! setting.write(exported)
        check(store.preferences.isHidden(.sports) && !store.preferences.isHidden(.radio), "hidden features restore")
        check(store.isActive, "a restore never changes the layout")
        check(!setting.validate(.array([.string("home")])) && !setting.validate(.string("sports")), "an invalid value is refused")
    }

    private static func source(_ path: String) throws -> String {
        try String(contentsOfFile: "iosApp/iosApp/" + path, encoding: .utf8)
    }

    private static func contracts() throws {
        let content = try source("ContentView.swift")
        check(content.contains("usesRooms ?") || content.contains("if usesRooms"), "the shell chooses one tab bar")
        let home = try source("Screens/Home/HomeView.swift")
        check(!home.contains("kyroShelfHost.arrangement.entries"), "Home draws one presented arrangement everywhere")
        let search = try source("Screens/Search/SearchView.swift")
        check(search.contains("if KyroRoomsStore.isActive, selectedFilter == .all"), "the added results are Rooms only")
        check(search.contains("usesInlineSearchField") && search.contains("siloPinnedTopHeader"), "the approved pinned field is kept")
        let results = try source("Kyro/Rooms/KyroRoomsSearch.swift")
        check(results.contains(".task(id: term)") && results.contains("guard finished != term"),
              "a new query cancels the last, and a finished one is not repeated")
        for path in ["Kyro/Rooms/KyroRoomsShell.swift", "Kyro/Rooms/KyroHomeHero.swift", "Kyro/Rooms/KyroWatchLanding.swift"] {
            check(try source(path).hasPrefix("#if os(iOS)"), "\(path) is iOS only")
        }
        let podcasts = try source("Kyro/Podcasts/KyroPodcastDiscoverHome.swift") + source("Kyro/Podcasts/KyroPodcastLibraryShelves.swift")
        check(podcasts.contains("Most Listened") && podcasts.contains("Continue Listening"), "the Podcasts landing page keeps its shelves")
    }
}
#endif
