#if os(iOS)
import SwiftUI

/// Shared inline search field, placed in the
/// Settings list between the profile and the first section.
struct SettingsSearchField: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.siloSecondaryText)
                .accessibilityHidden(true)

            TextField(text: $text, prompt: Text(.settingsSearchPlaceholder)) {
                Text(.settingsSearchPlaceholder)
            }
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .foregroundStyle(Color.siloOnSurface)
                .accessibilityLabel(Text(.settingsSearchFieldLabel))

            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Label(.settingsSearchClear, systemImage: "xmark.circle.fill")
                        .frame(width: KyroDesign.minimumTouch, height: KyroDesign.minimumTouch)
                        .contentShape(Rectangle())
                }
                .labelStyle(.iconOnly)
                .buttonStyle(.plain)
                .foregroundStyle(Color.siloSecondaryText)
            }
        }
        .kyroSearchSurface()
    }
}
#endif
