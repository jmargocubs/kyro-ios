#if os(iOS)
import SwiftUI

/// The top of Watch › For You: the user's lists, what to resume, and every library the server
/// gives them. A library opens its own page, with the server's categories and collections as it
/// arranges them. Everything here comes from data the app already loads.
struct KyroWatchLanding: View {
    @State private var libraries: [Library] = Self.cachedLibraries
    @State private var resume: KyroHomeRow? = Self.cachedResume
    @Environment(AppRouter.self) private var router

    private static var cachedLibraries: [Library] {
        (ResponseCache.shared.get(CacheKey.userLibraries) as LibrariesResponse?)?.libraries ?? []
    }

    private static var cachedResume: KyroHomeRow? {
        (ResponseCache.shared.get(CacheKey.homeSections) as SectionsResponse?)?.sections
            .map(SiloDomainMapping.homeRow(from:))
            .first { HomeFeed.isResume($0) && $0.hasCards }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: KyroDesign.Space.shelf) {
            lists
            if let resume {
                HomeFeedRow(section: resume) {
                    router.navigate(to: .sectionCatalog(SectionCatalogTarget(resume, scope: .home)))
                }
            }
            if !libraries.isEmpty { libraryShelf }
        }
        .onAppear { resume = Self.cachedResume }
        // Home refreshes this list after playback; read what it saved.
        .onReceive(NotificationCenter.default.publisher(for: .homeSectionsShouldRefresh)) { _ in
            Task {
                _ = try? await StartupContentPrefetcher.fetchHomeSections()
                resume = Self.cachedResume
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .userLibrariesDidRefresh)) { note in
            if let response = note.object as? LibrariesResponse { libraries = response.libraries }
        }
        .task { if let response = try? await StartupContentPrefetcher.fetchUserLibraries() { libraries = response.libraries } }
    }

    private var lists: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("Watchlist", "bookmark", .watchlist)
                chip("Favorites", "heart", .favorites)
                chip("Collections", "square.stack", .collections)
                chip("Calendar", "calendar", .secondaryDestination(.app(.calendar)))
                if RequestsFeatureStore.shared.isEnabled { chip("Requests", "plus.bubble", .requestsHub) }
                if LetterboxdSocialStore.shared.offersWatchEntry { chip("Letterboxd", "person.2", .letterboxd) }
                chip("History", "clock.arrow.circlepath", .history)
                if DownloadManager.shared.downloadsEnabled {
                    chip("Downloads", "arrow.down.circle", .secondaryDestination(.app(.downloads)))
                }
            }
            .padding(.horizontal, KyroDesign.Space.gutter)
        }
    }

    private func chip(_ title: String, _ systemImage: String, _ route: Route) -> some View {
        KyroListChip(title: title, systemImage: systemImage) { router.navigate(to: route) }
    }

    private var libraryShelf: some View {
        VStack(alignment: .leading, spacing: KyroDesign.Space.header) {
            HomeSectionHeader(title: "Libraries", icon: nil, action: nil)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: KyroDesign.Space.card) {
                    ForEach(libraries) { library in
                        Button { router.navigate(to: .secondaryDestination(.library(library.id))) } label: {
                            KyroLibraryCard(library: library)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, KyroDesign.Space.gutter)
            }
        }
    }
}

private struct KyroLibraryCard: View {
    let library: Library

    private static let size = CGSize(width: 168, height: 96)

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: KyroDesign.Radius.card, style: .continuous)
        ZStack(alignment: .bottomLeading) {
            KyroCardSurface()
            if let poster = library.posterUrl, !poster.isEmpty {
                AsyncImageView(url: poster, targetSize: Self.size, contentMode: .fill,
                               placeholderStyle: .clear, placeholderSymbol: nil)
                    .frame(width: Self.size.width, height: Self.size.height)
                LinearGradient(colors: [.clear, .black.opacity(0.8)], startPoint: .top, endPoint: .bottom)
            }
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: library.navigationIcon)
                    .font(.callout.weight(.semibold))
                    .foregroundStyle(Color.kyroOnSurface.opacity(0.7))
                    .accessibilityHidden(true)
                Text(library.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.kyroOnSurface)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
            }
            .padding(12)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipShape(shape)
        .overlay(shape.strokeBorder(.white.opacity(0.08), lineWidth: 0.5))
        .contentShape(shape)
    }
}
#endif
