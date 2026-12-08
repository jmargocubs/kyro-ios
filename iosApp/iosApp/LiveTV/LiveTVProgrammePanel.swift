#if os(iOS)
import Observation
import SwiftUI

/// Build 165: the programme data behind the in-player panel and the watch screen's timeline.
///
/// Inputs are fetched once per channel (capability lookup, then the panel's archive listings when
/// the channel has an archive); the timeline itself is rebuilt from them on a minute clock so a
/// programme boundary moves the "now" row without another request.
@MainActor
@Observable
final class LiveTVProgrammeTimelineModel {
    private(set) var channelID: String?
    private(set) var support: LiveTVArchiveSupport?
    private(set) var listings: [XtreamArchiveListing] = []
    private(set) var isLoadingArchive = false
    private(set) var archiveListingFailed = false
    @ObservationIgnored private var loadTask: Task<Void, Never>?

    /// Loads for `channel` unless it is already loaded or loading.
    func load(_ channel: LiveTVChannel, service: LiveTVService) {
        guard channelID != channel.id else { return }
        loadTask?.cancel()
        channelID = channel.id
        support = nil
        listings = []
        archiveListingFailed = false
        isLoadingArchive = true
        loadTask = Task { [weak self] in
            let support = await service.archive.support(for: channel)
            guard let self, !Task.isCancelled, self.channelID == channel.id else { return }
            self.support = support
            let result = await service.archive.listings(for: channel, support: support)
            guard !Task.isCancelled, self.channelID == channel.id else { return }
            self.listings = result?.listings ?? []
            self.archiveListingFailed = result?.failed ?? false
            self.isLoadingArchive = false
        }
    }

    func cancel() {
        loadTask?.cancel()
        loadTask = nil
        if isLoadingArchive { channelID = nil }
    }

    /// The timeline at `now` for `channel`, from the guide plus whatever the archive returned.
    func timeline(for channel: LiveTVChannel, service: LiveTVService, now: Date) -> LiveTVProgrammeTimeline {
        let window = DateInterval(start: now.addingTimeInterval(-LiveTVProgrammePanelLayout.guideLookback),
                                  end: now.addingTimeInterval(LiveTVProgrammeTimeline.lookahead))
        let guide = service.guidePrograms(for: channel, overlapping: window)
        return LiveTVProgrammeTimeline.make(guide: guide, archive: channelID == channel.id ? listings : [],
                                            support: channelID == channel.id ? support : nil,
                                            panelZoneKnown: service.archive.panelZone(for: channel) != nil, now: now)
    }
}

/// Computes the same live entry options in both player surfaces, off the tuning path.
struct LiveTVProgrammePlayerControls<Content: View>: View {
    let service: LiveTVService
    let channel: LiveTVChannel
    let model: LiveTVProgrammeTimelineModel
    @ViewBuilder let content: (LiveTVProgrammePlayerActions?, @escaping (String) -> Void,
                               @escaping (String) -> Void) -> Content

    var body: some View {
        if isLiveOnChannel {
            TimelineView(.periodic(from: .now, by: 15)) { context in
                content(actions(at: context.date), startOver, rewind)
            }
            .task(id: channel.id) { model.load(channel, service: service) }
        } else {
            content(nil, startOver, rewind)
        }
    }

    private var isLiveOnChannel: Bool {
        let session = service.playerSession
        return session.activeArchive == nil && session.playbackChannel?.id == channel.id
            && (session.state == .playing || session.state == .paused)
    }

    private func actions(at now: Date) -> LiveTVProgrammePlayerActions? {
        guard isLiveOnChannel, model.channelID == channel.id else { return nil }
        return LiveTVProgrammePlayerActions(timeline: model.timeline(for: channel, service: service, now: now),
                                             channelID: channel.id, streamID: channel.streamID, now: now)
    }

    private func startOver(origin: String) {
        let now = Date.now
        guard let entry = actions(at: now)?.startOver else { return }
        let start = Int(entry.start.timeIntervalSince1970.rounded(.down))
        let session = service.playerSession
        session.recordPlaybackEvent("programme_start_over", "origin=\(origin) requested_s=\(start) request_min=\(start / 60)")
        let accepted = service.playFromArchive(entry, on: channel)
        session.recordPlaybackEvent("programme_start_over_dispatch", "accepted=\(accepted ? 1 : 0)")
    }

