#if os(iOS)
import SwiftUI

/// What Search covers in Rooms beyond movies, series and Live TV.
enum KyroRoomsSearchScope: String, CaseIterable, Identifiable {
    case sports, podcasts, radio

    var id: Self { self }
    var destination: KyroGlobalDestination {
        switch self {
        case .sports: .sports
        case .podcasts: .podcasts
        case .radio: .radio
        }
    }
    var title: String { destination.roomSectionTitle }

    /// Those whose feature is not hidden.
    @MainActor static var available: [Self] { allCases.filter { KyroRoomsStore.shows($0.destination) } }
}

/// One row of filters in place of the standard interface's filter menu.
struct KyroRoomsSearchFilters: View {
    @Binding var filter: UnifiedSearchFilter
    @Binding var scope: KyroRoomsSearchScope?

    @MainActor static func shows(_ filter: UnifiedSearchFilter) -> Bool {
        switch filter {
        case .all: true
        case .moviesAndTV: KyroRoom.watch.sections.contains(where: KyroRoomsStore.shows)
        case .liveTV: KyroRoomsStore.shows(.liveTV)
        }
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(UnifiedSearchFilter.allCases.filter(Self.shows)) { item in
                    chip(item.title, isSelected: scope == nil && filter == item) { scope = nil; filter = item }
                }
                ForEach(KyroRoomsSearchScope.available) { item in
                    chip(item.title, isSelected: scope == item) { scope = item; filter = .all }
                }
            }
            .padding(.horizontal, SiloTheme.padding)
        }
        .padding(.horizontal, -SiloTheme.padding)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Search filter")
    }

    private func chip(_ title: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(isSelected ? Color.siloBackground : Color.siloOnSurface)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(Capsule().fill(isSelected ? Color.siloOnSurface : Color.siloChromeRestingFill))
                .frame(minHeight: KyroDesign.minimumTouch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// One kind of result beyond movies, series and Live TV, as rows under its own heading.
struct KyroRoomsSearchSection: View {
    let item: KyroRoomsSearchScope
    let model: KyroRoomsSearchModel
    /// The first few, when every kind is listed.
    let isPreview: Bool

    private func shown<Item>(_ items: [Item]) -> [Item] { isPreview ? Array(items.prefix(4)) : items }

    var body: some View {
        VStack(alignment: .leading, spacing: SiloTheme.smallPadding) {
            Text(item.title)
                .font(.siloHeadline)
                .foregroundStyle(Color.siloOnSurface)
                .accessibilityAddTraits(.isHeader)
            if model.isEmpty(item) {
                if model.isSearching {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 120)
                } else {
                    EmptyStateView(icon: item.destination.presentation.icon, title: "No \(item.title) results",
                                   subtitle: item == .sports ? "Search covers today’s and tomorrow’s games and your teams."
                                       : "Try a different name.")
                }
            }
            switch item {
            case .sports:
                ForEach(shown(model.games)) { game in
                    Button { model.event = KyroSportsEventSelection(game: game) } label: {
                        KyroSportsGameRow(game: game, usesCompactLayout: true).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            case .podcasts:
                ForEach(shown(model.podcasts)) { KyroRoomsSearchPodcastRow(podcast: $0, model: model) }
            case .radio:
                ForEach(shown(model.stations)) { KyroRadioStationRow(station: $0) }
                    .kyroRadioContext("Search", model.stations)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct KyroRoomsSearchPodcastRow: View {
    let podcast: PodcastShowOpeningRequest
    let model: KyroRoomsSearchModel

    var body: some View {
        Button { model.opening = podcast } label: {
            KyroRoomsSearchRow(title: podcast.title, detail: "Podcast") {
                KyroPodcastArtwork(url: podcast.artwork, size: 52)
            }
        }
        .buttonStyle(.plain)
    }
}

/// Artwork, a name, and what kind of thing it is.
struct KyroRoomsSearchRow<Artwork: View>: View {
    let title: String
    let detail: String
    @ViewBuilder let artwork: Artwork

    var body: some View {
        HStack(spacing: 12) {
            artwork
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Color.siloOnSurface)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(detail)
                    .font(.siloCaption)
                    .foregroundStyle(Color.siloSecondaryText)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .frame(minHeight: KyroDesign.minimumTouch)
        .contentShape(Rectangle())
    }
}

/// Runs the added searches while the page shows them, and presents what their rows open. Games,
/// followed shows, saved stations and IPTV music come from what the app already holds. The two
/// public directories are asked only once typing pauses, and a new query or leaving the page
/// cancels the request.
struct KyroRoomsSearchHost: ViewModifier {
    @Bindable var model: KyroRoomsSearchModel
    let query: String
    let isActive: Bool

    @State private var pendingWatch: KyroSportsGame?
    @State private var detailStore = KyroSportsEventDetailStore()
    @Environment(AppRouter.self) private var router

    func body(content: Content) -> some View {
        let term = isActive ? query.trimmingCharacters(in: .whitespacesAndNewlines) : nil
        content
            .task(id: term) { if let term { await model.search(term) } }
            .sheet(item: $model.opening) { request in
                NavigationStack {
                    KyroPodcastOpeningPage(request: request)
                        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Done") { model.opening = nil } } }
                }
            }
            .sheet(item: $model.event, onDismiss: {
                guard let game = pendingWatch else { return }
                pendingWatch = nil
                KyroHomeShelfHost.shared.watch(game, router: router)
            }) { selection in
                KyroHomeEventPreview(game: selection.game, detailStore: detailStore) {
                    pendingWatch = selection.game
                    model.event = nil
                }
            }
    }
}

@MainActor @Observable
final class KyroRoomsSearchModel {
    private(set) var games: [KyroSportsGame] = []
    private(set) var podcasts: [PodcastShowOpeningRequest] = []
    private(set) var stations: [KyroRadioStation] = []
    private(set) var isSearching = false
    var opening: PodcastShowOpeningRequest?
    var event: KyroSportsEventSelection?
    @ObservationIgnored private var finished: String?
    @ObservationIgnored private let music = KyroIPTVMusicSearch()

    func isEmpty(_ scope: KyroRoomsSearchScope) -> Bool {
        switch scope {
        case .sports: games.isEmpty
        case .podcasts: podcasts.isEmpty
        case .radio: stations.isEmpty
        }
    }

    /// Runs inside the view's task, so a new query cancels the one before it.
    func search(_ term: String) async {
        guard finished != term else { return }
        finished = nil
        guard term.count >= 2 else {
            games = []; podcasts = []; stations = []
            isSearching = false
            return
        }
        isSearching = true
        do { try await Task.sleep(for: .milliseconds(300)) } catch { return }

        let followed = KyroPodcastLibrary.shared.shows.filter {
            Self.matches([$0.title, $0.publisher], term)
        }.map { PodcastShowOpeningRequest(title: $0.title, artwork: $0.artwork, feed: $0.feed, appleID: nil, fromDirectory: false) }
        let library = KyroRadioLibrary.shared
        let saved = (library.favorites + library.history).map(\.station).filter { $0.matches(term) }
        games = KyroRoomsStore.shows(.sports) ? Self.games(term) : []
        podcasts = KyroRoomsStore.shows(.podcasts) ? followed : []
        stations = KyroRoomsStore.shows(.radio) ? Self.ranked(saved, term) : []

        if KyroRoomsStore.shows(.radio) {
            await music.search(term, in: nil)
            guard !Task.isCancelled else { return }
            stations = Self.ranked(saved + music.results, term)
        }
        do { try await Task.sleep(for: .milliseconds(500)) } catch { return }
        // Both clients cache and space out their requests. A directory that fails leaves the rest.
        async let directory = KyroRoomsStore.shows(.radio)
            ? try? KyroRadioBrowserClient.shared.stations(KyroRadioQuery(text: term, field: .name), offset: 0, limit: 20) : nil
        async let shows = KyroRoomsStore.shows(.podcasts)
            ? try? PodcastDirectory.shared.search(term, country: PodcastRegionStore.shared.storefront) : nil
        let found = await directory ?? []
        guard !Task.isCancelled else { return }
        stations = Self.ranked(saved + music.results + found, term)
        let results = await shows ?? []
        guard !Task.isCancelled else { return }
        let known = Set(followed.compactMap { $0.feed?.absoluteString })
        podcasts = (followed + results.map(\.opening).filter { !known.contains($0.feed?.absoluteString ?? "") })
            .rankedByMatch(term) { $0.title }
        isSearching = false
        finished = term
    }

    /// The games Home already loaded: today, tomorrow and the user's teams.
    private static func games(_ term: String) -> [KyroSportsGame] {
        let host = KyroHomeShelfHost.shared
        var seen = Set<KyroGameID>()
        return (host.followed.games + host.today.games).filter { game in
            matches([game.home.team.fullName, game.away.team.fullName, game.home.team.abbreviation,
                     game.away.team.abbreviation, game.league.displayName, game.tournament ?? "", game.note ?? ""], term)
                && seen.insert(game.id).inserted
        }
    }

    private static func matches(_ fields: [String], _ term: String) -> Bool {
        fields.contains { $0.range(of: term, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }

    private static func ranked(_ stations: [KyroRadioStation], _ term: String) -> [KyroRadioStation] {
        var seen = Set<String>()
        return Array(stations.filter { seen.insert($0.id).inserted }.rankedByMatch(term) { $0.name }.prefix(60))
    }
}
#endif
