#if os(iOS)
import SwiftUI

/// ESPN's route-specific schedule, independent of the selected Live TV provider.
/// The route snapshot is informational; this panel cannot start playback.
struct KyroSportsExtendedScheduleSection: View {
    @State private var expanded = false
    @State private var route: KyroSportsExtendedRoute = .ufc
    @State private var rows: [KyroSportsExtendedScheduleRow] = []
    @State private var loadFailed = false
    @State private var finished = false
    @State private var refresh = 0
    let now: Date

    var body: some View {
        DisclosureGroup("More Sports Schedules", isExpanded: $expanded) {
            VStack(alignment: .leading, spacing: 10) {
                Picker("Sport", selection: $route) {
                    ForEach(KyroSportsExtendedRoute.allCases, id: \.self) { entry in
                        Text(entry.title).tag(entry)
                    }
                }
                .pickerStyle(.segmented)
                Text("Latest ESPN schedule · separate from the selected date")
                    .font(.caption).foregroundStyle(.secondary)
                if !finished {
                    ProgressView("Loading schedule…")
                } else if rows.isEmpty {
                    Text(loadFailed ? "Schedule unavailable." : "No sessions returned.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(rows) { row in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(row.title).font(.subheadline.weight(.semibold))
                            Text(summary(row)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                if finished { Button("Refresh Schedule") { refresh &+= 1 }.font(.caption) }
            }
            .padding(.top, 8)
        }
        .task(id: expanded ? "\(route.rawValue)|\(refresh)" : nil) {
            guard expanded else { return }
            let selected = route
            rows = []
            finished = false
            loadFailed = false
            do {
                let schedule = try await KyroSportsExtendedScheduleClient.fetch(selected)
                guard !Task.isCancelled, route == selected else { return }
                rows = schedule
            } catch {
                guard !Task.isCancelled, route == selected else { return }
                loadFailed = true
            }
            finished = true
        }
    }

    private func summary(_ row: KyroSportsExtendedScheduleRow) -> String {
        let status = row.status.isLive && !row.hasFreshLiveSession(at: now) ? "Live status unconfirmed" : row.status.label
        return [row.session.rawValue, status, row.start?.formatted(date: .abbreviated, time: .shortened)]
            .compactMap { $0 }.joined(separator: " · ")
    }
}
#endif
