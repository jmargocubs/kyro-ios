#if os(iOS)
import SwiftUI

/// The iPhone entry point. Only the category directory loads here; browsing, guide and playback
/// stay owned by their existing screens. The larger-screen Home keeps its existing presentation.
struct LiveTVCompactHome: View {
    let service: LiveTVService
    let contentState: LiveTVChannelListContentState
    let actions: LiveTVHomeActions
    let search: () -> Void
    let catchUp: () -> Void
    let topRunway: CGFloat
    let scrollState: PageChromeScrollState?

    @State private var directory = LiveTVCategoryDirectory.empty
    @State private var preferences = LiveTVCategoryPreferences()
    @State private var displayedProviderID: UUID?
    @State private var managingCategories = false

    private struct DirectoryKey: Equatable {
        let providerID: UUID?
        let revision: Int
    }

    private var directoryKey: DirectoryKey {
        DirectoryKey(providerID: service.selectedProviderID, revision: service.channelCatalogRevision)
    }

    var body: some View {
        Group {
            if let scrollState { scroll.reportsPageChromeScroll(to: scrollState) }
            else { scroll }
        }
        .task(id: directoryKey) { await loadDirectory(directoryKey) }
        .onAppear { reloadPreferences() }
        .onReceive(NotificationCenter.default.publisher(for: .kyroSettingsDidRestore)) { _ in reloadPreferences() }
        .sheet(isPresented: $managingCategories) {
            NavigationStack {
                LiveTVManageCategoriesView(categories: directory.categories, preferences: $preferences,
                                           offersProviderOrderEditing: true)
            }
        }
        .onChange(of: preferences) {
            guard managingCategories, displayedProviderID == service.selectedProviderID else { return }
            preferences.save(providerID: displayedProviderID)
        }
        .accessibilityIdentifier("liveTVCompactHome")
    }

