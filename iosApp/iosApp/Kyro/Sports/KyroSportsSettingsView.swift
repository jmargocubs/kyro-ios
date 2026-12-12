#if os(iOS)
import SwiftUI

struct KyroSportsSettingsView: View {
    var presentedAsSheet = true
    @Environment(\.dismiss) private var dismiss
    private let settings = KyroSportsDashboardSettings.shared
    private let host = KyroHomeShelfHost.shared
    @AppStorage(LiveTVEmbeddedGuideStyle.defaultsKey) private var guideStyle = LiveTVEmbeddedGuideStyle.list.rawValue
    @AppStorage(KyroSportsBroadcastPreference.defaultsKey) private var broadcastQuality = KyroSportsBroadcastPreference.bestAvailable.rawValue
    @AppStorage(KyroSportsOtherFeedsLimit.defaultsKey) private var otherFeedsLimit = KyroSportsOtherFeedsLimit.standard.rawValue
    @State private var categoryPreferences = LiveTVCategoryPreferences.load(providerID: nil)
    @State private var clearMatchFeedback = false
    var body: some View {
        Group {
            if presentedAsSheet {
                NavigationStack {
                    settingsForm
                        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
                }
            } else {
                settingsForm
            }
        }
        .tint(KyroTheme.accentInk)
        .preferredColorScheme(.dark)
        .onAppear { host.refreshScope(); settings.reload() }
        .onChange(of: categoryPreferences) { _, prefs in prefs.save(providerID: nil) }
        .confirmationDialog("Clear saved match feedback?", isPresented: $clearMatchFeedback) {
            Button("Clear feedback", role: .destructive) { LiveTVService.shared.sportsManualLearning.clear() }
        } message: {
            Text("This removes local match confirmations and their evidence notes. It does not change playback history.")
        }
    }

    private var settingsForm: some View {
            Form {
                Section("My Favorites") {
                    NavigationLink("Manage Favorite Teams & Players") { KyroHomeFavoritePicker(shelf: .myTeams, host: host) }
                    NavigationLink("Manage Favorite Leagues") { KyroHomeFavoritePicker(shelf: .myLeagues, host: host) }
                }
                Section("Dashboard") {
                    #if !os(iOS)
                    Picker("Default dashboard", selection: Binding(get: { settings.value.defaultLeague }, set: { settings.value.defaultLeague = $0 })) {
                        Text("Last used sport").tag("lastUsed")
                        Text("All Sports").tag("all")
                        ForEach(KyroSportLeague.allCases) { Text($0.displayName).tag($0.rawValue) }
                    }
                    #endif
                    Toggle("Live games", isOn: binding(\.showLive))
                    Toggle("Upcoming games", isOn: binding(\.showUpcoming))
                    Toggle("Completed games", isOn: binding(\.showCompleted))
                    NavigationLink("Enabled leagues & order") { leagueOrder }
                    NavigationLink("Soccer competitions") { soccerCompetitions }
                    if presentedAsSheet {
                    Picker("Live TV watch guide", selection: $guideStyle) {
                        ForEach(LiveTVEmbeddedGuideStyle.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    Picker("Live TV categories", selection: $categoryPreferences.appearance) {
                        ForEach(LiveTVCategoryAppearance.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Category grouping", selection: $categoryPreferences.grouping) {
                        ForEach(LiveTVCategoryGrouping.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    Text("Guide, List, Grid and Categories are Live TV preferences, not Sports Hub layouts. Manage them in Playback & Channels below.")
                        .font(.caption).foregroundStyle(.secondary)
                    }
                    Button("Reset Dashboard Preferences", role: .destructive) {
                        settings.value = .init()
                        for league in KyroSportLeague.allCases { UserDefaults.standard.removeObject(forKey: KyroSportsHubStore.modeKey(league)) }
                    }
                }
                Section("Home Integration") {
                    ForEach([KyroHomeShelf.sportsToday, .myTeams, .myLeagues, .upcomingSports]) { shelf in
                        Toggle(shelf.title, isOn: Binding(get: { !host.arrangement.isHidden(shelf) },
                            set: { shown in host.update { $0.setHidden(shelf, !shown) } }))
                    }
                    NavigationLink("Customize Home") { KyroHomeCustomizationView(host: host) }
                }
                Section {
                    Picker("Preferred broadcast quality", selection: $broadcastQuality) {
                        ForEach(KyroSportsBroadcastPreference.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    Picker("Other feeds in the player", selection: $otherFeedsLimit) {
                        ForEach(KyroSportsOtherFeedsLimit.allCases) { Text($0.title).tag($0.rawValue) }
                    }
                    NavigationLink("Live TV providers & preferences") { LiveTVSettingsView(service: .shared, presentation: .pushed) }
                } header: {
                    Text("Playback & Channels")
                } footer: {
                    Text("\((KyroSportsBroadcastPreference(rawValue: broadcastQuality) ?? .bestAvailable).summary) A channel that clearly carries the game always comes before a better-quality channel that might not. Quality marked “listed” comes from the channel name; “measured” comes from earlier playback on this device. Your own choice in an event’s stream chooser always plays. Other feeds lists that many other streams of the same event in the player; channels are listed separately. Scores and directories do not require a provider.")
                }
                Section {
                    Button("Clear saved match feedback", role: .destructive) { clearMatchFeedback = true }
                } header: {
                    Text("Match feedback")
                } footer: {
                    Text("Explicit feedback stays on this device and only orders possible feeds for the same event and provider. It never enables automatic playback.")
                }
            }
            .navigationTitle("Sports Settings")
            .navigationBarTitleDisplayMode(.inline)
            .scrollContentBackground(.hidden)
            .background(SettingsBackdrop())
    }
    private func binding(_ key: WritableKeyPath<KyroSportsDashboardPreferences, Bool>) -> Binding<Bool> {
        Binding(get: { settings.value[keyPath: key] }, set: { settings.value[keyPath: key] = $0 })
    }
    private var leagueOrder: some View {
        List {
            ForEach(settings.value.order) { league in
                Toggle(league.displayName, isOn: Binding(get: { !settings.value.hidden.contains(league) }, set: { enabled in
                    if enabled { settings.value.hidden.remove(league) } else { settings.value.hidden.insert(league) }
                }))
            }
            .onMove { offsets, destination in settings.value.order.move(fromOffsets: offsets, toOffset: destination) }
        }
        .navigationTitle("Dashboard Leagues")
        .toolbar { EditButton() }
    }
    private var soccerCompetitions: some View {
        List {
            ForEach(KyroSoccerCompetition.Group.allCases, id: \.self) { group in
                Section(group.title) {
                    ForEach(KyroSoccerCompetitionRegistry.verified.filter { $0.group == group }) { competition in
                        Toggle(competition.name, isOn: Binding(
                            get: { !settings.value.disabledSoccerCompetitions.contains(competition.key) },
                            set: { enabled in
                                if enabled { settings.value.disabledSoccerCompetitions.remove(competition.key) }
                                else { settings.value.disabledSoccerCompetitions.insert(competition.key) }
                            }))
                    }
                }
            }
        }
        .navigationTitle("Soccer Competitions")
    }
}
#endif
