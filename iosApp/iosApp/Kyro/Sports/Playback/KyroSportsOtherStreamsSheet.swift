import SwiftUI

/// Other streams for the Sports Hub event the Live TV player is showing. Switching goes through
/// the player's own channel-switch route; the list is the one found when the event was tapped,
/// so nothing is searched again.
struct KyroSportsOtherStreamsSheet: View {
    let coordinator: KyroSportsPlaybackCoordinator
    /// Build 70: the inline player's opening height (`KyroSportsOtherStreamsSheetLayout`); nil opens
    /// at `.medium`, as the full-screen player's sheet does.
    var openingHeight: Double? = nil
    let select: (KyroSportsStreamMatch) -> Void
    let dismiss: () -> Void
    /// What the guide shows now on rows without a matched listing. Loaded once, off the main actor.
    @State private var currentProgrammes: [String: EPGProgram] = [:]
    @AppStorage(KyroSportsOtherFeedsLimit.defaultsKey) private var otherFeedsLimit = KyroSportsOtherFeedsLimit.standard.rawValue

    private func visibleRows(_ rows: [KyroSportsStreamMatch]) -> [KyroSportsStreamMatch] {
        #if os(iOS)
        rows.filter { LiveTVService.shared.isChannelVisible($0.channel) }
        #else
        rows
        #endif
    }

    private var detents: Set<PresentationDetent> {
        guard let openingHeight else { return [.medium, .large] }
        return [.height(CGFloat(openingHeight)), .large]
    }

    var body: some View {
        NavigationStack {
            List {
                if let context = coordinator.context {
                    Section {
                        KyroSportsStreamEventHeader(game: context.game)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
                    } footer: {
                        Text("Current stream is first. Alternatives have matching event listings or channel names.")
                            .font(.caption2)
                    }
                    // The stream on screen first, then what played, then untried, failed last.
                    KyroSportsStreamSectionsView(
                        sections: KyroSportsStreamSection.cappedFeeds(
                            KyroSportsStreamSection.prioritizedForSwitching(KyroSportsStreamSection.make(
                                matches: visibleRows(context.eventSwitchRows),
                                broadcasters: [],
                                status: { context.status(of: $0) }, currentChannelID: context.currentChannelID,
                                currentProgrammes: currentProgrammes,
                                unavailableAtSource: context.unavailableAtSource)),
                            limit: (KyroSportsOtherFeedsLimit(rawValue: otherFeedsLimit) ?? .standard).count),
                        showsEvidence: true,
                        select: { channelID in
                            if let match = context.match(for: channelID) { select(match) }
                        }
                    )
                    #if os(iOS)
                    KyroSportsAdvisoryFeedSection(context: context, rows: visibleRows(context.manualSwitchRows),
                                                 programmes: currentProgrammes, service: .shared, select: select)
                    #endif
                    #if os(iOS) && KYRO_INTERNAL_EPG_STORAGE_TOGGLE
                    KyroSportsMatchReportSlot(game: context.game)
                    #endif
                } else {
                    Text("This game's streams are no longer available.")
                        .foregroundStyle(KyroTheme.textSecondary)
                }
            }
            .listSectionSpacing(.compact)
            .scrollContentBackground(.hidden)
            .background(KyroTheme.background)
            .navigationTitle("Other Feeds")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done", action: dismiss) } }
            .task(id: coordinator.context?.id) {
                guard let context = coordinator.context else { return }
                let channels = visibleRows(context.eventSwitchRows + context.manualSwitchRows)
                    .filter { $0.program == nil }.map(\.channel)
                currentProgrammes = await LiveTVService.shared.sportsCurrentProgrammes(for: channels)
            }
        }
        // Partial height by default: the current stream and the best alternatives fit without an
        // empty full-height sheet. Build 70: below the inline player rather than at half height,
        // and a swipe up on the list grows the sheet to full height before the list scrolls, so
        // every stream is reachable without scrolling a short window.
        .presentationDetents(detents)
        .presentationContentInteraction(.resizes)
        .presentationDragIndicator(.visible)
        .accessibilityIdentifier("kyroSportsOtherStreams")
    }
}

#if os(iOS)
private struct KyroSportsAdvisoryFeedSection: View {
    let context: KyroSportsPlaybackContext
    let rows: [KyroSportsStreamMatch]
    let programmes: [String: EPGProgram]
    let service: LiveTVService
    let select: (KyroSportsStreamMatch) -> Void

