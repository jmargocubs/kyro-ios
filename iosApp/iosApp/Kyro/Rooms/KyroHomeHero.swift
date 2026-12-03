#if os(iOS)
import SwiftUI

/// The top of the Rooms Home: the title to resume, over its own artwork.
struct KyroHomeHero: View {
    let item: SectionItem
    /// Home's runway under the header. The artwork runs up behind the header.
    let headerRunway: CGFloat
    var onRemoveFromContinueWatching: (() -> Void)?
    var onSetWatched: ((Bool) async -> Bool)?

    @State private var personalState = MediaCardPersonalState()
    @Environment(AppRouter.self) private var router
    @Environment(\.browseLibraryId) private var libraryID
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .largeTitle) private var logoHeight: CGFloat = 76

    /// The series' own artwork before an episode still, which is often a close-up and can be a spoiler.
    private var artwork: (url: String, thumbhash: String?)? {
        [(item.seriesBackdropUrl, item.seriesBackdropThumbhash),
         (item.backdropUrl, item.backdropThumbhash),
         (item.seriesPosterUrl, item.seriesPosterThumbhash),
         (item.posterUrl, item.posterThumbhash)]
            .first { $0.0?.isEmpty == false }
            .map { ($0.0 ?? "", $0.1) }
    }

    private var hidesStill: Bool {
        artwork?.url == item.backdropUrl
            && EpisodeSpoilerPreferences.shared.settings.hidesImage(for: item, playedOverride: personalState.isPlayed(item.userState))
    }

    private var title: String { HomeFeedMeta.cardTitle(for: item) }

    private var logoURL: String? {
        guard TitleArtPreferences.shared.showsTitleArt, let logo = item.logoUrl, !logo.isEmpty else { return nil }
        return logo
    }

    private var details: String {
        [HomeFeedMeta.cardSecondLine(for: item, locale: locale), HomeFeedMeta.resumeCaption(for: item, locale: locale)]
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    var body: some View {
        VStack(spacing: 14) {
            // Room for the artwork; without any, the title starts below the header.
            Color.clear.frame(height: headerRunway + (artwork == nil ? 8 : 190))
            titleBlock
            VStack(spacing: 10) {
                if !details.isEmpty {
                    Text(details)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.82))
                        .monospacedDigit()
                        .multilineTextAlignment(.center)
                        .lineLimit(dynamicTypeSize.isAccessibilitySize ? 4 : 2)
                }
                if let progress = HomeFeedMeta.progress(for: item) {
                    ProgressView(value: progress)
                        .tint(KyroTheme.accent)
                        .frame(maxWidth: 220)
                        .accessibilityHidden(true)
                }
            }
            buttons
        }
        .padding(.horizontal, KyroDesign.Space.gutter)
        .frame(maxWidth: .infinity)
        .background(alignment: .top) { backdrop }
        .contentShape(Rectangle())
        .modifier(HomeCardMenu(item: item, onRemoveFromContinueWatching: onRemoveFromContinueWatching,
                               onSetWatched: onSetWatched, personalState: personalState))
        .padding(.top, -headerRunway)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("kyroHomeHero")
    }

    @ViewBuilder private var titleBlock: some View {
        if let logoURL {
            AsyncImageView(url: logoURL, contentMode: .fit, placeholderStyle: .clear)
                .frame(maxWidth: 300)
                .frame(height: logoHeight)
                .accessibilityLabel(title)
                .accessibilityAddTraits(.isHeader)
        } else {
            Text(title)
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(.white)
                .multilineTextAlignment(.center)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? 4 : 2)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var buttons: some View {
        // Side by side, or stacked when large text needs the width.
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 10) { playButton; detailsButton }
            VStack(spacing: 10) { playButton; detailsButton }
        }
    }

    private var playButton: some View {
        Button(action: play) {
            Label {
                Text((item.positionSeconds ?? 0) > 0 ? .cardMenuResume : .cardMenuPlay)
            } icon: {
                Image(systemName: "play.fill")
            }
        }
        .buttonStyle(KyroPrimaryButtonStyle())
    }

    private var detailsButton: some View {
        Button("Details") {
            router.presentContinueWatchingDetail(for: item, libraryId: libraryID)
        }
        .buttonStyle(KyroSecondaryButtonStyle())
    }

    @ViewBuilder private var backdrop: some View {
        if let artwork {
            // Starts above the feed so the artwork also fills the status bar.
            AsyncImageView(url: artwork.url, thumbhash: artwork.thumbhash, contentMode: .fill,
                           placeholderStyle: .artwork, placeholderSymbol: nil)
                .episodeSpoilerBlur(hidesStill)
                .frame(height: Self.artworkHeight)
                .clipped()
                .overlay { LinearGradient(colors: [.black.opacity(0.5), .clear, .black.opacity(0.35)],
                                          startPoint: .top, endPoint: .bottom) }
                // Fades into the page, whichever theme draws it.
                .mask { LinearGradient(stops: [.init(color: .black, location: 0.55), .init(color: .clear, location: 1)],
                                       startPoint: .top, endPoint: .bottom) }
                .padding(.top, -Self.statusBarBleed)
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }

    private static let artworkHeight: CGFloat = 470
    private static let statusBarBleed: CGFloat = 64

    private func play() {
        router.presentPlayer(contentId: item.contentId, libraryId: libraryID, resumePosition: item.positionSeconds,
                             prefersLastUsedVersion: true, posterURL: item.posterUrl, backdropURL: item.backdropUrl,
                             cinematic: .forSectionItem(item))
    }
}
#endif
