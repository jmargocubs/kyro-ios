#if os(iOS)
import SwiftUI

/// Settings › Layout: Standard or Rooms, and in Rooms the features each room shows.
struct KyroRoomsSettingsRow: View {
    private let store = KyroRoomsStore.shared

    var body: some View {
        NavigationLink { KyroRoomsSettingsView() } label: {
            SettingsOverviewRow(title: "Layout",
                                subtitle: "Tab bar, and the features you use",
                                systemImage: "square.grid.2x2.fill",
                                value: store.preferences.layout.title)
        }
        .accessibilityIdentifier("settings.layout")
    }
}

struct KyroRoomsSettingsView: View {
    @Bindable private var store = KyroRoomsStore.shared

    var body: some View {
        List {
            Section {
                ForEach(KyroInterfaceLayout.allCases) { layoutRow($0) }
            } footer: {
                Text("Changing the layout returns you to Home. Playback, favorites, history and settings stay as they are.")
            }
            if store.isActive {
                ForEach(KyroRoom.allCases.filter { $0 != .home }) { room in
                    Section(room.title) {
                        ForEach(room.sections) { section in
                            Toggle(isOn: shows(section)) {
                                Label(section.presentation.title, systemImage: section.presentation.icon)
                            }
                        }
                    }
                }
                Section {
                    Button("Show Everything") { store.preferences.showEverything() }
                        .disabled(KyroRoom.optionalSections.allSatisfy { !store.preferences.isHidden($0) })
                } footer: {
                    Text("A feature you turn off leaves the rooms, sidebar, Home and Search. Nothing it saved is deleted, and its settings stay here.")
                }
            }
        }
        .settingsListChrome()
        .navigationTitle("Layout")
        .kyroNavigationTitleDisplayMode(.inline)
        .kyroToolbarColorSchemeDark()
    }

    private func shows(_ section: KyroGlobalDestination) -> Binding<Bool> {
        Binding(get: { !store.preferences.isHidden(section) },
                set: { store.preferences.setHidden(section, !$0) })
    }

    private func layoutRow(_ layout: KyroInterfaceLayout) -> some View {
        let isSelected = store.preferences.layout == layout
        return Button { store.preferences.layout = layout } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(layout.title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.kyroOnSurface)
                    Text(layout == .standard
                         ? "The tabs you choose, with everything else in the sidebar."
                         : "Four rooms: Home, Watch, Live and Listen. Search is always in the tab bar.")
                        .font(.footnote)
                        .foregroundStyle(Color.kyroSecondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? KyroTheme.accent : Color.kyroSecondaryText)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: KyroDesign.minimumTouch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("settings.layout.\(layout.rawValue)")
    }
}

/// In Rooms the Settings overview follows the rooms. The categories, their pages and everything
/// they store are the same ones the standard overview lists.
enum KyroRoomsSettingsGroup: String, CaseIterable {
    case app = "Kyro X"
    case watch = "Watch"
    case live = "Live"
    case listen = "Listen"
    case account = "Account & Data"
    case support = "Support"

    var categories: [IOSSettingsOverviewCategory] {
        switch self {
        case .app: [.appearanceNavigation, .notifications, .widgets]
        case .watch: [.playback, .downloadsStorage]
        case .live: [.liveTV, .sports]
        case .listen: [.radio, .podcasts, .siriShortcuts]
        case .account: [.accountConnections, .backup]
        case .support: [.privacy, .advancedDiagnostics, .aboutKyro]
        }
    }
}
#endif