    var body: some View {
        if let revision = context.associationRevision, case .ready(let active) = service.liveNowAvailability,
           active == revision {
            let learning = service.sportsManualLearning
            if let channelID = context.currentChannelID, let match = context.match(for: channelID),
               !match.isAutoPlayEligible, match.source == .guide || match.source == .channelName,
               context.status(of: channelID) == .verified, service.isChannelVisible(match.channel) {
                let confirmed = learning.isConfirmed(match, game: context.game, provider: revision.providerID)
                Section {
                    Button(confirmed ? "Forget match for current feed" : "Confirm match for current feed") {
                        if confirmed { learning.forget(match, game: context.game, provider: revision.providerID) }
                        else { service.confirmSportsLead(match, context: context, programme: programmes[channelID] ?? match.program) }
                    }
                } footer: {
                    Text("Confirm only after checking the video. This does not verify the feed for automatic playback.")
                }
            }
            let evidence = KyroSportsStreamMatcher.MatchContext(game: context.game)
            let currentRows = rows.filter { match in
                guard let programme = programmes[match.channel.id] ?? match.program,
                      programme.isAiring(at: .now) else { return true }
                let text = [programme.title, programme.subtitle, programme.category].compactMap { $0 }.joined(separator: " | ")
                return !KyroSportsStreamMatcher.analyze(text, context: evidence).isRejected
            }
            if !currentRows.isEmpty { Section {
                ForEach(learning.rank(currentRows, game: context.game, provider: revision.providerID)) { match in
                    let confirmed = learning.isConfirmed(match, game: context.game, provider: revision.providerID)
                    let programme = programmes[match.channel.id] ?? match.program
                    VStack(alignment: .leading, spacing: 2) {
                        KyroSportsStreamRow(model: .init(match: match, status: context.status(of: match.channel.id),
                                                         isCurrent: false, currentProgramme: programme)) { select(match) }
                        if confirmed {
                            Text("Marked by you · manual only").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                        .accessibilityValue(confirmed ? "Marked by you. Manual only." : "Manual only")
                        .swipeActions(allowsFullSwipe: false) {
                            if confirmed {
                                Button("Forget match") { learning.forget(match, game: context.game, provider: revision.providerID) }
                            } else {
                                Button("Confirm match") { service.confirmSportsLead(match, context: context, programme: programme) }
                            }
                        }
                        .accessibilityAction(named: Text(confirmed ? "Forget match" : "Confirm match")) {
                            if confirmed { learning.forget(match, game: context.game, provider: revision.providerID) }
                            else { service.confirmSportsLead(match, context: context, programme: programme) }
                        }
                }
            } header: {
                Text("Possible feeds · manual only")
            } footer: {
                Text("Playing a feed does not confirm it. Confirm only if you checked that it shows this event.")
            } }
        }
    }
}
#endif

/// The event a stream list belongs to: matchup, league and live state, kept short.
struct KyroSportsStreamEventHeader: View {
    let game: KyroSportsGame
    var notice: String?

    private var isTennis: Bool { game.league == .atp || game.league == .wta }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Text(game.league.shortName)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(KyroTheme.accentInk)
                if game.status.isLive {
                    HStack(spacing: 4) {
                        Circle().fill(KyroTheme.live).frame(width: 6, height: 6)
                        Text(game.statusLine)
                    }
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(KyroTheme.textPrimary)
                } else {
                    Text(game.statusLine).font(.caption2.weight(.semibold)).foregroundStyle(KyroTheme.textSecondary)
                }
                Spacer(minLength: 0)
                if game.hasScore, !isTennis {
                    Text("\(game.away.score.map(String.init) ?? "–")–\(game.home.score.map(String.init) ?? "–")")
                        .font(.subheadline.weight(.bold)).monospacedDigit()
                        .foregroundStyle(KyroTheme.textPrimary)
                }
            }
            Text("\(game.away.team.fullName) \(isTennis ? "vs" : "at") \(game.home.team.fullName)")
                .font(.headline)
                .foregroundStyle(KyroTheme.textPrimary)
                .lineLimit(2)
            if let notice {
                Text(notice)
                    .font(.footnote)
                    .foregroundStyle(KyroTheme.silver)
                    .padding(.top, 2)
            }
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("kyroSportsStreamEvent")
    }
}
