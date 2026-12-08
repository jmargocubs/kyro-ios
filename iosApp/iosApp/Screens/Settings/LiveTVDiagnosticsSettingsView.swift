#if os(iOS)
import SwiftUI

/// Settings → Advanced & Diagnostics → Live TV Diagnostics. The controls moved
/// here unchanged from the Live TV provider page: same stores, same actions,
/// same restart notes. The internal test sections still compile only into
/// the owner's experimental build.
struct LiveTVDiagnosticsSettingsView: View {
    @Bindable var service: LiveTVService
    @AppStorage(KyroPerformanceDiagnostics.defaultsKey) private var performanceOverlayEnabled = false
    @State private var journalCopyStatus: String?
    /// Build 14: the prepared playback diagnostics report, shared as text.
    @State private var playbackReport: String?
    /// Build 165: advertised versus verified catch-up for the selected provider.
    @State private var catchup: LiveTVArchiveCenter.Diagnostics?
    #if KYRO_INTERNAL_EPG_STORAGE_TOGGLE
    @AppStorage(EPGStorageMode.defaultsKey) private var sqliteStorageEnabled = false
    @AppStorage(KyroSportsDiagnosticsVisibility.defaultsKey) private var sportsDiagnosticsVisible = false
    #endif

    var body: some View {
        List {
            Section {
                Toggle("Performance overlay", isOn: $performanceOverlayEnabled)
                    .foregroundStyle(Color.siloOnSurface)
                    .tint(.siloSwitchOn)
                    .accessibilityIdentifier("kyroPerformanceOverlayToggle")
                if performanceOverlayEnabled != KyroPerformanceDiagnostics.isEnabled {
                    Text("Restart Kyro to apply.")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(LiveTVAccent.primaryText)
                }
            } header: {
                Text("Performance")
                    .foregroundStyle(Color.siloSecondaryText)
            } footer: {
                Text(LiveTVDiagnosticsCopy.performanceOverlayNote)
                    .foregroundStyle(Color.siloSecondaryText)
            }
            .listRowBackground(Color.siloGroupedCell)

            Section {
                Button("Copy Playback and Sports Log") {
                    let log = KyroLifecycleJournal.contents()
                    UIPasteboard.general.string = log
                    let lines = log.split(separator: "\n").count
                    journalCopyStatus = lines == 0 ? "The log is empty." : "Copied \(lines) lines."
                }
                .accessibilityIdentifier("kyroCopyLifecycleLog")
                Button("Prepare Playback Diagnostics") {
                    playbackReport = makePlaybackReport()
                }
                .accessibilityIdentifier("kyroPreparePlaybackDiagnostics")
                if let playbackReport {
                    ShareLink(item: playbackReport,
                              preview: SharePreview("Kyro playback diagnostics")) {
                        Label("Share Playback Diagnostics", systemImage: "square.and.arrow.up")
                    }
                    .accessibilityIdentifier("kyroSharePlaybackDiagnostics")
                }
            } header: {
                Text("Logs")
                    .foregroundStyle(Color.siloSecondaryText)
            } footer: {
                Text(journalCopyStatus ?? LiveTVDiagnosticsCopy.logNote + " " + LiveTVDiagnosticsCopy.playbackReportNote)
                    .foregroundStyle(Color.siloSecondaryText)
            }
            .listRowBackground(Color.siloGroupedCell)

            Section {
                LiveTVCatchupDiagnosticsRows(diagnostics: catchup)
            } header: {
                Text("Catch-up")
                    .foregroundStyle(Color.siloSecondaryText)
            } footer: {
                Text(LiveTVDiagnosticsCopy.catchupNote)
                    .foregroundStyle(Color.siloSecondaryText)
            }
            .listRowBackground(Color.siloGroupedCell)

            #if KYRO_INTERNAL_EPG_STORAGE_TOGGLE
            Section {
                Toggle("Use experimental SQLite guide", isOn: $sqliteStorageEnabled)
                    .foregroundStyle(Color.siloOnSurface)
                    .tint(.siloSwitchOn)
                if sqliteStorageEnabled != (service.activeEPGStorageMode == .sqlite) {
                    Text("Restart required to activate the selected backend.")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(LiveTVAccent.primaryText)
                }
            } header: {
                Text("INTERNAL TEST — EPG Storage")
                    .foregroundStyle(Color.siloSecondaryText)
            } footer: {
                Text("Currently active: \(service.activeEPGStorageMode == .sqlite ? "SQLite" : "Existing in-memory backend"). Changes apply after force-quitting and reopening Kyro. This control is included only in the owner’s experimental test build.")
                    .foregroundStyle(Color.siloSecondaryText)
            }
            .listRowBackground(Color.siloGroupedCell)

            Section {
                Toggle("Show Sports Match Report", isOn: $sportsDiagnosticsVisible)
                    .foregroundStyle(Color.siloOnSurface)
                    .tint(.siloSwitchOn)
                    .accessibilityIdentifier("kyroSportsDiagnosticsToggle")
            } header: {
                Text("INTERNAL TEST — Sports Diagnostics")
                    .foregroundStyle(Color.siloSecondaryText)
            } footer: {
                Text("Adds the Sports Match Report to Choose a Stream and Other Streams. Off by default so the normal interface stays clean.")
                    .foregroundStyle(Color.siloSecondaryText)
            }
            .listRowBackground(Color.siloGroupedCell)
            #endif
        }
        .settingsListChrome()
        .task(id: service.selectedProviderID) {
            guard let providerID = service.selectedProviderID else { catchup = nil; return }
            catchup = await service.archive.diagnostics(providerID: providerID)
        }
        .navigationTitle(LiveTVDiagnosticsCopy.title)
        .siloNavigationTitleDisplayMode(.inline)
        .siloToolbarColorSchemeDark()
    }
}

