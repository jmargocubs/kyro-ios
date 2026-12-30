import SwiftUI

/// Displays a placeholder when a list or grid has no content.
struct EmptyStateView: View {
    let icon: String
    let title: String
    var subtitle: String? = nil

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .kyroStateSymbol()
                .foregroundColor(.kyroSecondaryText)

            Text(title)
                .kyroSectionHeading()
                .foregroundColor(.kyroOnSurface)

            if let subtitle {
                Text(subtitle)
                    .font(.kyroBody)
                    .foregroundColor(.kyroSecondaryText)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, KyroLayout.largePadding)
            }
        }
        .kyroReadingColumn()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
