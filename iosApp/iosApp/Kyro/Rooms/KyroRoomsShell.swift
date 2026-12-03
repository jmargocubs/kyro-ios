#if os(iOS)
import SwiftUI

// Design Lab: the Rooms shell. Its tab bar, header switcher and adapters for the existing shell
// in `MainTabView`, which still owns the navigation stack, the sidebar, the header and the player
// accessory.

extension KyroRoomsStore {
    static let shared = KyroRoomsStore(navigation: .shared, isSupported: KyroUnifiedNavigation.isActive)

    static var isActive: Bool { shared.isActive }

    /// Shows a feature wherever the user looks for it. Standard navigation shows everything.
    static func shows(_ destination: KyroGlobalDestination) -> Bool { shared.shows(destination) }
}

extension KyroHomeShelf {
    /// The feature a shelf belongs to. Rooms leaves out the shelves of hidden features.
    var destination: KyroGlobalDestination {
        if isRadio { return .radio }
        if isPodcast { return .podcasts }
        return isLiveTV ? .liveTV : .sports
    }
}

enum KyroRoomTabBarSlot: Hashable {
    case room(KyroRoom)
    case search
}

/// Four rooms and the system's search tab.
struct KyroRoomTabBar<RoomContent: View, SearchContent: View>: View {
    let rooms: [KyroRoom]
    @Binding var selection: KyroRoomTabBarSlot
    @ViewBuilder let room: (KyroRoom) -> RoomContent
    @ViewBuilder let search: () -> SearchContent

    @Environment(PageDockHost.self) private var dockHost: PageDockHost?

    var body: some View {
        TabView(selection: $selection) {
            ForEach(rooms) { item in
                Tab(item.title,
                    systemImage: selection == .room(item) ? item.selectedSystemImage : item.systemImage,
                    value: KyroRoomTabBarSlot.room(item)) {
                    room(item)
                }
            }
            // iOS 26 draws this apart from the rooms; iOS 18 as a fifth tab.
            Tab("Search", systemImage: "magnifyingglass", value: KyroRoomTabBarSlot.search, role: .search) {
                search()
            }
        }
        .siloTabBarMinimizeOnScroll(isEnabled: dockHost?.pageIsTooShortToMinimize != true)
    }
}

/// The room's sections as large text in the header row. It stands in for the page's title, so no
/// page repeats it, and it is the same height as the standard header.
struct KyroRoomSectionSwitcher: View {
    let sections: [KyroGlobalDestination]
    let current: KyroGlobalDestination
    let select: (KyroGlobalDestination) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .title2) private var selectedSize: CGFloat = 22
    @ScaledMetric(relativeTo: .title2) private var restingSize: CGFloat = 17

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(alignment: .firstTextBaseline, spacing: 0) {
                    ForEach(sections) { section in
                        button(section)
                            .id(section)
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .frame(height: SiloTheme.topBarIconHitSize)
            .onChange(of: current) { _, section in
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.25)) { proxy.scrollTo(section) }
            }
        }
        // The header keeps its one-row height; larger text scrolls sideways instead of growing it.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func button(_ section: KyroGlobalDestination) -> some View {
        let isSelected = section == current
        return Button { select(section) } label: {
            Text(section.roomSectionTitle)
                .font(.system(size: isSelected ? selectedSize : restingSize, weight: .bold))
                .tracking(-0.3)
                .foregroundStyle(Color.siloOnSurface.opacity(isSelected ? 1 : 0.6))
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 7)
                .frame(minWidth: 44, minHeight: SiloTheme.topBarIconHitSize)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected, .isHeader] : [])
        .accessibilityIdentifier("kyroRoomSection.\(section.rawValue)")
    }
}
#endif
