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
                ForEach(shown(model.episodes)) { episode in
                    KyroPodcastEpisodeLink(entry: episode) {
                        KyroRoomsSearchRow(title: episode.episode.title, detail: episode.showTitle) {
                            KyroPodcastArtwork(url: episode.artwork, size: 52)
                        }
                    }
                }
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
    let scope: KyroRoomsSearchScope?

    @State private var pendingWatch: KyroSportsGame?
    @State private var detailStore = KyroSportsEventDetailStore()
    @Environment(AppRouter.self) private var router

    func body(content: Content) -> some View {
        let request = isActive ? KyroRoomsSearchModel.Request(term: query.trimmingCharacters(in: .whitespacesAndNewlines), scope: scope) : nil
        content
            .task(id: request) {
                if let request { await model.search(request) } else { model.clearSearch() }
            }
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
    struct Request: Equatable {
        let term: String
        let scope: KyroRoomsSearchScope?
        func includes(_ candidate: KyroRoomsSearchScope) -> Bool { scope == nil || scope == candidate }
    }

    private(set) var games: [KyroSportsGame] = []
    private(set) var podcasts: [PodcastShowOpeningRequest] = []
    private(set) var episodes: [PodcastEntry] = []
    private(set) var stations: [KyroRadioStation] = []
    private(set) var isSearching = false
    var opening: PodcastShowOpeningRequest?
    var event: KyroSportsEventSelection?
    private(set) var activeRequest: Request?
    @ObservationIgnored private var revision = KyroSearchRevision()
    @ObservationIgnored private let music = KyroIPTVMusicSearch()

    func isEmpty(_ scope: KyroRoomsSearchScope) -> Bool {
        switch scope {
        case .sports: games.isEmpty
        case .podcasts: podcasts.isEmpty && episodes.isEmpty
        case .radio: stations.isEmpty
        }
    }

    func clearSearch() {
        _ = revision.advance()
        activeRequest = nil
        games = []; podcasts = []; episodes = []; stations = []
        isSearching = false
    }

    /// Cancellation saves work; the token prevents any late source from
    /// publishing to a different query, including A → B → A.
    func search(_ request: Request) async {
        let token = revision.advance()
        games = []; podcasts = []; episodes = []; stations = []
        activeRequest = request
        let term = request.term
        let normalized = KyroSearchMatch.normalize(term)
        guard !normalized.isEmpty else { isSearching = false; return }
        func isCurrent() -> Bool { !Task.isCancelled && revision.contains(token) }
        isSearching = true
        defer { if revision.contains(token) { isSearching = false } }
        do { try await Task.sleep(for: .milliseconds(300)) } catch { return }
        guard isCurrent() else { return }
        let radio = request.includes(.radio) && KyroRoomsStore.shows(.radio)
        let podcast = request.includes(.podcasts) && KyroRoomsStore.shows(.podcasts)
        async let directory = radio && normalized.count >= 2
            ? try? KyroRadioBrowserClient.shared.stations(KyroRadioQuery(text: term, field: .name), offset: 0, limit: 20) : nil
        async let shows = podcast && normalized.count >= 2
            ? try? PodcastDirectory.shared.search(term, country: PodcastRegionStore.shared.storefront) : nil
        async let iptv = radio && normalized.count >= 2 ? music.findStations(term, in: nil) : []
        games = request.includes(.sports) && KyroRoomsStore.shows(.sports) ? Self.games(term) : []

        let library = KyroPodcastLibrary.shared
        let followed = podcast ? library.shows : []
        let requests = followed.map {
            (PodcastShowOpeningRequest(title: $0.title, artwork: $0.artwork, feed: $0.feed, appleID: nil, fromDirectory: false), $0.publisher)
        }
        func rankShows(_ results: [PodcastShowOpeningRequest]) -> [PodcastShowOpeningRequest] {
            var seen = Set<String>()
            return (requests + results.map { ($0, "") }).rankedByRelevance {
                KyroSearchMatch.relevance(title: $0.0.title, metadata: [$0.1], normalized: normalized)
            }.compactMap { row in
                let key = row.0.feed?.absoluteString ?? row.0.appleID ?? row.0.title
                return seen.insert(key).inserted ? row.0 : nil
            }
        }
        podcasts = rankShows([])
        if podcast {
            let snapshots = followed.map { ($0, library.episodes[$0.id] ?? []) }
            let worker = Task.detached(priority: .userInitiated) {
                snapshots.lazy.flatMap { show, entries in entries.lazy.map { PodcastEntry($0, show: show) } }
                    .rankedByRelevance {
                        guard !Task.isCancelled else { return .none }
                        return KyroSearchMatch.relevance(title: $0.episode.title, normalized: normalized)
                    }.prefix(60).map { $0 }
            }
            let found = await withTaskCancellationHandler { await worker.value } onCancel: { worker.cancel() }
            if isCurrent() { episodes = found }
        }
        if radio {
            await KyroRadioCustomSources.shared.hydrate(refresh: false)
            guard isCurrent() else { return }
            let musicLibrary = KyroIPTVMusicLibrary.shared
            let saved = musicLibrary.unifiedFavorites.map(\.station) + musicLibrary.combinedRecentStations
            let local = KyroRadioCustomSources.shared.stations + saved
            let found = await Self.rankedStations(local, normalized)
            guard isCurrent() else { return }
            stations = found
            let combined = await Self.rankedStations(found + (await iptv) + (await directory ?? []), normalized)
            guard isCurrent() else { return }
            stations = combined
        }
        let results = await shows ?? []
        guard isCurrent() else { return }
        podcasts = rankShows(results.map(\.opening))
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

    private static func rankedStations(_ stations: [KyroRadioStation], _ term: String) async -> [KyroRadioStation] {
        let worker = Task.detached(priority: .userInitiated) {
            let ranked = stations.rankedByRelevance { station in
                guard !Task.isCancelled else { return .none }
                return KyroSearchMatch.relevance(title: KyroRadioStationPresentation.title(station),
                    alternateTitles: [station.name], metadata: [station.librarySourceName, station.location] + station.tags,
                    normalized: term)
            }
            var seen = Set<String>()
            return Array(ranked.lazy.filter { seen.insert($0.id).inserted }.prefix(60))
        }
        return await withTaskCancellationHandler { await worker.value } onCancel: { worker.cancel() }
    }
}
#endif
