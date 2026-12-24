import Foundation
import Observation

// The Kyro X interface. Four rooms (Home, Watch, Live, Listen) over the same
// destinations, stores and players as the standard interface. This file is the model: which
// destinations a room holds, which are shown, and what each saved choice means. It is free of
// SwiftUI so host checks compile it beside `KyroGlobalNavigation.swift`.

/// Which interface the iPhone shell shows. Standard is the Build 166 tab bar.
enum KyroInterfaceLayout: String, Codable, CaseIterable, Identifiable, Sendable {
    case standard
    case rooms

    var id: String { rawValue }
    var title: String { self == .standard ? "Standard" : "Kyro X" }
}

enum KyroRoom: String, Codable, CaseIterable, Identifiable, Sendable {
    case home
    case watch
    case live
    case listen

    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Home"
        case .watch: "Watch"
        case .live: "Live"
        case .listen: "Listen"
        }
    }

    var systemImage: String {
        switch self {
        case .home: "house"
        case .watch: "play.rectangle"
        case .live: "dot.radiowaves.left.and.right"
        case .listen: "headphones"
        }
    }

    var selectedSystemImage: String {
        switch self {
        case .home: "house.fill"
        case .watch: "play.rectangle.fill"
        case .live, .listen: systemImage
        }
    }

    /// The room's sections in the order its header lists them.
    var sections: [KyroGlobalDestination] {
        switch self {
        case .home: [.home]
        case .watch: [.forYou, .movies, .series]
        case .live: [.liveTV, .sports]
        case .listen: [.radio, .podcasts]
        }
    }

    /// Nil for Favorites, which opens as a page over the room in view.
    init?(containing destination: KyroGlobalDestination) {
        guard let room = Self.allCases.first(where: { $0.sections.contains(destination) }) else { return nil }
        self = room
    }

    /// Every destination that is a section of some room.
    static var allSections: [KyroGlobalDestination] { allCases.flatMap(\.sections) }

    /// Destinations the user can hide. Home always shows.
    static var optionalSections: [KyroGlobalDestination] { allSections.filter { $0 != .home } }
}

extension KyroGlobalDestination {
    /// Shorter than the tab-bar title where the room already says the rest.
    var roomSectionTitle: String { self == .sports ? "Sports" : presentation.title }
}

/// The interface choice, hidden features, and the section each room was left on.
struct KyroRoomsPreferences: Equatable, Sendable {
    static var defaultLayout: KyroInterfaceLayout {
        #if KYRO_ROOMS_EXPERIMENTAL
        .rooms
        #else
        .standard
        #endif
    }

    var layout: KyroInterfaceLayout = KyroRoomsPreferences.defaultLayout
    private(set) var hidden: Set<KyroGlobalDestination> = []
    private(set) var lastSections: [KyroRoom: KyroGlobalDestination] = [:]

    init(layout: KyroInterfaceLayout = KyroRoomsPreferences.defaultLayout, hidden: Set<KyroGlobalDestination> = []) {
        self.layout = layout
        self.hidden = hidden.intersection(KyroRoom.optionalSections)
    }

    func isHidden(_ destination: KyroGlobalDestination) -> Bool { hidden.contains(destination) }

    /// Hiding removes a feature from the rooms, sidebar, Home and Search. Nothing it saved changes.
    mutating func setHidden(_ destination: KyroGlobalDestination, _ isHidden: Bool) {
        guard KyroRoom.optionalSections.contains(destination) else { return }
        if isHidden { hidden.insert(destination) } else { hidden.remove(destination) }
    }

    mutating func showEverything() { hidden = [] }

    mutating func remember(_ destination: KyroGlobalDestination) {
        guard let room = KyroRoom(containing: destination) else { return }
        lastSections[room] = destination
    }

    /// Sections the header lists. The one on screen always shows, so a link or widget that opens a
    /// hidden feature still has a valid place.
    func sections(of room: KyroRoom, current: KyroGlobalDestination) -> [KyroGlobalDestination] {
        room.sections.filter { !hidden.contains($0) || $0 == current }
    }

    /// Rooms with something to show.
    func rooms(current: KyroGlobalDestination) -> [KyroRoom] {
        KyroRoom.allCases.filter { !sections(of: $0, current: current).isEmpty }
    }

    /// What opening a room shows: the section on screen, else the one used last, else the first.
    func section(for room: KyroRoom, current: KyroGlobalDestination) -> KyroGlobalDestination {
        if room.sections.contains(current) { return current }
        let visible = sections(of: room, current: current)
        if let last = lastSections[room], visible.contains(last) { return last }
        return visible.first ?? room.sections[0]
    }
}

extension KyroRoomsPreferences: Codable {
    private enum CodingKeys: String, CodingKey { case layout, hidden, lastSections }