    private var scroll: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 6) {
                Color.clear.frame(height: topRunway)
                if let provider = service.selectedProvider { providerHeading(provider) }
                switch contentState {
                case .ready:
                    Button(action: search) {
                        Label("Search Channels", systemImage: "magnifyingglass")
                            .foregroundStyle(Color.siloSecondaryText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 48)
                            .background(LiveTVSurface.row, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("liveTVHomeSearch")
                    destinations
                    categories
                    if let error = LiveTVHomeErrorPresentation.message(service.errorMessage) {
                        Label(error, systemImage: "exclamationmark.circle")
                            .font(.footnote).foregroundStyle(Color.siloErrorInk)
                    }
                case .loading:
                    ProgressView("Loading channels…").padding(.vertical)
                case .failed(let error):
                    ContentUnavailableView {
                        Label("Couldn’t Load Channels", systemImage: "wifi.exclamationmark")
                    } description: { Text(error) } actions: { Button("Try Again", action: actions.retry) }
                case .setup:
                    ContentUnavailableView {
                        Label("Set Up Live TV", systemImage: "antenna.radiowaves.left.and.right")
                    } description: {
                        Text("Add an M3U playlist or Xtream Codes account.")
                    } actions: { Button("Add Playlist", action: actions.showSettings) }
                case .noChannels:
                    ContentUnavailableView {
                        Label("No Channels", systemImage: "tv")
                    } description: {
                        Text("Refresh the playlist or check its settings.")
                    } actions: { Button("Try Again", action: actions.retry) }
                }
            }
            .frame(maxWidth: 560)
            .padding(.horizontal, 16)
            .padding(.bottom, 24)
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func providerHeading(_ provider: LiveTVProvider) -> some View {
        if service.providers.count > 1 {
            Menu {
                ForEach(service.providers) { choice in
                    Button { actions.selectProvider(choice.id) } label: {
                        if choice.id == provider.id { Label(choice.name, systemImage: "checkmark") }
                        else { Text(choice.name) }
                    }
                }
            } label: {
                Label(provider.name, systemImage: "chevron.up.chevron.down")
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
            }
            .accessibilityLabel("Live TV provider: \(provider.name). Switch provider")
        } else {
            Text(provider.name).font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.siloSecondaryText).padding(.vertical, 6)
        }
    }

    private var destinations: some View {
        VStack(spacing: 0) {
            row("TV Guide", symbol: "calendar.day.timeline.left", action: actions.showGuide)
                .accessibilityIdentifier("liveTVHomeGuide")
            Divider()
            row("All Channels", symbol: "tv") { actions.browse(.channels) }
                .accessibilityIdentifier("liveTVHomeAllChannels")
            Divider()
            row("Favorites", symbol: "star") { actions.browse(.favorites) }
                .accessibilityIdentifier("liveTVHomeFavoriteChannels")
            Divider()
            row("Catch Up", symbol: "clock.arrow.circlepath", action: catchUp)
                .accessibilityIdentifier("liveTVHomeCatchUp")
        }
        .background(LiveTVSurface.row, in: RoundedRectangle(cornerRadius: 12))
        .padding(.top, 6)
    }

    @ViewBuilder
    private var categories: some View {
        if displayedProviderID == service.selectedProviderID && !directory.categories.isEmpty {
            HStack {
                Text("Categories").font(.headline).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Button("Manage") { managingCategories = true }
                    .frame(minHeight: 44)
                    .accessibilityLabel("Manage Categories")
            }
            .padding(.top, 8)
            let visible = preferences.availablePinned(in: directory.categories)
                + preferences.orderedUnpinned(in: directory.categories)
            if visible.isEmpty {
                Text("All categories are hidden. Use Manage to show them.")
                    .font(.subheadline).foregroundStyle(Color.siloSecondaryText)
            }
            ForEach(visible, id: \.self) { category in
                let count = directory.entry(for: category).channelCount
                row(category, symbol: preferences.pinned.contains(category) ? "pin.fill" : LiveTVCategorySymbol.symbol(for: category),
                    detail: count > 0 ? count.formatted() : nil) { actions.browse(.category(category)) }
                    .background(LiveTVSurface.row, in: RoundedRectangle(cornerRadius: 10))
                    .contextMenu {
                        Button(preferences.pinned.contains(category) ? "Unpin Category" : "Pin Category",
                               systemImage: "pin") { changePreferences { $0.togglePin(category) } }
                        Button("Hide Category", systemImage: "eye.slash") { changePreferences { $0.toggleHidden(category) } }
                    }
            }
        }
    }

    private func row(_ title: String, symbol: String, detail: String? = nil,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: symbol).foregroundStyle(LiveTVAccent.primaryText)
                    .frame(width: 24).accessibilityHidden(true)
                Text(title).foregroundStyle(Color.siloOnSurface).multilineTextAlignment(.leading)
                Spacer(minLength: 4)
                if let detail {
                    Text(detail).font(.footnote.monospacedDigit()).foregroundStyle(Color.siloSecondaryText)
                }
                Image(systemName: "chevron.right").font(.caption.weight(.semibold))
                    .foregroundStyle(Color.siloSecondaryText).accessibilityHidden(true)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func reloadPreferences() {
        let saved = LiveTVCategoryPreferences.load(providerID: service.selectedProviderID)
        if preferences != saved { preferences = saved }
    }

    private func changePreferences(_ change: (inout LiveTVCategoryPreferences) -> Void) {
        guard let displayedProviderID, displayedProviderID == service.selectedProviderID else { return }
        change(&preferences)
        preferences.save(providerID: displayedProviderID)
    }

    private func loadDirectory(_ key: DirectoryKey) async {
        if displayedProviderID != key.providerID { directory = .empty; managingCategories = false }
        reloadPreferences()
        guard let providerID = key.providerID else { displayedProviderID = nil; return }
        let value = await service.categoryDirectory(providerID: providerID)
        guard !Task.isCancelled, directoryKey == key else { return }
        displayedProviderID = providerID
        directory = value
    }
}
#endif