    private func rewind(origin: String) {
        let now = Date.now
        guard let request = actions(at: now)?.rewind else { return }
        let session = service.playerSession
        session.recordPlaybackEvent("programme_live_rewind", "origin=\(origin) requested_min=\(Int(now.timeIntervalSince1970 / 60)) request_min=\(Int(request.requestStart.timeIntervalSince1970 / 60)) path=provider")
        let accepted = service.startArchive(request, on: channel, continuation: true)
        session.recordPlaybackEvent("programme_live_rewind_dispatch", "accepted=\(accepted ? 1 : 0)")
    }
}

struct LiveTVStartOverButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("detail.startOver", systemImage: "arrow.counterclockwise")
                .labelStyle(.titleAndIcon)
                .fixedSize(horizontal: true, vertical: false)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("liveTVPlayerStartOver")
    }
}

enum LiveTVProgrammePanelLayout {
    /// The guide keeps six hours of the past (`EPGLimits.pastRetention`).
    static let guideLookback: TimeInterval = 6 * 60 * 60
    static let cardWidth: CGFloat = 196
    static let cardHeight: CGFloat = 96

    /// The card's last line.
    static func status(_ entry: LiveTVProgrammeTimeline.Entry, now: Date) -> String {
        switch entry.phase {
        case .upcoming:
            return LiveTVWatchDetails.startsInText(start: entry.start, now: now)
        case .current:
            return entry.isPlayable ? "Start over" : LiveTVWatchDetails.remainingText(end: entry.end, now: now)
        case .past:
            return entry.isPlayable ? "Watch again" : (entry.availability.reason ?? "Not available")
        }
    }
}

// MARK: Landscape strip

/// Reference B in landscape: the picture stays up and playing; a strip of programme cards slides
/// over its lower part with day tabs and LIVE. Tapping an earlier programme plays it from the
/// archive; LIVE scrolls back to now and, from the archive, returns to the live stream.
struct LiveTVProgrammeStrip: View {
    let service: LiveTVService
    let channel: LiveTVChannel
    let model: LiveTVProgrammeTimelineModel
    /// The archive request playing, so its card is marked.
    let playingArchive: LiveTVArchiveRequest?
    /// Opens the channel picker (search, categories through the guide's lineup).
    let onChannels: () -> Void
    /// A programme started from the strip.
    let onPlayed: () -> Void
    let onClose: () -> Void
    @State private var selectedDay: Date?
    @State private var scrollTarget: String?