    /// Values from a later build are skipped, not fatal.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let layout = (try? values.decodeIfPresent(String.self, forKey: .layout)) ?? nil
        let hidden = (try? values.decodeIfPresent([String].self, forKey: .hidden)) ?? nil
        let last = (try? values.decodeIfPresent([String: String].self, forKey: .lastSections)) ?? nil
        self.init(layout: layout.flatMap(KyroInterfaceLayout.init(rawValue:)) ?? KyroRoomsPreferences.defaultLayout,
                  hidden: Set((hidden ?? []).compactMap(KyroGlobalDestination.init(rawValue:))))
        for section in (last ?? [:]).values.compactMap(KyroGlobalDestination.init(rawValue:)) { remember(section) }
    }

    func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(layout.rawValue, forKey: .layout)
        try values.encode(hidden.map(\.rawValue).sorted(), forKey: .hidden)
        try values.encode(Dictionary(uniqueKeysWithValues: lastSections.map { ($0.key.rawValue, $0.value.rawValue) }),
                          forKey: .lastSections)
    }
}

/// The sidebar's rows under the room they belong to, keeping the order the user gave them.
struct KyroRoomSidebarGroup: Equatable, Identifiable, Sendable {
    let title: String?
    let destinations: [KyroSidebarDestination]
    /// Server library roots list under Watch.
    let holdsLibraries: Bool
    var id: String { title ?? "top" }

    static func groups(_ destinations: [KyroSidebarDestination],
                       isHidden: (KyroGlobalDestination) -> Bool) -> [Self] {
        func rows(_ members: Set<KyroSidebarDestination>) -> [KyroSidebarDestination] {
            destinations.filter { row in members.contains(row) && !(row.global.map(isHidden) ?? false) }
        }
        return [
            Self(title: nil, destinations: rows([.home, .search, .discover]), holdsLibraries: false),
            Self(title: KyroRoom.watch.title,
                 destinations: rows([.forYou, .movies, .series, .favorites, .calendar, .requests, .watchParty, .letterboxd]),
                 holdsLibraries: true),
            Self(title: KyroRoom.live.title, destinations: rows([.liveTV, .sports]), holdsLibraries: false),
            Self(title: KyroRoom.listen.title, destinations: rows([.radio, .podcasts]), holdsLibraries: false),
            Self(title: "Kyro X", destinations: rows([.downloads, .settings]), holdsLibraries: false),
        ]
    }
}

/// Sole owner of the interface choice and feature visibility.
@MainActor
@Observable
final class KyroRoomsStore {
    static let defaultsKey = "kyro.interface.rooms.v1"

    var preferences: KyroRoomsPreferences {
        didSet {
            guard preferences != oldValue else { return }
            if let data = try? JSONEncoder().encode(preferences) { defaults.set(data, forKey: Self.defaultsKey) }
            publish()
            if preferences.layout != oldValue.layout { applyLayout(returningHome: true) }
        }
    }

    /// Rooms needs the iPhone shell. iPad and Mac keep their own sidebar layout.
    @ObservationIgnored let isSupported: Bool
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let navigation: KyroGlobalNavigationStore

    // Dozens of views read these two. They are stored apart from `preferences`, which also holds
    // the section each room was left on, so opening a section does not redraw those views.
    private(set) var isActive = false
    private var hidden: Set<KyroGlobalDestination> = []

    init(defaults: UserDefaults = .standard, navigation: KyroGlobalNavigationStore, isSupported: Bool) {
        self.defaults = defaults
        self.navigation = navigation
        self.isSupported = isSupported
        preferences = defaults.data(forKey: Self.defaultsKey)
            .flatMap { try? JSONDecoder().decode(KyroRoomsPreferences.self, from: $0) } ?? KyroRoomsPreferences()
        publish()
        applyLayout(returningHome: false)
        // At once, so the room being left keeps showing the same section.
        navigation.onSelect = { [weak self] destination in
            guard let self, self.isActive else { return }
            self.preferences.remember(destination)
        }
    }

    /// Whether a feature shows. Everything shows in the standard interface, which has its own
    /// tab and sidebar choices.
    func shows(_ destination: KyroGlobalDestination) -> Bool {
        !isActive || !hidden.contains(destination)
    }

    private func publish() {
        let active = isSupported && preferences.layout == .rooms
        if isActive != active { isActive = active }
        if hidden != preferences.hidden { hidden = preferences.hidden }
    }

    var currentRoom: KyroRoom { KyroRoom(containing: navigation.selectedDestination) ?? .home }

    /// In Rooms every section counts as a tab, so links, widgets and shelves open it as they
    /// always have. The standard tabs the user arranged are kept untouched for switching back.
    private func applyLayout(returningHome: Bool) {
        navigation.setRoomDestinations(isActive ? KyroRoom.allSections : nil)
        if returningHome { navigation.selectedDestination = .home }
    }
}