extension LiveTVDiagnosticsSettingsView {
    /// Build 14: commands with their source, engine phases, seeks, recoveries and PiP ownership for
    /// the current and recent Live TV sessions. Redacted; never leaves the device unless shared.
    fileprivate func makePlaybackReport() -> String {
        let info = Bundle.main.infoDictionary
        let version = "\(info?["CFBundleShortVersionString"] as? String ?? "?") (\(info?["CFBundleVersion"] as? String ?? "?"))"
        return LiveTVPlaybackDiagnosticsReport.make(
            appVersion: version, generatedAt: .now,
            snapshot: LiveTVPlaybackDiagnosticsReport.snapshot(of: service.playerSession.controller),
            events: LiveTVPlaybackEventLog.shared.entries,
            journal: KyroLifecycleJournal.contents())
    }
}

/// Build 165: the catch-up rows. Counts, zone names and dates only.
private struct LiveTVCatchupDiagnosticsRows: View {
    let diagnostics: LiveTVArchiveCenter.Diagnostics?

    var body: some View {
        if let diagnostics {
            row("Provider type", diagnostics.providerKind.map { $0 == .xtream ? "Xtream Codes" : "M3U playlist" } ?? "None")
            if let summary = diagnostics.summary {
                row("Channels advertising catch-up", "\(summary.channelCount)")
                if summary.channelCount > 0 { row("Retention", summary.daysDescription) }
                if !summary.m3uModes.isEmpty {
                    row("Playlist catch-up modes", summary.m3uModes.keys.sorted().map { "\($0) \(summary.m3uModes[$0] ?? 0)" }.joined(separator: ", "))
                }
            } else {
                row("Channels advertising catch-up", "Not available")
            }
            if diagnostics.providerKind == .xtream {
                row("Panel time zone", diagnostics.clock?.timeZoneIdentifier ?? "Not reported")
                row("Panel clock", clockText(diagnostics.clock))
                if let offset = diagnostics.listingOffset {
                    row("Guide times agree", agreement(offset: offset, clock: diagnostics.clock))
                }
                // Build 166: the last catch-up programme list, as counts.
                if let stats = diagnostics.listingStats {
                    row("Last programme list", "\(stats.past) earlier, \(stats.upcoming) upcoming")
                    row("Marked in the archive", "\(stats.pastFlagged) yes, \(stats.pastUnflagged) no, \(stats.pastUnknown) unmarked")
                    row("Oldest archived programme", stats.oldestFlaggedHours.map { "\($0) h ago" } ?? "None")
                }
                row("Archive playback", verificationText(diagnostics.verification))
            }
        } else {
            Text("Loading…").foregroundStyle(Color.siloSecondaryText)
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        LabeledContent(title, value: value)
            .foregroundStyle(Color.siloOnSurface)
    }

    private func clockText(_ clock: LiveTVPanelClock?) -> String {
        guard let clock else { return "Refresh the provider" }
        let resolution: String = switch clock.resolution {
        case .namedZone: "zone name"
        case .observedOffset: "observed offset"
        case .unknown: "unknown"
        }
        let offset = clock.observedOffsetSeconds.map { "UTC\($0 >= 0 ? "+" : "")\(Double($0) / 3600)" } ?? "no offset"
        let skew = clock.deviceSkewSeconds.map { "skew \($0) s" } ?? "no skew"
        return "\(resolution), \(offset), \(skew)"
    }

    private func agreement(offset: Int, clock: LiveTVPanelClock?) -> String {
        guard let zone = clock?.resolvedTimeZone else { return "Panel zone unknown" }
        return zone.secondsFromGMT(for: .now) == offset ? "Yes" : "No (guide UTC\(Double(offset) / 3600))"
    }

    private func verificationText(_ record: LiveTVArchiveVerification?) -> String {
        guard let record, record.successCount + record.failureCount > 0 else { return "Not tried yet" }
        if let format = record.verifiedFormat, let date = record.lastVerifiedAt {
            return "Verified (\(format.rawValue)), \(record.successCount) ok, \(record.failureCount) failed, last \(date.formatted(date: .abbreviated, time: .shortened))"
        }
        return "Not verified, \(record.failureCount) failed"
    }
}

/// Wording shared by the page and the Advanced & Diagnostics row.
enum LiveTVDiagnosticsCopy {
    static let title = "Live TV Diagnostics"
    static let rowSubtitle = "Performance overlay, playback log and catch-up"
    static let searchTerms = ["live tv diagnostics", "performance overlay", "performance", "frame pacing",
                              "playback log", "sports log", "copy log", "lifecycle log", "debug",
                              "catch-up", "catch up", "archive", "timeshift", "playback diagnostics", "seek", "pause"]
    static let performanceOverlayNote = "Shows frame pacing, main-thread stalls and guide update counts in a corner of the screen. Tap the overlay to copy a report; press and hold to reset it. Takes effect after force-quitting and reopening Kyro. Leave it off for normal use."
    static let catchupNote = "What the selected provider advertises for catch-up, and whether an archive request has played on this device. Advertised support comes from the channel list; it is verified only after a catch-up or Start Over request reaches playing video. Refresh the provider to update the advertised counts. No stream, channel or account details."
    static let logNote = "Picture in Picture, app, audio and Live TV session events, and why tennis statistics were or were not found. No stream, channel or account details. Paste it into a message after a test."
    static let playbackReportNote = "Playback Diagnostics adds who paused, resumed or stopped playback and why, every seek with its outcome, buffering, recovery and Picture in Picture ownership, with addresses and credentials removed."
}
#endif