    var body: some View {
        TimelineView(.everyMinute) { context in
            let now = context.date
            let timeline = model.timeline(for: channel, service: service, now: now)
            let days = timeline.days(now: now)
            let day = days.first { $0.id == selectedDay } ?? days.first { $0.entries.contains { $0.phase == .current } } ?? days.first
            VStack(alignment: .leading, spacing: 12) {
                header(days: days, selected: day?.id, now: now)
                if let day, !day.entries.isEmpty {
                    cards(day.entries, now: now, currentID: timeline.current?.id)
                } else {
                    emptyState
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 14)
            .padding(.bottom, 14)
            .background {
                LinearGradient(stops: [.init(color: .black.opacity(0), location: 0),
                                       .init(color: .black.opacity(0.78), location: 0.22),
                                       .init(color: .black.opacity(0.94), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                    .ignoresSafeArea()
            }
        }
        .task(id: channel.id) { model.load(channel, service: service) }
        .accessibilityIdentifier("liveTVProgrammeStrip")
    }

    private func header(days: [LiveTVProgrammeTimeline.Day], selected: Date?, now: Date) -> some View {
        HStack(alignment: .center, spacing: 22) {
            Button(action: onClose) {
                Image(systemName: "chevron.down")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Hide programmes")
            .accessibilityIdentifier("liveTVProgrammeStripClose")
            // Newest day first, like the reference: Today, Yesterday, then dates.
            ForEach(days.prefix(8)) { day in
                Button {
                    selectedDay = day.id
                } label: {
                    Text(day.title)
                        .font(day.id == selected ? .title3.weight(.bold) : .title3.weight(.medium))
                        .foregroundStyle(day.id == selected ? .white : .white.opacity(0.55))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(day.id == selected ? .isSelected : [])
            }
            Spacer(minLength: 12)
            if model.isLoadingArchive, model.support?.source == .xtream {
                ProgressView().tint(.white).controlSize(.small)
            }
            let isFavorite = service.isFavorite(channel)
            Button {
                service.toggleFavorite(channel)
            } label: {
                Image(systemName: isFavorite ? "star.fill" : "star")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(isFavorite ? LiveTVAccent.ember : .white)
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isFavorite ? "Remove \(channel.name) from Favorites" : "Add \(channel.name) to Favorites")
            .accessibilityIdentifier("liveTVProgrammeStripFavorite")
            Button(action: onChannels) {
                Image(systemName: "square.grid.2x2")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Channels")
            .accessibilityHint("Search and switch channel")
            .accessibilityIdentifier("liveTVProgrammeStripChannels")
            liveButton
        }
    }

    /// LIVE: back to now in the strip, and from the archive back to the live stream.
    private var liveButton: some View {
        let isAtLive = playingArchive == nil
        return Button {
            selectedDay = nil
            scrollTarget = "now"
            if !isAtLive {
                service.returnToLive()
                onPlayed()
            }
        } label: {
            HStack(spacing: 7) {
                Circle().fill(isAtLive ? LiveTVAccent.live : Color.white.opacity(0.55)).frame(width: 9, height: 9)
                Text("LIVE").font(.headline.weight(.bold)).tracking(0.4).foregroundStyle(.white)
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 40)
            .background(Capsule().fill(Color.white.opacity(isAtLive ? 0 : 0.14)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isAtLive ? "Show what is on now" : "Return to Live")
        .accessibilityIdentifier("liveTVProgrammeStripLive")
    }

    private func cards(_ entries: [LiveTVProgrammeTimeline.Entry], now: Date, currentID: String?) -> some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal) {
                LazyHStack(spacing: 12) {
                    ForEach(entries) { entry in
                        card(entry, now: now)
                            .id(entry.id == currentID ? "now" : entry.id)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollIndicators(.hidden)
            .scrollClipDisabled()
            .frame(height: LiveTVProgrammePanelLayout.cardHeight)
            .onAppear { proxy.scrollTo(playingArchive?.programmeID ?? "now", anchor: .leading) }
            .onChange(of: scrollTarget) { _, target in
                guard let target else { return }
                withAnimation(.snappy) { proxy.scrollTo(target, anchor: .leading) }
                scrollTarget = nil
            }
        }
    }

    private func card(_ entry: LiveTVProgrammeTimeline.Entry, now: Date) -> some View {
        let isPlaying = playingArchive?.programmeID == entry.id
            || (playingArchive == nil && entry.phase == .current)
        return Button {
            if entry.isPlayable, !isPlaying || entry.phase == .current,
               service.playFromArchive(entry, on: channel) {
                onPlayed()
            }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(entry.start, format: .dateTime.hour().minute())
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(entry.phase == .current ? LiveTVAccent.live : .white.opacity(0.7))
                    if entry.phase == .current {
                        Text("ON NOW").font(.caption2.weight(.heavy)).foregroundStyle(LiveTVAccent.live)
                    }
                }
                Text(entry.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                HStack(spacing: 5) {
                    if entry.isPlayable {
                        Image(systemName: entry.phase == .current ? "backward.end.fill" : "play.fill")
                            .font(.caption2.weight(.bold))
                    }
                    Text(isPlaying && playingArchive != nil ? "Playing" : LiveTVProgrammePanelLayout.status(entry, now: now))
                        .lineLimit(1)
                }
                .font(.caption.weight(.medium))
                .foregroundStyle(entry.isPlayable ? .white : .white.opacity(0.5))
            }
            .padding(12)
            .frame(width: LiveTVProgrammePanelLayout.cardWidth, height: LiveTVProgrammePanelLayout.cardHeight, alignment: .topLeading)
            .background(Color.white.opacity(isPlaying ? 0.2 : 0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(isPlaying ? LiveTVAccent.live : Color.white.opacity(0.12), lineWidth: isPlaying ? 1.5 : 0.5))
            .opacity(entry.phase == .past && !entry.isPlayable ? 0.6 : 1)
        }
        .buttonStyle(.plain)
        .disabled(!entry.isPlayable)
        .accessibilityElement(children: .combine)
        .accessibilityHint(entry.isPlayable ? (entry.phase == .current ? "Plays this programme from its start" : "Plays this programme from the provider's archive") : "")
    }

    private var emptyState: some View {
        Label(service.isGuideLoading || service.isGuideChannelLoading(channel)
              ? "Loading programmes…" : "No programme information for this channel",
              systemImage: "calendar.badge.exclamationmark")
            .font(.subheadline)
            .foregroundStyle(.white.opacity(0.7))
            .frame(height: LiveTVProgrammePanelLayout.cardHeight)
    }
}

// MARK: Portrait timeline

// Build 166: the portrait timeline is `LiveTVWatchProgrammesPane` in LiveTVWatchView.swift.

enum LiveTVTimelineMetrics {
    /// The time column's width: "11:00 AM" fits at the row's text size.
    static let railX: CGFloat = 84
}
#endif
