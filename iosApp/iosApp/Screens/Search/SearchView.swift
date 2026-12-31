import SwiftUI

/// Full-screen unified search. One query fans out into independent Silo and Live TV sections.
struct SearchView: View {
    @State private var coordinator: UnifiedSearchCoordinator
    @State private var selectedFilter: UnifiedSearchFilter = .all
    @State private var liveTVVisibleLimit = UnifiedSearchResultsSection.combinedPreviewLimit
    @State private var programVisibleLimit = UnifiedSearchResultsSection.combinedPreviewLimit
    #if os(iOS)
    /// The program whose Guide detail sheet is up, resolved at tap time.
    @State private var programDetail: SearchProgramDetail?
    /// Set by the sheet's Watch button; played only after the sheet has gone and the program is
    /// resolved again, so a guide change while the sheet was up can never start a stale channel.
    @State private var pendingProgramWatch: UnifiedProgramSearchResult?
    @State private var programDetailInvalidated = false
    @State private var isProgramUnavailable = false
    #endif
    @State private var liveTVService: LiveTVService
    @State private var serverRegistry = ServerRegistry.shared
    @Environment(AppRouter.self) private var router
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale
    #if os(iOS)
    @FocusState private var isSearchFieldFocused: Bool
    /// Design Lab: sports, podcasts or radio alone, in Rooms.
    @State private var roomsScope: KyroRoomsSearchScope?
    @State private var roomsSearch = KyroRoomsSearchModel()
    @State private var sidebar = KyroSidebarStore.shared
    #endif
    private let usesTVTopMenuInset: Bool
    private let usesInlineSearchField: Bool
    /// Whether this screen lists TV programs: iPhone and iPad only, and off for a "before" capture.
    private let showsPrograms: Bool
    /// A query handed over by Siri. Search replaces whatever the field held
    /// with it, then clears it so no later Search picks it up again.
    @Binding private var seededQuery: AppRouter.SearchRequest?

    private var siloAdapter: UnifiedSearchSiloAdapter {
        coordinator.silo as! UnifiedSearchSiloAdapter
    }
    private var viewModel: SearchViewModel { siloAdapter.searchModel }
    private var requestsViewModel: RequestSearchSectionViewModel { siloAdapter.requestSearchModel }

    @MainActor
    init(
        usesTVTopMenuInset: Bool = true,
        seededQuery: Binding<AppRouter.SearchRequest?> = .constant(nil),
        liveTVService: LiveTVService? = nil,
        programSearchEnabled: Bool = true,
        retainedCoordinator: UnifiedSearchCoordinator? = nil,
        usesInlineSearchField: Bool = false
    ) {
        let liveTVService = liveTVService ?? LiveTVService.shared
        _coordinator = State(initialValue: retainedCoordinator ?? Self.makeCoordinator(
            liveTVService: liveTVService, programSearchEnabled: programSearchEnabled))
        self.usesTVTopMenuInset = usesTVTopMenuInset
        self.usesInlineSearchField = usesInlineSearchField
        #if os(iOS)
        self.showsPrograms = programSearchEnabled
        #else
        self.showsPrograms = false
        #endif
        self._seededQuery = seededQuery
        self._liveTVService = State(initialValue: liveTVService)
    }

    @MainActor
    static func makeCoordinator(liveTVService: LiveTVService, programSearchEnabled: Bool) -> UnifiedSearchCoordinator {
        #if os(iOS)
        let usesTitleRelevance = true
        #else
        let usesTitleRelevance = false
        #endif
        let searchModel = SearchViewModel(includesPeople: true, includesEpisodes: true, usesTitleRelevance: usesTitleRelevance)
        // The unified search has only All / Movies & TV / Live TV filters. Its Silo scope is video
        // with episodes, not audiobooks, regardless of the device's optional audiobook tab.
        searchModel.audiobooksEnabled = false
        let requestModel = RequestSearchSectionViewModel(usesTitleRelevance: usesTitleRelevance)
        // TV program search is shown on iPhone and iPad only; elsewhere it never runs.
        #if os(iOS)
        let programs: UnifiedSearchProgramSource? = programSearchEnabled ? .live(service: liveTVService) : nil
        #else
        let programs: UnifiedSearchProgramSource? = nil
        #endif
        return UnifiedSearchCoordinator(
            silo: UnifiedSearchSiloAdapter(searchModel: searchModel,
                                           requestSearchModel: requestModel),
            catalogSnapshot: { liveTVService.unifiedSearchCatalogSnapshot() },
            liveTVSource: .live(service: liveTVService),
            programs: programs
        )
    }

