import SwiftUI

/// Grid of items in the user's watchlist.
struct WatchlistView: View {
    let showsNavigationTitle: Bool
    let usesTVTopMenu: Bool
    var focusRequest: Int
    var isTopMenuFocused: Bool
    var onTopMenuFocusRequest: (() -> Void)?
    /// Set when the list is a page of the iPhone For You tab.
    var dockPage: PersonalListDockPage?

    @State private var items: [KyroMediaItem] = []
    @State private var isLoading = false
    @State private var error: ErrorState?
    /// Counts loads, so a reply overtaken by a later load is dropped.
    @State private var loadGeneration = 0
    @State private var uiCustomization = UICustomizationPreferences.shared
    #if os(iOS)
    @State private var selectedSection: PersonalMediaSection = .movies
    @State private var navPrefs = AppNavPreferences.shared

    /// The picked section, falling back to Movies if audiobooks were turned
    /// off while Audiobooks was picked.
    private var activeSection: PersonalMediaSection {
        selectedSection.resolved(showAudiobooks: navPrefs.showAudiobooks)
    }
    #endif
    @Environment(AppRouter.self) private var router
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.locale) private var locale

    #if os(tvOS)
    @FocusState private var focusedContentId: String?
    @State private var lastAppliedFocusRequest = 0
    #endif

    private var columns: [GridItem] {
        #if os(tvOS)
        return Array(
            repeating: GridItem(.flexible(), spacing: 40, alignment: .top),
            count: 8
        )
        #else
        AdaptiveColumns.posters(
            for: hSize,
            posterSize: uiCustomization.cardPresentation.posterSize
        )
        #endif
    }

    init(
        showsNavigationTitle: Bool = true,
        usesTVTopMenu: Bool = false,
        focusRequest: Int = 0,
        isTopMenuFocused: Bool = false,
        onTopMenuFocusRequest: (() -> Void)? = nil,
        dockPage: PersonalListDockPage? = nil
    ) {
        self.dockPage = dockPage
        self.showsNavigationTitle = showsNavigationTitle
        self.usesTVTopMenu = usesTVTopMenu
        self.focusRequest = focusRequest
        self.isTopMenuFocused = isTopMenuFocused
        self.onTopMenuFocusRequest = onTopMenuFocusRequest
    }

    var body: some View {
        Group {
            if !items.isEmpty {
                gridContent
            } else if let error {
                ErrorView(state: error, onRetry: { Task { await loadWatchlist() } })
            } else if isLoading {
                Color.clear
                #if os(tvOS)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .tvPageFocusOwner(
                        focusRequest: focusRequest,
                        isTopMenuFocused: isTopMenuFocused,
                        accessibilityLabel: AppLanguage.string(.personalWatchlistLoading, locale: locale),
                        onMoveUp: onTopMenuFocusRequest
                    )
                #endif
            } else {
                EmptyStateView(
                    icon: "bookmark",
                    title: AppLanguage.string(.personalWatchlistEmpty, locale: locale),
                    subtitle: AppLanguage.string(.personalWatchlistEmptyTapHint, locale: locale)
                )
                #if os(tvOS)
                .tvPageFocusOwner(
                    focusRequest: focusRequest,
                    isTopMenuFocused: isTopMenuFocused,
                    accessibilityLabel: AppLanguage.string(.personalWatchlistEmpty, locale: locale),
                    onMoveUp: onTopMenuFocusRequest
                )
                #endif
            }
        }
        .kyroPageBackground()
        .modifier(PersonalListNavigationChrome(title: showsNavigationTitle ? .personalWatchlistTitle : nil))
        .task {
            await loadWatchlist()
        }
        .refreshable {
            await loadWatchlist()
        }
        #if os(iOS)
        .onChange(of: dockPage?.reloadRequest) {
            Task { await loadWatchlist() }
        }
        .onChange(of: dockCount, initial: true) {
            dockPage?.onCount(dockCount)
        }
        #endif
        #if os(tvOS)
        .onChange(of: items.map(\.id.rawValue)) { _, _ in applyFocusRequest(focusRequest) }
        #endif
    }

    @ViewBuilder
    private var gridContent: some View {
        #if os(tvOS)
        tvGridContent
        #elseif os(iOS)
        ScrollView {
            VStack(spacing: 16) {
                let visibleItems = filteredIOSItems
                if dockPage == nil {
                    IOSPersonalMediaSectionPicker(
                        selection: Binding(get: { activeSection }, set: { selectedSection = $0 }),
                        sections: PersonalMediaSection.available(showAudiobooks: navPrefs.showAudiobooks)
                    )
                }

                if visibleItems.isEmpty {
                    iosSelectedSectionEmptyState
                } else {
                    IOSPersonalMediaPosterLayout(items: visibleItems) { item, state in
                        guard !state.inWatchlist else { return }
                        withAnimation {
                            items.removeAll { $0.id == item.id }
                        }
                    }
                }
            }
            .padding(KyroLayout.padding)
        }
        .reportsPageChromeScroll()
        .scrollsToTopOnLibraryDockRequest()
        #else
        let coverAspect = items.savedListCoverAspect
        ScrollView {
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(items) { item in
                    MediaCard(
                        title: item.title,
                        posterUrl: item.posterURLString,
                        thumbhash: item.posterThumbhash,
                        mediaType: item.mediaTypeKey,
                        year: item.year,
                        userState: item.userState,
                        overlayData: item.cardOverlayData,
                        action: {
                            router.navigate(to: .itemDetail(contentId: item.id.rawValue))
                        },
                        playAction: playAction(for: item),
                        contentId: item.id.rawValue,
                        aspect: coverAspect,
                        onUserStateChanged: { state in
                            guard !state.inWatchlist else { return }
                            withAnimation {
                                items.removeAll { $0.id == item.id }
                            }
                        }
                    )
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(KyroLayout.padding)
        }
        .reportsPageChromeScroll()
        #endif
    }

    #if os(tvOS)
    private var tvGridContent: some View {
        ScrollView(.vertical, showsIndicators: false) {
            VStack(alignment: .leading, spacing: 40) {
                let coverAspect = items.savedListCoverAspect
                if usesTVTopMenu {
                    Text(.personalWatchlistTitle)
                        .font(.system(size: 64, weight: .bold))
                        .foregroundStyle(Color.kyroOnSurface)
                }

                LazyVGrid(columns: columns, alignment: .leading, spacing: 60) {
                    ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                        MediaCard(
                            title: item.title,
                            posterUrl: item.posterURLString,
                            thumbhash: item.posterThumbhash,
                            mediaType: item.mediaTypeKey,
                            year: item.year,
                            userState: item.userState,
                            overlayData: item.cardOverlayData,
                            action: {
                                router.navigate(to: .itemDetail(contentId: item.id.rawValue))
                            },
                            playAction: playAction(for: item),
                            focusedItemId: $focusedContentId,
                            contentId: item.id.rawValue,
                            aspect: coverAspect,
                            cardWidthOverride: tvCardWidthOverride,
                            onUserStateChanged: { state in
                                guard !state.inWatchlist else { return }
                                withAnimation(.easeInOut(duration: KyroLayout.normalDuration)) {
                                    items.removeAll { $0.id == item.id }
                                }
                            }
                        )
                        .frame(maxWidth: .infinity)
                        .onMoveCommand { direction in
                            if direction == .up, index < columns.count {
                                onTopMenuFocusRequest?()
                            }
                        }
                    }
                }
                .focusSection()
            }
            .padding(.horizontal, KyroLayout.safePadding)
            .padding(.top, usesTVTopMenu ? TVTopMenuLayout.contentTopInset : KyroLayout.smallPadding)
            .padding(.bottom, KyroLayout.safePadding)
        }
        .modifier(TVMenuEntryScroll(request: focusRequest, isTopMenuFocused: isTopMenuFocused, onReady: applyFocusRequest))
    }

    /// Keep the final poster width stable even when the global poster-size
    /// preference is changed—`MediaCard` applies that scale after overrides.
    /// Eight 176-point posters plus 40-point gaps fit the tvOS safe width.
    private var tvCardWidthOverride: CGFloat {
        KyroLayout.Skyline.densePosterCardWidth
            / uiCustomization.cardPresentation.posterSize.scale
    }

    private func applyFocusRequest(_ request: Int) {
        guard usesTVTopMenu,
              request > 0,
              request != lastAppliedFocusRequest,
              !isTopMenuFocused,
              let firstId = items.first?.id.rawValue else { return }
        lastAppliedFocusRequest = request
        focusedContentId = firstId
    }
    #elseif os(iOS)
    private var filteredIOSItems: [KyroMediaItem] {
        if let dockPage { return items.filter(dockPage.filter.includes) }
        return items.filter(activeSection.includes)
    }

    /// The type the picker or the dock narrows to; the dock's All never
    /// reaches the empty state, which needs a list with nothing at all.
    private var iosEmptySection: PersonalMediaSection {
        guard let dockPage else { return activeSection }
        return dockPage.filter.section ?? .movies
    }

    /// The count for the For You tab's header; nil until the list loads.
    private var dockCount: Int? {
        guard dockPage != nil, !items.isEmpty || (!isLoading && error == nil) else { return nil }
        return filteredIOSItems.count
    }

    private var iosSelectedSectionEmptyState: some View {
        ContentUnavailableView {
            Label(iosEmptyTitle, systemImage: iosEmptySection.systemImage)
        } description: {
            Text(.personalWatchlistEmptyBody)
        }
        .frame(maxWidth: .infinity, minHeight: 360)
    }

    private var iosEmptyTitle: LocalizedStringResource {
        switch iosEmptySection {
        case .movies: .personalWatchlistEmptyMoviesTitle
        case .tvShows: .personalWatchlistEmptyTvShowsTitle
        case .audiobooks: .personalWatchlistEmptyAudiobooksTitle
        }
    }
    #endif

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

    private func loadWatchlist() async {
        loadGeneration += 1
        let generation = loadGeneration
        if items.isEmpty,
           let cached: [KyroMediaItem] = ResponseCache.shared.get(CacheKey.watchlist) {
            items = cached
        }
        if items.isEmpty {
            isLoading = true
        }
        error = nil
        do {
            let loaded = try await MediaServerGate.watchlistItems()
            guard generation == loadGeneration else { return }
            ResponseCache.shared.set(loaded, for: CacheKey.watchlist)
            items = loaded
        } catch let err {
            guard generation == loadGeneration else { return }
            if items.isEmpty {
                self.error = ErrorState(err)
            }
        }
        isLoading = false
    }
}
