#if os(iOS)
import SwiftUI

// Design Lab: the shared design system. New screens draw from these values and components; the
// colours come from the theme the user picked (Kyro Signature or Classic Dark), never from here.

enum KyroDesign {
    enum Space {
        /// Screen edge to content.
        static let gutter = HomeFeedMetrics.gutter
        /// Between cards in a shelf.
        static let card = HomeFeedMetrics.cardSpacing
        /// Between a header and its shelf.
        static let header = HomeFeedMetrics.headerGap
        /// Between shelves.
        static let shelf = HomeFeedMetrics.sectionSpacing
    }

    /// Three sizes: logos and thumbnails, cards and artwork, sheets and full-width panels.
    enum Radius {
        static let small: CGFloat = 8
        static let card: CGFloat = 14
        static let panel: CGFloat = 20
    }

    /// Every control is at least this tall.
    static let minimumTouch: CGFloat = 44
}

/// The one main action on a screen: Resume, Play, Watch. Crimson is spent here, on LIVE and on
/// progress, so the main action stands out.
struct KyroPrimaryButtonStyle: ButtonStyle {
    private let appearance = KyroAppAppearanceStore.shared

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 24)
            .frame(minHeight: 48)
            .background(Capsule().fill(appearance.selection == .signature ? KyroSignature.crimson : KyroTheme.accent))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

/// Any other action beside it.
struct KyroSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 20)
            .frame(minHeight: 48)
            .background(Capsule().fill(Color.white.opacity(0.18)))
            .contentShape(Capsule())
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

/// A capsule that opens one of the room's lists (Watchlist, Favorites, Calendar…).
struct KyroListChip: View {
    let title: String
    let systemImage: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: systemImage)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.siloOnSurface.opacity(0.8))
                    .accessibilityHidden(true)
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.siloOnSurface)
                    .lineLimit(1)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: KyroDesign.minimumTouch - 4)
            .background { KyroControlSurface(cornerRadius: 22) }
            .frame(minHeight: KyroDesign.minimumTouch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The card surface behind text content, in the user's theme.
struct KyroCardSurface: View {
    private let appearance = KyroAppAppearanceStore.shared

    var body: some View {
        RoundedRectangle(cornerRadius: KyroDesign.Radius.card, style: .continuous)
            .fill(appearance.selection == .signature ? KyroSignature.card.opacity(0.85) : Color.siloGroupedCell)
    }
}
#endif
