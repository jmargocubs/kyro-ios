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
                .foregroundColor(.siloSecondaryText)

            Text(title)
                .kyroSectionHeading()
                .foregroundColor(.siloOnSurface)

            if let subtitle {
                Text(subtitle)
                    .font(.siloBody)
                    .foregroundColor(.siloSecondaryText)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, SiloTheme.largePadding)
            }
        }
        .kyroReadingColumn()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
