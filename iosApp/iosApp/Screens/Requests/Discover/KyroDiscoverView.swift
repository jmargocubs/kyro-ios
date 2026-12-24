#if os(iOS)
import SwiftUI

/// Sidebar Discover: every row the server's discover layout delivers, rendered as poster shelves.
/// No search, request-status summary or request queue here; cards and See all keep the existing
/// Requests detail/row destinations and capability gating.
@Observable
@MainActor
final class KyroDiscoverViewModel {
    private(set) var carousels: [RequestCarousel] = []
    private(set) var isLoading = false
    var error: ErrorState?
    private var generation = 0
    private let api: SiloAPI

    init(api: SiloAPI = .shared) {
        self.api = api
    }

    @discardableResult
    func load() async -> Bool {
        generation &+= 1
        let current = generation
        isLoading = carousels.isEmpty
        error = nil
        defer { if generation == current { isLoading = false } }
        do {
            let layout = try await api.requestsDiscover()
            guard generation == current else { return false }
            carousels = RequestCarouselMerge.carousels(from: layout)
            return true
        } catch {
            if generation == current, carousels.isEmpty { self.error = ErrorState(error) }
            return false
        }
    }

    func applyRequestUpdate(_ record: MediaRequest) {
        carousels = carousels.map { carousel in
            var results = carousel.results
            results.applyRequestUpdate(record)
            return RequestCarousel(id: carousel.id, title: carousel.title, results: results, seeAll: carousel.seeAll)
        }
    }

    func applyTitleState(_ update: RequestTitleStateUpdate) {
        carousels = carousels.map { carousel in
            var results = carousel.results
            results.applyTitleState(update)
            return RequestCarousel(id: carousel.id, title: carousel.title, results: results, seeAll: carousel.seeAll)
        }
    }
}

struct KyroDiscoverView: View {
    @State private var viewModel = KyroDiscoverViewModel()
    @Environment(AppRouter.self) private var router

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: SiloTheme.largePadding) {
                content
            }
            .padding(.horizontal, SiloTheme.padding)
            .padding(.top, SiloTheme.smallPadding)
            .padding(.bottom, SiloTheme.largePadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .kyroRememberRootScroll()
        .siloPageBackground()
        .navigationTitle("Discover")
        .siloNavigationTitleDisplayMode(.large)
        .siloToolbarColorSchemeDark()
        .task { await viewModel.load() }
        .refreshable { await viewModel.load() }
        .onChange(of: RequestsEventBus.shared.lastUpdate) { _, update in
            if let update { viewModel.applyRequestUpdate(update) }
        }
        .onChange(of: RequestsEventBus.shared.lastTitleState) { _, update in
            if let update { viewModel.applyTitleState(update) }
        }
        .accessibilityIdentifier("kyroDiscover")
    }

    @ViewBuilder
    private var content: some View {
        if let error = viewModel.error {
            ErrorView(state: error, onRetry: { Task { await viewModel.load() } })
                .padding(.top, 60)
        } else if viewModel.isLoading {
            RequestRailSkeleton(title: "Discover", cardCount: 5)
            RequestRailSkeleton(cardCount: 5)
        } else if viewModel.carousels.isEmpty {
            EmptyStateView(
                icon: "sparkles",
                title: "Nothing to discover yet",
                subtitle: "Your server's Discover shelves will appear here."
            )
            .padding(.top, 80)
        } else {
            ForEach(viewModel.carousels) { carousel in
                VStack(alignment: .leading, spacing: RequestsUI.headerSpacing) {
                    RequestsSectionHeader(
                        title: carousel.title,
                        trailing: carousel.seeAll ? AppLanguage.string(.requestsSeeAll) : nil
                    ) {
                        router.navigate(to: .requestDiscoverRow(key: carousel.id, title: carousel.title))
                    }
                    RequestCardRail(items: carousel.results) { result in
                        RequestMediaCard(result: result, onTap: { router.openRequestResult(result) })
                    }
                }
            }
        }
    }
}
#endif
