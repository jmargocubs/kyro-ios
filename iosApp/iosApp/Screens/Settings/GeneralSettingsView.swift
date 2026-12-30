#if !os(tvOS)
import SwiftUI

/// Device-local startup preferences that do not belong to playback or
/// interface customization.
struct GeneralSettingsView: View {
    @State private var launchPreferences = ProfileLaunchPreferences.shared
    @StateObject private var advisoryAgePreference = AdvisoryAgePreferenceStore.shared
    @State private var appLanguage = AppLanguagePreferences.shared

    var body: some View {
        List {
            profileSection
            if appLanguage.currentChoice != nil {
                languageSection
            }
            if advisoryAgePreference.isSupported {
                advisoryAgeSection
            }
        }
        .settingsListChrome()
        .navigationTitle(Text(.settingsGeneral))
        .kyroNavigationTitleDisplayMode(.inline)
        .kyroToolbarColorSchemeDark()
        .task {
            async let advisory: Void = advisoryAgePreference.refresh()
            async let language: Void = appLanguage.refresh()
            _ = await (advisory, language)
        }
    }

    private var profileSection: some View {
        Section {
            Picker(.settingsControlProfileSelection, selection: $launchPreferences.behavior) {
                ForEach(ProfileLaunchBehavior.allCases) { behavior in
                    Text(behavior.title)
                        .accessibilityHint(Text(behavior.standardDescription))
                        .tag(behavior)
                }
            }
            .foregroundStyle(Color.kyroOnSurface)
            .settingsPickerStyle()
            .accessibilityValue(Text(launchPreferences.behavior.title))
            .accessibilityHint(Text(launchPreferences.behavior.standardDescription))
        } header: {
            Text(.settingsGeneralProfilesHeader)
                .foregroundStyle(Color.kyroSecondaryText)
        } footer: {
            Text(launchPreferences.behavior.standardDescription)
                .foregroundStyle(Color.kyroSecondaryText)
        }
        .kyroSettingsRowSurface()
    }

    private var languageSection: some View {
        Section {
            Picker(
                .settingsAppLanguageTitle,
                selection: Binding(
                    get: { appLanguage.currentChoice?.tag ?? "" },
                    set: { id in Task { await appLanguage.select(id.isEmpty ? nil : id) } }
                )
            ) {
                ForEach(appLanguage.options) { option in
                    Text(option.label).tag(option.id)
                }
            }
            .foregroundStyle(Color.kyroOnSurface)
            .settingsPickerStyle()
            .disabled(appLanguage.isBusy)
            .accessibilityValue(Text(appLanguage.selectedLabel))
        } header: {
            Text(.settingsAppLanguageHeader)
                .foregroundStyle(Color.kyroSecondaryText)
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text(appLanguage.footer)
                if let message = appLanguage.errorMessage {
                    Text(message)
                }
            }
            .foregroundStyle(Color.kyroSecondaryText)
        }
        .kyroSettingsRowSurface()
    }

    private var advisoryAgeSection: some View {
        Section {
            Toggle(
                .settingsGeneralShowAdvisoryAge,
                isOn: Binding(
                    get: { advisoryAgePreference.showsAdvisoryAge },
                    set: { value in
                        Task { await advisoryAgePreference.setShowsAdvisoryAge(value) }
                    }
                )
            )
            .foregroundStyle(Color.kyroOnSurface)
            .tint(.kyroSwitchOn)
            .disabled(advisoryAgePreference.isSaving)
        } header: {
            Text(.settingsGeneralRatingsHeader)
                .foregroundStyle(Color.kyroSecondaryText)
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text(.settingsGeneralShowAdvisoryAgeFooter)
                if let writeError = advisoryAgePreference.writeError {
                    Text(verbatim: writeError)
                }
            }
            .foregroundStyle(Color.kyroSecondaryText)
        }
        .kyroSettingsRowSurface()
    }
}
#endif