    var body: some View {
        ScrollView {
            VStack(spacing: KyroLayout.padding) {
                if shouldShowFilters {
                    filterControl
                    #if os(tvOS)
                        .padding(.horizontal, KyroLayout.padding)
                        // The picker is a centered 760pt pill inside a 1600pt column.
                        .frame(maxWidth: .infinity)
                        .focusSection()
                    #elseif os(macOS)
                        .padding(.horizontal, KyroLayout.padding)
                    #endif
                }
                content
            }
            .padding(.horizontal, KyroLayout.padding)
            #if os(tvOS)
            .padding(.top, usesTVTopMenuInset ? TVTopMenuLayout.contentTopInset : KyroLayout.padding)
            #else
            .padding(.top, KyroLayout.smallPadding)
            #endif
#if os(tvOS)
            .kyroFormWidth(tvSearchContentWidth)
#endif
        }
        #if os(iOS)
        .kyroRememberRootScroll()
        .scrollDismissesKeyboard(.interactively)
        .scrollBounceBehavior(.always)
        .contentShape(Rectangle())
        .simultaneousGesture(TapGesture().onEnded { isSearchFieldFocused = false })
        #endif
        #if os(tvOS)
        .tvCatalogGridWidthFitting()
        .safeAreaPadding(.horizontal, tvSearchSafeHorizontalPadding)
        // Search opens with no navigation bar, but popping a title or box
        // set off the stack brings the bar back with a "Search" title that
        // sits over the field and stays put while the results scroll.
        // Hiding the bar keeps the page as it first opened.
        .toolbar(.hidden, for: .navigationBar)
        #elseif os(macOS)
        .kyroPageBackground(feature: true)
        #endif
        .navigationTitle(Text(.searchTitle))
        .kyroNavigationTitleDisplayMode(.inline)
        .kyroToolbarColorSchemeDark()
        .kyroNavigationBarSurfaceBackground()
        #if os(iOS)
        .modifier(SearchFieldPlacement(query: searchText, usesInlineField: usesInlineSearchField,
                                       focus: $isSearchFieldFocused))
        // One themed backdrop behind the header, pinned field and results.
        // Applied inside the placement it covered only the results, so the
        // header and field band showed the charcoal window behind them.
        .kyroPageBackground(feature: true)
        .onSubmit(of: .search) { isSearchFieldFocused = false }
        .toolbar {
            if isSearchFieldFocused && !usesInlineSearchField {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { isSearchFieldFocused = false }
                        .accessibilityLabel("Dismiss search keyboard")
                }
            }
        }
        .onChange(of: sidebar.isOpen) { _, isOpening in
            if isOpening { isSearchFieldFocused = false }
        }
        .onChange(of: router.presentedItemDetail != nil) { _, isPresented in
            // On iPad the detail sheet leaves Search on screen, so the field
            // stays first responder under it and its keyboard returns over the sheet.
            if isPresented { isSearchFieldFocused = false }
        }
        #else
        .kyroSearchable(text: searchText, prompt: "Search movies, series, and live TV...")
        #endif
        .task(id: seededQuery?.id) {
            guard let seed = seededQuery else { return }
            selectedFilter = .all
            #if os(iOS)
            roomsScope = nil
            #endif
            searchText.wrappedValue = seed.query
            seededQuery = nil
        }
        .onAppear {
            coordinator.synchronizeSiloIdentity(restartSearch: false)
            coordinator.resumeAfterDismissalIfNeeded()
            Task { await coordinator.catalogDidChange() }
        }
        .onDisappear {
            #if os(iOS)
            isSearchFieldFocused = false
            #endif
            coordinator.cancelForDismissal()
        }
        .onChange(of: router.authState) { _, _ in
            coordinator.synchronizeSiloIdentity()
        }
        .onChange(of: serverRegistry.activeServerId) { _, _ in
            coordinator.synchronizeSiloIdentity()
        }
        .onChange(of: liveTVService.selectedProviderID) { _, _ in
            Task { await coordinator.catalogDidChange() }
        }
        .onChange(of: liveTVService.channelCatalogRevision) { _, _ in
            Task { await coordinator.catalogDidChange() }
        }
        // A new, removed or refreshed guide, or a change in its freshness or loading, drops finished
        // program results at once and searches again; an unchanged guide reuses its index.
        .onChange(of: liveTVService.guideGenerations) { _, _ in
            Task { await coordinator.catalogDidChange() }
        }
        .onChange(of: liveTVService.isGuideStale) { _, _ in
            Task { await coordinator.catalogDidChange() }
        }
        .onChange(of: liveTVService.isGuideLoading) { _, _ in
            Task { await coordinator.catalogDidChange() }
        }
        #if os(iOS)
        .sheet(item: $programDetail, onDismiss: programDetailDismissed) { item in
            LiveTVProgramDetailView(detail: item.detail) {
                pendingProgramWatch = item.result
                programDetail = nil
            }
        }
        .onChange(of: coordinator.programResults) { _, results in
            // The guide or catalog changed under an open detail sheet: close it, then explain.
            guard let item = programDetail, !results.contains(where: { $0.id == item.result.id }) else { return }
            pendingProgramWatch = nil
            programDetailInvalidated = true
            programDetail = nil
        }
        .alert("Program Unavailable", isPresented: $isProgramUnavailable) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The TV guide changed, so this listing is no longer current. Check the updated results.")
        }
        #endif
    }

    private var searchText: Binding<String> {
        Binding(
            get: { viewModel.query },
            set: { value in
                viewModel.query = value
                liveTVVisibleLimit = UnifiedSearchResultsSection.combinedPreviewLimit
                programVisibleLimit = UnifiedSearchResultsSection.combinedPreviewLimit
                coordinator.onQueryChanged(value)
            }
        )
    }

    private var shouldShowFilters: Bool {
        !viewModel.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    @ViewBuilder
    private var filterControl: some View {
        #if os(iOS)
        if KyroRoomsStore.isActive {
            KyroRoomsSearchFilters(filter: $selectedFilter, scope: $roomsScope)
        } else {
            filterMenu
        }
        #else
        Picker("Search filter", selection: $selectedFilter) {
            ForEach(UnifiedSearchFilter.allCases) { filter in
                Text(filter.title).tag(filter)
            }
        }
        .pickerStyle(.segmented)
#if os(tvOS)
        .kyroFormWidth(tvFilterWidth)
#endif
        #endif
    }

    #if os(iOS)
    private var filterMenu: some View {
        Menu {
            ForEach(UnifiedSearchFilter.allCases) { filter in
                Button {
                    selectedFilter = filter
                } label: {
                    if selectedFilter == filter {
                        Label(filter.title, systemImage: "checkmark")
                    } else {
                        Text(filter.title)
                    }
                }
                .accessibilityAddTraits(selectedFilter == filter ? .isSelected : [])
            }
        } label: {
            HStack(spacing: 6) {
                Text(selectedFilter.title)
                    .font(.kyroBody)
                    .lineLimit(1)
                Image(systemName: "chevron.down")
                    .font(.caption)
                    .bold()
                    .imageScale(.small)
            }
            .foregroundStyle(Color.kyroOnSurface)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(Capsule().fill(Color.kyroChromeRestingFill))
            .overlay(Capsule().strokeBorder(Color.kyroChromeRestingBorder, lineWidth: 1))
            .contentShape(Capsule())
        }
        .menuOrder(.fixed)
        .accessibilityLabel("Search filter")
        .accessibilityValue(selectedFilter.title)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    #endif

    /// Which of the two unified sections show. Rooms leaves out hidden features, and both while a
    /// filter of its own is on.
    private func shows(_ filter: UnifiedSearchFilter) -> Bool {
        #if os(iOS)
        if roomsScope != nil || !KyroRoomsSearchFilters.shows(filter) { return false }
        #endif
        return filter == .moviesAndTV ? selectedFilter.showsMoviesAndTV : selectedFilter.showsLiveTV
    }

    private var emptySubtitle: String {
        #if os(iOS)
        if KyroRoomsStore.isActive { return "Movies, series, people, channels, games, podcasts and radio" }
        #endif
        return "Find movies, series, people, and live TV"
    }

    @ViewBuilder
    private var content: some View {
        #if os(iOS)
        if KyroRoomsStore.isActive {
            Group { if shouldShowFilters { roomsContent } else { standardContent } }
                .modifier(KyroRoomsSearchHost(model: roomsSearch, query: viewModel.query,
                                              isActive: selectedFilter == .all, scope: roomsScope))
        } else {
            standardContent
        }
        #else
        standardContent
        #endif
    }

    #if os(iOS)
    // MARK: - Rooms results

    /// Each kind of result under its own heading, with the closest matches of any kind first. A kind
    /// with nothing to show takes no space while everything is listed.
    private var roomsContent: some View {
        VStack(alignment: .leading, spacing: KyroLayout.largePadding) {
            if let roomsScope {
                if roomsResultsCurrent {
                    KyroRoomsSearchSection(item: roomsScope, model: roomsSearch, isPreview: false)
                } else {
                    ProgressView().frame(maxWidth: .infinity, minHeight: 80)
                }
            } else if selectedFilter != .all {
                if shows(.moviesAndTV) { moviesAndTVSection }
                if shows(.liveTV) { liveTVSection }
                if showsPrograms, shows(.liveTV), !liveTVService.providers.isEmpty { programSection }
            } else {
                let groups = roomsGroups
                roomsTopResults
                ForEach(groups) { roomsSection($0) }
                if roomsIsSearching {
                    ProgressView().tint(KyroTheme.accentInk).frame(maxWidth: .infinity, minHeight: 80)
                } else if groups.isEmpty {
                    EmptyStateView(icon: "magnifyingglass", title: "No results", subtitle: "Try a different search term")
                }
            }
        }
    }

    private var roomsIsSearching: Bool {
        !roomsResultsCurrent || roomsSearch.isSearching || [coordinator.siloState, coordinator.liveTVState, coordinator.programState]
            .contains { $0.phase == .debouncing || $0.phase == .loading }
    }

    private var roomsResultsCurrent: Bool {
        roomsSearch.activeRequest == .init(term: viewModel.query.trimmingCharacters(in: .whitespacesAndNewlines), scope: roomsScope)
    }

    private var roomsGroups: [KyroSearchGroup] {
        let term = KyroSearchMatch.normalize(viewModel.query)
        var matches: [KyroSearchGroup: KyroSearchMatch] = [:]
        func add(_ group: KyroSearchGroup, _ titles: some Collection<String>) {
            if !titles.isEmpty { matches[group] = KyroSearchMatch.best(titles.prefix(12), normalized: term) }
        }
        func failed(_ status: UnifiedSearchSourceStatus) -> Bool { status.phase == .failed || status.phase == .partialFailure }
        if shows(.moviesAndTV) {
            if failed(coordinator.siloState) { matches[.titles] = KyroSearchMatch.none }
            if coordinator.isSiloIdentityCurrent {
                // Meilisearch already ranked titles; pin the group at `.word` so
                // cast/keyword/year hits stay visible while exact channels can still lead.
                if viewModel.usesServerTitleOrder {
                    if !viewModel.results.isEmpty || !viewModel.people.isEmpty
                        || !requestsViewModel.results.isEmpty || viewModel.hasMore {
                        matches[.titles] = .word
                    }
                } else {
                    add(.titles, viewModel.results.prefix(12).map(\.title) + viewModel.people.map(\.name))
                    if matches[.titles] == nil, !requestsViewModel.results.isEmpty || viewModel.hasMore {
                        matches[.titles] = KyroSearchMatch.none
                    }
                }
            }
        }
        if shows(.liveTV) {
            if failed(coordinator.liveTVState) { matches[.channels] = KyroSearchMatch.none }
            add(.channels, coordinator.liveTVResults.prefix(12).map(\.name))
            if showsPrograms { add(.programs, coordinator.programResults.prefix(12).map(\.title)) }
        }
        if roomsResultsCurrent, KyroRoomsStore.shows(.sports) {
            add(.sports, roomsSearch.games.prefix(12).flatMap { [$0.home.team.fullName, $0.away.team.fullName] })
        }
        if roomsResultsCurrent, KyroRoomsStore.shows(.podcasts) {
            add(.podcasts, roomsSearch.podcasts.prefix(12).map(\.title) + roomsSearch.episodes.prefix(12).map(\.episode.title))
        }
        if roomsResultsCurrent, KyroRoomsStore.shows(.radio) { add(.radio, roomsSearch.stations.prefix(12).map(\.name)) }
        return KyroSearchGroup.ordered(matches)
    }

    @ViewBuilder
    private func roomsSection(_ group: KyroSearchGroup) -> some View {
        switch group {
        case .titles: moviesAndTVSection
        case .channels: liveTVSection
        case .programs: programSection
        case .sports: KyroRoomsSearchSection(item: .sports, model: roomsSearch, isPreview: true)
        case .podcasts: KyroRoomsSearchSection(item: .podcasts, model: roomsSearch, isPreview: true)
        case .radio: KyroRoomsSearchSection(item: .radio, model: roomsSearch, isPreview: true)
        }
    }

    private enum RoomsTopResult: Identifiable {
        case title(KyroMediaItem), channel(UnifiedLiveTVSearchResult), podcast(PodcastShowOpeningRequest),
             episode(PodcastEntry), station(KyroRadioStation)

        var id: String {
            switch self {
            case .title(let item): "title-\(item.id.rawValue)"
            case .channel(let channel): "channel-\(channel.id)"
            case .podcast(let podcast): "podcast-\(podcast.feed?.absoluteString ?? podcast.title)"
            case .episode(let episode): "podcast-episode-\(episode.id)"
            case .station(let station): "station-\(station.id)"
            }
        }

        var name: String {
            switch self {
            case .title(let item): item.title
            case .channel(let channel): channel.name
            case .podcast(let podcast): podcast.title
            case .episode(let episode): episode.episode.title
            case .station(let station): station.name
            }
        }
    }

    /// The closest matches of any kind, from the results already loaded.
    private var topResults: [RoomsTopResult] {
        let term = KyroSearchMatch.normalize(viewModel.query)
        func strongest(_ results: [RoomsTopResult]) -> [RoomsTopResult] {
            Array(results.filter { KyroSearchMatch($0.name, normalized: term).isStrong }
                .rankedByMatch(term, title: \.name).prefix(2))
        }
        let titles = shows(.moviesAndTV) && coordinator.isSiloIdentityCurrent ? viewModel.results.prefix(12).map(RoomsTopResult.title) : []
        let podcasts = roomsResultsCurrent && KyroRoomsStore.shows(.podcasts)
            ? roomsSearch.podcasts.prefix(12).map(RoomsTopResult.podcast) + roomsSearch.episodes.prefix(12).map(RoomsTopResult.episode)
            : []
        // Channels arrive in the Live TV tab's order (`LiveTVChannelRelevance`): keep it, so the
        // network leads its event feeds here too.
        let channels = shows(.liveTV)
            ? coordinator.liveTVResults.prefix(12).strongMatchesInSourceOrder(term, title: \.name, limit: 2)
                .map(RoomsTopResult.channel)
            : []
        let stations = roomsResultsCurrent && KyroRoomsStore.shows(.radio) ? roomsSearch.stations.prefix(12).map(RoomsTopResult.station) : []
        func isChannel(_ result: RoomsTopResult) -> Bool {
            if case .channel = result { true } else { false }
        }
        // Meilisearch title hits may be cast/keyword/year matches with a weak
        // local title score; keep the server's first two, then strong local hits.
        if viewModel.usesServerTitleOrder {
            let titleHits = Array(titles.prefix(2))
            let local = strongest(podcasts) + channels + strongest(stations)
            return Array((titleHits + local.rankedByMatch(term, title: \.name, keepingSourceOrder: isChannel)).prefix(4))
        }
        return Array((strongest(titles) + strongest(podcasts) + channels + strongest(stations))
            .rankedByMatch(term, title: \.name, keepingSourceOrder: isChannel).prefix(4))
    }

    @ViewBuilder
    private var roomsTopResults: some View {
        let results = topResults
        if !results.isEmpty {
            VStack(alignment: .leading, spacing: KyroLayout.smallPadding) {
                sectionHeader(title: "Top Results", count: 0, showsSeeAll: false, seeAll: {})
                ForEach(results) { result in
                    switch result {
                    case .title(let item):
                        Button { router.navigate(to: .itemDetail(contentId: item.id.rawValue)) } label: {
                            KyroRoomsSearchRow(title: item.title, detail: titleDetail(item)) {
                                AsyncImageView(url: item.posterURLString, targetSize: CGSize(width: 52, height: 78),
                                               contentMode: .fill, placeholderStyle: .surface, placeholderSymbol: "film")
                                    .frame(width: 52, height: 78)
                                    .clipShape(.rect(cornerRadius: 6))
                            }
                        }
                        .buttonStyle(.plain)
                    case .channel(let channel): liveTVResultRow(channel)
                    case .podcast(let podcast): KyroRoomsSearchPodcastRow(podcast: podcast, model: roomsSearch)
                    case .episode(let episode):
                        KyroPodcastEpisodeLink(entry: episode) {
                            KyroRoomsSearchRow(title: episode.episode.title, detail: episode.showTitle) {
                                KyroPodcastArtwork(url: episode.artwork, size: 52)
                            }
                        }
                    case .station(let station):
                        KyroRadioStationRow(station: station).kyroRadioContext("Search", roomsSearch.stations)
                    }
                }
            }
        }
    }

    private func titleDetail(_ item: KyroMediaItem) -> String {
        let kind = switch item.kind {
        case .movie: "Movie"
        case .episode: item.subtitle ?? "Episode"
        default: "Series"
        }
        return item.year.map { "\(kind) · \(String($0))" } ?? kind
    }
    #endif

    @ViewBuilder
    private var standardContent: some View {
        if !shouldShowFilters {
            VStack {
                Spacer(minLength: 80)
                EmptyStateView(
                    icon: "magnifyingglass",
                    title: "Search \(AppBrand.name)",
                    subtitle: emptySubtitle
                )
            }
        } else {
            VStack(alignment: .leading, spacing: KyroLayout.padding) {
                if shows(.moviesAndTV) { moviesAndTVSection }
                if shows(.liveTV) { liveTVSection }
                #if os(iOS)
                // Without a provider the channel section already says so; programs stay out of the way.
                if showsPrograms, shows(.liveTV), !liveTVService.providers.isEmpty { programSection }
                #endif
            }
        }
    }

    private var moviesAndTVSection: some View {
        let isCombined = selectedFilter == .all
        let visibleItems = isCombined ? Array(viewModel.results.prefix(6)) : viewModel.results
        // Estimated Meili totals must not invent a See All affordance.
        let hasMoreTitles = viewModel.hasMore
            || (viewModel.totalExact && viewModel.total > visibleItems.count)
        let contentCount = viewModel.results.count + viewModel.people.count + requestsViewModel.results.count

        return VStack(alignment: .leading, spacing: KyroLayout.padding) {
            sectionHeader(
                title: "Movies & TV",
                count: coordinator.isSiloIdentityCurrent ? coordinator.siloState.resultCount : 0,
                showsSeeAll: isCombined && hasMoreTitles,
                seeAll: { selectedFilter = UnifiedSearchFilter.all.seeAllFilter(for: .moviesAndTV) }
            )

            if !coordinator.isSiloIdentityCurrent {
                sourceMessage("Updating Silo results for this profile…", symbol: "arrow.clockwise")
            } else {
                #if !os(iOS)
                if !viewModel.people.isEmpty { peopleSection }
                #endif
                if !visibleItems.isEmpty {
                    titleResults(items: visibleItems, showsPagination: !isCombined)
                } else if !isCombined, viewModel.hasMore, !viewModel.isSearching {
                    Button("Search next page") { Task { await coordinator.loadMoreSilo() } }
                }
                #if os(iOS)
                if !viewModel.people.isEmpty { peopleSection }
                #endif
                if !requestsViewModel.results.isEmpty {
                    RequestSearchSectionView(viewModel: requestsViewModel)
                }
                if contentCount == 0, !viewModel.hasMore || viewModel.isSearching {
                    siloEmptyOrStatus
                } else if coordinator.siloState.phase == .partialFailure,
                          let message = coordinator.siloState.message {
                    sourceMessage(message, symbol: "exclamationmark.triangle")
                }
            }
        }
    }

    @ViewBuilder
    private var siloEmptyOrStatus: some View {
        switch coordinator.siloState.phase {
        case .debouncing, .loading:
            searchLoading
        case .failed, .partialFailure:
            if let error = viewModel.error {
                ErrorView(state: error, onRetry: { coordinator.retrySilo() })
            } else {
                sourceMessage(coordinator.siloState.message ?? "Silo search failed.",
                             symbol: "exclamationmark.triangle", retry: coordinator.retrySilo)
            }
        case .unavailable:
            sourceMessage(coordinator.siloState.message ?? "Silo search is unavailable.",
                         symbol: "person.crop.circle")
        case .loaded:
            EmptyStateView(icon: "magnifyingglass", title: "No Movies & TV results",
                           subtitle: "Try a different search term")
        case .idle:
            EmptyView()
        }
    }

    private var liveTVSection: some View {
        let isCombined = selectedFilter == .all
        let count = coordinator.liveTVResults.count
        let visibleLimit = isCombined ? UnifiedSearchResultsSection.combinedPreviewLimit : liveTVVisibleLimit
        let visibleResults = Array(coordinator.liveTVResults.prefix(visibleLimit))
        let hasMore = UnifiedSearchResultsSection.hasAdditionalResults(total: count, visible: visibleResults.count)
        let catalogIsCurrent = coordinator.isLiveTVCatalogCurrent(
            providerID: liveTVService.selectedProviderID,
            revision: liveTVService.channelCatalogRevision
        )

        return VStack(alignment: .leading, spacing: KyroLayout.smallPadding) {
            sectionHeader(
                title: UnifiedProgramSearchPresentation.sectionTitle(.liveTV, filter: selectedFilter),
                count: catalogIsCurrent ? coordinator.liveTVState.resultCount : 0,
                showsSeeAll: isCombined && hasMore,
                seeAll: {
                    selectedFilter = UnifiedSearchFilter.all.seeAllFilter(for: .liveTV)
                    liveTVVisibleLimit = min(UnifiedSearchResultsSection.liveTVPageSize, count)
                }
            )

            if !catalogIsCurrent {
                sourceMessage("Updating channels…", symbol: "arrow.clockwise")
            } else if !visibleResults.isEmpty {
                LazyVStack(spacing: KyroLayout.smallPadding) {
                    ForEach(visibleResults) { result in
                        liveTVResultRow(result)
                    }
                }
                if !isCombined && hasMore {
                    Button("Load More Channels") {
                        liveTVVisibleLimit = UnifiedSearchResultsSection.nextVisibleLimit(
                            current: liveTVVisibleLimit,
                            total: count
                        )
                    }
                    .font(.kyroBody.weight(.semibold))
                    .foregroundStyle(KyroTheme.accentInk)
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
            } else {
                liveTVEmptyOrStatus
            }
        }
    }

    @ViewBuilder
    private var liveTVEmptyOrStatus: some View {
        switch coordinator.liveTVState.phase {
        case .debouncing, .loading:
            HStack(spacing: 10) {
                ProgressView().tint(KyroTheme.accentInk)
                Text("Searching Live TV…").font(.kyroBody).foregroundStyle(Color.kyroSecondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, KyroLayout.smallPadding)
        case .failed, .partialFailure:
            sourceMessage(coordinator.liveTVState.message ?? "Live TV search failed.",
                          symbol: "exclamationmark.triangle", retry: coordinator.retryLiveTV)
        case .unavailable:
            sourceMessage(coordinator.liveTVState.message ?? "Live TV is unavailable.",
                          symbol: "dot.radiowaves.left.and.right")
        case .loaded:
            Text("No Live TV results")
                .font(.kyroBody)
                .foregroundStyle(Color.kyroSecondaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, KyroLayout.smallPadding)
        case .idle:
            EmptyView()
        }
    }

    private func sectionHeader(title: String, count: Int, showsSeeAll: Bool,
                               seeAll: @escaping () -> Void) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(title)
                .font(.kyroHeadline)
                .foregroundStyle(Color.kyroOnSurface)
            if count > 0 {
                Text("\(count)")
                    .font(.kyroCaption)
                    .foregroundStyle(Color.kyroSecondaryText)
            }
            Spacer(minLength: 8)
            if showsSeeAll {
                Button("See All", action: seeAll)
                    .font(.kyroBody.weight(.semibold))
                    .foregroundStyle(KyroTheme.accentInk)
                    .accessibilityHint("Show all \(title) search results")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sourceMessage(_ message: String, symbol: String,
                               retry: (() -> Void)? = nil) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(Color.kyroSecondaryText)
            Text(message)
                .font(.kyroBody)
                .foregroundStyle(Color.kyroSecondaryText)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let retry {
                Button("Retry", action: retry)
                    .font(.kyroBody.weight(.semibold))
                    .foregroundStyle(KyroTheme.accentInk)
            }
        }
        .padding(.vertical, KyroLayout.smallPadding)
    }

    private func liveTVResultRow(_ result: UnifiedLiveTVSearchResult) -> some View {
        Button {
            openLiveTVResult(result)
        } label: {
            HStack(spacing: 12) {
                liveTVLogo(result.logoURL)
                VStack(alignment: .leading, spacing: 4) {
                    Text(result.name)
                        .font(.kyroBody.weight(.semibold))
                        .foregroundStyle(Color.kyroOnSurface)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text(result.category.isEmpty ? "Uncategorized" : result.category)
                            .font(.kyroCaption)
                            .foregroundStyle(Color.kyroSecondaryText)
                            .lineLimit(1)
                        Text("LIVE TV")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .foregroundStyle(KyroTheme.accentInk)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(KyroTheme.accentInk.opacity(0.12), in: Capsule())
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "play.fill")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(KyroTheme.accentInk)
            }
            .padding(.horizontal, KyroLayout.smallPadding)
            .padding(.vertical, 8)
            .contentShape(RoundedRectangle(cornerRadius: 12))
            .background(Color.kyroSurfaceElevated.opacity(0.45),
                        in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Play Live TV channel \(result.name), \(result.category)")
    }

    /// A channel's logo (credential-free URL) or the Live TV placeholder; shared by channel and program rows.
    @ViewBuilder
    private func liveTVLogo(_ logoURL: URL?) -> some View {
        if let logoURL {
            AsyncImageView(url: logoURL.absoluteString,
                           targetSize: CGSize(width: 56, height: 42),
                           contentMode: .fit, placeholderStyle: .surface,
                           placeholderSymbol: "tv")
                .frame(width: 56, height: 42)
        } else {
            Image(systemName: "tv")
                .font(.title3)
                .foregroundStyle(KyroTheme.accentInk)
                .frame(width: 56, height: 42)
                .background(Color.kyroSurfaceElevated, in: RoundedRectangle(cornerRadius: 8))
        }
    }

    private func openLiveTVResult(_ result: UnifiedLiveTVSearchResult) {
        Task { @MainActor in
            guard let channel = await coordinator.resolveChannel(for: result),
                  liveTVService.canPlay(channel) else {
                await coordinator.catalogDidChange()
                return
            }
            playLiveTVChannel(channel)
        }
    }

    /// The one playback entry from Search, for channel results and a program's Watch action.
    private func playLiveTVChannel(_ channel: LiveTVChannel) {
        #if os(iOS)
        if KyroUnifiedNavigation.isActive {
            liveTVService.choose(channel, from: .shell)
        } else {
            // Classic navigation owns its Live TV player cover on the list presenter.
            // Selecting first is safe: the pushed Live TV surface observes the shared presentation.
            liveTVService.choose(channel, from: .list)
            KyroLiveTVEntry.open(router: router)
        }
        #else
        liveTVService.choose(channel, from: .list)
        KyroLiveTVEntry.open(router: router)
        #endif
    }

    #if os(iOS)
    // MARK: - TV programs

    /// Programs after channels, never mixed in. Status, the ended-program cut-off and the header
    /// count follow the clock each minute; the coordinator and index are not touched by the tick.
    private var programSection: some View {
        TimelineView(.everyMinute) { context in
            programSectionContent(now: context.date)
        }
    }

    private func programSectionContent(now: Date) -> some View {
        let isCombined = selectedFilter == .all
        let available = UnifiedProgramSearchPresentation.visible(coordinator.programResults, at: now)
        let limit = isCombined ? UnifiedSearchResultsSection.combinedPreviewLimit : programVisibleLimit
        let shown = Array(available.prefix(limit))
        let hasMore = UnifiedSearchResultsSection.hasAdditionalResults(total: available.count, visible: shown.count)
        let title = UnifiedProgramSearchPresentation.sectionTitle(.programs, filter: selectedFilter)

        return VStack(alignment: .leading, spacing: KyroLayout.smallPadding) {
            sectionHeader(
                title: title,
                count: available.count,
                showsSeeAll: isCombined && hasMore,
                seeAll: {
                    selectedFilter = UnifiedSearchFilter.all.seeAllFilter(for: .programs)
                    programVisibleLimit = min(UnifiedSearchResultsSection.liveTVPageSize, available.count)
                }
            )

            if !shown.isEmpty {
                LazyVStack(spacing: KyroLayout.smallPadding) {
                    ForEach(shown) { result in
                        programResultRow(result, now: now)
                    }
                }
                if !isCombined && hasMore {
                    Button("Load More Programs") {
                        programVisibleLimit = UnifiedSearchResultsSection.nextVisibleLimit(
                            current: programVisibleLimit,
                            total: available.count
                        )
                    }
                    .font(.kyroBody.weight(.semibold))
                    .foregroundStyle(KyroTheme.accentInk)
                    .frame(maxWidth: .infinity, minHeight: 44)
                }
            } else {
                programEmptyOrStatus
            }
        }
    }

    @ViewBuilder
    private var programEmptyOrStatus: some View {
        let status = coordinator.programState
        if let message = UnifiedProgramSearchPresentation.emptyMessage(for: status) {
            switch status.phase {
            case .debouncing, .loading:
                HStack(spacing: 10) {
                    ProgressView().tint(KyroTheme.accentInk)
                    Text(message.text).font(.kyroBody).foregroundStyle(Color.kyroSecondaryText)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, KyroLayout.smallPadding)
            case .failed, .partialFailure:
                sourceMessage(message.text, symbol: message.symbol, retry: coordinator.retryPrograms)
            default:
                sourceMessage(message.text, symbol: message.symbol)
            }
        }
    }

    private func programResultRow(_ result: UnifiedProgramSearchResult, now: Date) -> some View {
        let state = UnifiedProgramSearchPresentation.state(of: result, at: now)
        let statusTint = state == .live ? KyroTheme.accentInk : Color.kyroSecondaryText
        return Button {
            openProgramResult(result)
        } label: {
            HStack(spacing: 12) {
                liveTVLogo(result.logoURL)
                VStack(alignment: .leading, spacing: 3) {
                    Text(result.title)
                        .font(.kyroBody.weight(.semibold))
                        .foregroundStyle(Color.kyroOnSurface)
                        .lineLimit(1)
                    if let subtitle = result.subtitle {
                        Text(subtitle)
                            .font(.kyroCaption)
                            .foregroundStyle(Color.kyroSecondaryText)
                            .lineLimit(1)
                    }
                    Text(result.channelName)
                        .font(.kyroCaption)
                        .foregroundStyle(Color.kyroSecondaryText)
                        .lineLimit(1)
                    // Badge and time share a line when both fit on it; otherwise the badge sits above
                    // the time, so the time is never cut off and wraps only as a last resort.
                    if dynamicTypeSize.isAccessibilitySize {
                        VStack(alignment: .leading, spacing: 3) {
                            programStatusBadge(state: state, tint: statusTint)
                            programTimeRange(result, now: now, allowsWrap: true)
                        }
                    } else {
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 6) {
                                programStatusBadge(state: state, tint: statusTint)
                                programTimeRange(result, now: now, allowsWrap: false)
                            }
                            VStack(alignment: .leading, spacing: 3) {
                                programStatusBadge(state: state, tint: statusTint)
                                programTimeRange(result, now: now, allowsWrap: true)
                            }
                        }
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: state == .live ? "play.circle" : "info.circle")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(KyroTheme.accentInk)
            }
            .padding(.horizontal, KyroLayout.smallPadding)
            .padding(.vertical, 8)
            .contentShape(RoundedRectangle(cornerRadius: 12))
            .background(Color.kyroSurfaceElevated.opacity(0.45),
                        in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(UnifiedProgramSearchPresentation.accessibilityLabel(result, now: now))
        .accessibilityHint("Shows program details")
    }

    private func programStatusBadge(state: UnifiedProgramSearchPresentation.AiringState, tint: Color) -> some View {
        Text(UnifiedProgramSearchPresentation.badge(for: state))
            .font(.system(size: 10, weight: .bold, design: .rounded))
            .foregroundStyle(tint)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(tint.opacity(0.12), in: Capsule())
    }

    private func programTimeRange(_ result: UnifiedProgramSearchResult, now: Date, allowsWrap: Bool) -> some View {
        Text(UnifiedProgramSearchPresentation.timeRange(result, now: now))
            .font(.kyroCaption)
            .foregroundStyle(Color.kyroSecondaryText)
            .lineLimit(allowsWrap ? 2 : 1)
            .minimumScaleFactor(allowsWrap ? 0.8 : 1)
    }

    /// Resolves against the current provider, catalog and guide, then shows the Guide's sheet.
    private func openProgramResult(_ result: UnifiedProgramSearchResult) {
        Task { @MainActor in
            guard let resolved = await coordinator.resolveProgram(for: result) else {
                isProgramUnavailable = true
                await coordinator.catalogDidChange()
                return
            }
            isSearchFieldFocused = false
            programDetail = SearchProgramDetail(result: result,
                                                detail: LiveTVGuideDetail(channel: resolved.channel,
                                                                          program: resolved.program))
        }
    }

    /// Runs once the sheet is gone. Watch plays only a program that still resolves and a channel
    /// that playback accepts; anything else explains itself instead of starting a stale stream.
    private func programDetailDismissed() {
        if programDetailInvalidated {
            programDetailInvalidated = false
            isProgramUnavailable = true
            return
        }
        guard let result = pendingProgramWatch else { return }
        pendingProgramWatch = nil
        Task { @MainActor in
            guard let resolved = await coordinator.resolveProgram(for: result),
                  liveTVService.canPlay(resolved.channel) else {
                isProgramUnavailable = true
                await coordinator.catalogDidChange()
                return
            }
            playLiveTVChannel(resolved.channel)
        }
    }
    #endif

    /// A new search with nothing to show yet: reuse the existing catalog grid's loading skeleton.
    @ViewBuilder
    private var searchLoading: some View {
        #if os(tvOS)
        HStack {
            Spacer()
            ProgressView().tint(.kyroOnSurface).padding()
            Spacer()
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(.searchSearchingAccessibility))
        #else
        CatalogGrid(items: [], isLoading: true, hasMore: false, onItemTap: { _ in }, onLoadMore: {})
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(.searchSearchingAccessibility))
        #endif
    }

    /// Matching box sets, drawn as cards in the title grid's columns. Each
    /// opens its box set page.
    private var boxSetSection: some View {
        let cards = viewModel.boxSets.map { SiloDomainMapping.item(from: BrowseItem(boxSet: $0)) }
        #if os(tvOS)
        return VStack(alignment: .leading, spacing: TVDetailLayout.sectionHeaderSpacing) {
            TVSectionHeader(title: AppLanguage.string(.boxSetsSearchHeading, locale: locale))
            TVCatalogGrid(
                items: cards,
                isLoading: false,
                hasMore: false,
                onItemTap: { _ in },
                onNearEnd: { _ in },
                columnCount: 6,
                cardWidth: 220
            )
        }
        #else
        return VStack(alignment: .leading, spacing: 14) {
            PhoneSectionHeader(title: AppLanguage.string(.boxSetsSearchHeading, locale: locale))
            CatalogGrid(items: cards, isLoading: false, hasMore: false, onItemTap: { _ in }, onLoadMore: {})
        }
        #endif
    }

    /// Matching actors, directors, and other credited people. Each opens the person's page.
    private var peopleSection: some View {
        let people = viewModel.people.map(CastMember.init(searchResult:))
        let openPerson: (String) -> Void = { router.navigate(to: .personDetail(personId: $0)) }
        #if os(tvOS)
        return VStack(alignment: .leading, spacing: TVDetailLayout.sectionHeaderSpacing) {
            TVSectionHeader(title: AppLanguage.string(.searchPeople, locale: locale))
            TVDetailCastRail(cast: people, onTap: openPerson)
        }
        #else
        return VStack(alignment: .leading, spacing: 14) {
            PhoneSectionHeader(title: AppLanguage.string(.searchPeople, locale: locale))
            PhoneCastRail(cast: people, onTap: openPerson)
                .padding(.horizontal, -KyroLayout.padding)
        }
        #endif
    }

    private func titleResults(items: [KyroMediaItem], showsPagination: Bool) -> some View {
        VStack(alignment: .leading, spacing: KyroLayout.padding) {
            Text(.searchResultCount(
                count: viewModel.total,
                LocaleFormat.integer(viewModel.total) + (viewModel.totalExact ? "" : "+")
            ))
                .font(.kyroCaption)
                .foregroundColor(.kyroSecondaryText)
            SearchTitleResultsGrid(
                items: items,
                isLoading: showsPagination && viewModel.isSearching,
                hasMore: showsPagination && viewModel.hasMore,
                onLoadMore: {
                    guard showsPagination else { return }
                    Task { await coordinator.loadMoreSilo() }
                }
            )
        }
    }

#if os(tvOS)
    private var tvSearchSafeHorizontalPadding: CGFloat { 110 }
    private var tvSearchContentWidth: CGFloat { 1600 }
    private var tvFilterWidth: CGFloat { 760 }
#endif

}

/// The utility root lives inside a TabView, one level below the shell's
/// NavigationStack. The native search drawer's navigation-item preference
/// does not reliably reach that stack. In that host, pin the same query field
/// above the results scroll view rather than using a top safe-area inset,
/// which can detach and float over results while scrolling or during keyboard
/// transitions.
#if os(iOS)
private struct SearchFieldPlacement: ViewModifier {
    let query: Binding<String>
    let usesInlineField: Bool
    let focus: FocusState<Bool>.Binding

    func body(content: Content) -> some View {
        if usesInlineField {
            // The band is transparent: SearchView's page backdrop, applied
            // outside this modifier, shows through so it follows the selected
            // Kyro theme. Results scroll in their own view below the field.
            content.siloPinnedTopHeader {
                HStack {
                    field
                    if focus.wrappedValue {
                        Button("Done") { focus.wrappedValue = false }
                            .accessibilityLabel("Dismiss search keyboard")
                    }
                }
                .padding(.horizontal, KyroLayout.padding)
                .padding(.bottom, KyroLayout.smallPadding)
            }
        } else {
            content.kyroSearchable(text: query, prompt: "Search movies, series, and live TV...")
                .searchFocused(focus)
        }
    }

    private var field: some View {
        HStack {
            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField(KyroRoomsStore.isActive ? "Search everything" : "Search movies, series, and live TV...", text: query)
                .focused(focus)
                .submitLabel(.search)
                .accessibilityIdentifier("globalSearchField")
            if !query.wrappedValue.isEmpty {
                Button {
                    query.wrappedValue = ""
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        .frame(width: KyroDesign.minimumTouch, height: KyroDesign.minimumTouch)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear search")
            }
        }
        .kyroSearchSurface()
    }
}
#endif

#if os(iOS)
/// A Guide detail opened from Search, with the result it came from. Like the Guide's own detail
/// it holds the resolved channel only while the sheet is up.
private struct SearchProgramDetail: Identifiable {
    let result: UnifiedProgramSearchResult
    let detail: LiveTVGuideDetail
    var id: String { result.id }
}
#endif

/// Title search grid over clean-room `KyroMediaItem` cards (Favorites/Watchlist pattern).
private struct SearchTitleResultsGrid: View {
    let items: [KyroMediaItem]
    let isLoading: Bool
    let hasMore: Bool
    let onLoadMore: () -> Void

    @Environment(AppRouter.self) private var router
    @State private var uiCustomization = UICustomizationPreferences.shared
    @State private var gridWidth: CGFloat = 0
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    #endif

    private static let loadMoreLead = 6
    private static let gridSpacing: CGFloat = 8
    #if os(tvOS)
    private static let tvColumnCount = 6
    private static let tvCardWidth: CGFloat = 220
    private static let tvColumnSpacing: CGFloat = 40
    private static let tvRowSpacing: CGFloat = 60
    #endif

    var body: some View {
        let coverAspect = items.savedListCoverAspect
        VStack(alignment: .leading, spacing: KyroLayout.padding) {
            LazyVGrid(columns: columns, spacing: rowSpacing) {
                if items.isEmpty && isLoading {
                    ForEach(0..<(columns.count * 4), id: \.self) { _ in
                        PosterSkeletonCard()
                    }
                }
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    searchCard(for: item, aspect: coverAspect)
                        .frame(maxWidth: .infinity)
                        .onAppear {
                            guard hasMore,
                                  index >= max(0, items.count - Self.loadMoreLead) else { return }
                            onLoadMore()
                        }
                }
            }
            #if !os(tvOS)
            .onGeometryChange(for: CGFloat.self) { proxy in
                proxy.size.width
            } action: { width in
                guard abs(width - gridWidth) >= 0.5 else { return }
                gridWidth = width
            }
            #endif

            if isLoading && !items.isEmpty {
                HStack {
                    Spacer()
                    ProgressView()
                        .tint(.kyroOnSurface)
                        .padding()
                    Spacer()
                }
            }
        }
    }

    private func searchCard(for item: KyroMediaItem, aspect: MediaCardAspect) -> some View {
        MediaCard(
            title: item.title,
            posterUrl: item.posterURLString,
            thumbhash: item.posterThumbhash,
            mediaType: item.mediaTypeKey,
            year: item.year,
            subtitle: item.kind == .episode ? item.subtitle : nil,
            userState: item.userState,
            overlayData: item.cardOverlayData,
            action: {
                router.navigate(to: .itemDetail(contentId: item.id.rawValue))
            },
            playAction: playAction(for: item),
            contentId: item.id.rawValue,
            aspect: aspect,
            cardWidthOverride: cardWidthOverride
        )
    }

    private func playAction(for item: KyroMediaItem) -> (() -> Void)? {
        #if os(tvOS)
        guard item.isDirectlyPlayable else { return nil }
        return {
            router.presentPlayer(
                contentId: item.id.rawValue,
                posterURL: item.posterURL?.absoluteString,
                backdropURL: item.backdropURLString
            )
        }
        #else
        return nil
        #endif
    }

    #if os(tvOS)
    private var columns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: Self.tvColumnSpacing, alignment: .top),
            count: AdaptiveColumns.tvPosterCount(
                standardCount: Self.tvColumnCount,
                posterSize: uiCustomization.cardPresentation.posterSize
            )
        )
    }

    private var rowSpacing: CGFloat { Self.tvRowSpacing }

    private var cardWidthOverride: CGFloat? {
        Self.tvCardWidth / uiCustomization.cardPresentation.posterSize.scale
    }
    #else
    private var columns: [GridItem] {
        if dynamicTypeSize.isAccessibilitySize {
            return Array(
                repeating: GridItem(.flexible(), spacing: Self.gridSpacing, alignment: .top),
                count: horizontalSizeClass == .regular ? 3 : 2
            )
        }
        if let fit = widePhonePosterFit {
            return fit.columns
        }
        return AdaptiveColumns.posters(
            for: horizontalSizeClass,
            posterSize: uiCustomization.cardPresentation.posterSize,
            spacing: Self.gridSpacing
        )
    }

    private var rowSpacing: CGFloat { 12 }

    private var widePhonePosterFit: AdaptiveColumns.PosterGridFit? {
        #if os(iOS)
        AdaptiveColumns.widePhonePosterFit(
            containerWidth: gridWidth,
            posterSize: uiCustomization.cardPresentation.posterSize,
            verticalSizeClass: verticalSizeClass
        )
        #else
        nil
        #endif
    }

    private var cardWidthOverride: CGFloat? {
        #if os(iOS)
        if dynamicTypeSize.isAccessibilitySize { return nil }
        if let fit = widePhonePosterFit {
            return fit.cardWidth / uiCustomization.cardPresentation.posterSize.scale
        }
        guard gridWidth > 0 else { return nil }
        return AdaptiveColumns.fittedPosterWidth(
            containerWidth: gridWidth,
            columnCount: columns.count,
            spacing: Self.gridSpacing,
            maximumWidth: .greatestFiniteMagnitude
        ) / uiCustomization.cardPresentation.posterSize.scale
        #else
        nil
        #endif
    }
    #endif
}

private extension CastMember {
    /// A people search result shown on a cast rail: no role, just the person.
    init(searchResult person: Person) {
        self.init(
            name: person.name,
            character: nil,
            order: nil,
            personId: person.id,
            tmdbId: person.tmdbId,
            tvdbId: person.tvdbId,
            imdbId: person.imdbId,
            photoUrl: person.photoUrl,
            photoThumbhash: person.photoThumbhash
        )
    }
}
