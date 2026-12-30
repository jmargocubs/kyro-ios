#if os(iOS)
import SwiftUI

struct SettingsOverviewToggleRow: View {
    let title: LocalizedStringResource
    let subtitle: LocalizedStringResource
    let systemImage: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(alignment: .center, spacing: 14) {
                SettingsIconTile(systemImage: systemImage)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .foregroundStyle(Color.kyroOnSurface)
                        .multilineTextAlignment(.leading)

                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(Color.kyroSecondaryText)
                        .multilineTextAlignment(.leading)
                }
            }
        }
        .tint(.kyroSwitchOn)
        .accessibilityLabel(Text(title))
        .accessibilityHint(Text(subtitle))
    }
}
#endif
