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

/// Reference B in portrait: the watch screen's timeline under the playing picture. A rail of
/// times with the programme on now highlighted, Start Over beside it, and earlier programmes below
/// with a play control when the archive has them.
struct LiveTVProgrammeTimelineList: View {
    let service: LiveTVService
    let channel: LiveTVChannel
    let model: LiveTVProgrammeTimelineModel
    let playingArchive: LiveTVArchiveRequest?
    let timeline: LiveTVProgrammeTimeline
    let now: Date
    @State private var expandedID: String?

    var body: some View {
        let past = timeline.entries.filter { $0.phase == .past }.reversed()
        let groups = Dictionary(grouping: past) { Calendar.current.startOfDay(for: $0.start) }
        let today = Calendar.current.startOfDay(for: now)
        VStack(alignment: .leading, spacing: 0) {
            if let current = timeline.current {
                dayHeader(LiveTVProgrammeTimeline.dayTitle(Calendar.current.startOfDay(for: current.start), today: today))
                row(current)
            }
            ForEach(groups.keys.sorted(by: >), id: \.self) { day in
                if timeline.current == nil || day != Calendar.current.startOfDay(for: timeline.current!.start) {
                    dayHeader(LiveTVProgrammeTimeline.dayTitle(day, today: today))
                }
                ForEach(groups[day] ?? []) { entry in row(entry) }
            }
            if past.isEmpty, model.isLoadingArchive, model.support?.source == .xtream {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small)
                    Text("Loading earlier programmes…").font(.subheadline).foregroundStyle(Color.siloSecondaryText)
                }
                .padding(.vertical, 12)
            } else if past.isEmpty {
                Text(model.support == nil ? "This channel has no catch-up." : "No earlier programmes in the guide.")
                    .font(.subheadline)
                    .foregroundStyle(Color.siloSecondaryText)
                    .padding(.vertical, 12)
            }
        }
        .accessibilityIdentifier("liveTVWatchTimeline")
    }

    private func dayHeader(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.caption.weight(.bold))
            .tracking(0.8)
            .foregroundStyle(Color.siloSecondaryText)
            .padding(.leading, LiveTVTimelineMetrics.railX + 22)
            .padding(.top, 14)
            .padding(.bottom, 6)
    }

    private func row(_ entry: LiveTVProgrammeTimeline.Entry) -> some View {
        let isCurrent = entry.phase == .current
        let isPlaying = playingArchive?.programmeID == entry.id
        let isExpanded = expandedID == entry.id
        return HStack(alignment: .top, spacing: 0) {
            Text(entry.start, format: .dateTime.hour().minute())
                .font(isCurrent ? .subheadline.weight(.bold) : .subheadline)
                .monospacedDigit()
                .foregroundStyle(isCurrent ? Color.siloOnSurface : Color.siloSecondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: LiveTVTimelineMetrics.railX - 8, alignment: .trailing)
                .padding(.top, 2)
            ZStack(alignment: .top) {
                Rectangle().fill(Color.white.opacity(0.14)).frame(width: 1.5)
                Circle()
                    .fill(isCurrent || isPlaying ? LiveTVAccent.live : Color.white.opacity(0.4))
                    .frame(width: isCurrent ? 12 : 7, height: isCurrent ? 12 : 7)
                    .padding(.top, isCurrent ? 5 : 7)
            }
            .frame(width: 16)
            .padding(.horizontal, 3)
            VStack(alignment: .leading, spacing: 6) {
                Button {
                    withAnimation(.snappy(duration: 0.2)) { expandedID = isExpanded ? nil : entry.id }
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(entry.title)
                            .font(isCurrent ? .headline : .body)
                            .foregroundStyle(entry.phase == .past && !entry.isPlayable ? Color.siloSecondaryText : Color.siloOnSurface)
                            .lineLimit(isExpanded ? nil : 1)
                            .multilineTextAlignment(.leading)
                        if isCurrent {
                            GeometryReader { proxy in
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.white.opacity(0.14))
                                    Capsule().fill(LiveTVAccent.live)
                                        .frame(width: max(4, proxy.size.width * LiveTVWatchDetails.progress(start: entry.start, end: entry.end, now: now)))
                                }
                            }
                            .frame(width: 150, height: 4)
                        }
                        if isExpanded {
                            Text("\(entry.start.formatted(date: .omitted, time: .shortened)) – \(entry.end.formatted(date: .omitted, time: .shortened)) · \(LiveTVWatchDetails.durationText(start: entry.start, end: entry.end))")
                                .font(.caption)
                                .foregroundStyle(Color.siloSecondaryText)
                            if let summary = entry.summary {
                                Text(summary)
                                    .font(.subheadline)
                                    .foregroundStyle(Color.siloOnSurface.opacity(0.88))
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            if !entry.isPlayable, entry.phase == .past, let reason = entry.availability.reason {
                                Text(reason).font(.caption).foregroundStyle(Color.siloSecondaryText)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint(isExpanded ? "Hides the description" : "Shows the description")
            }
            .padding(.leading, 6)
            trailingControl(entry, isPlaying: isPlaying)
        }
        .padding(.vertical, isCurrent ? 10 : 8)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func trailingControl(_ entry: LiveTVProgrammeTimeline.Entry, isPlaying: Bool) -> some View {
        if isPlaying {
            Text("PLAYING")
                .font(.caption2.weight(.heavy))
                .foregroundStyle(LiveTVAccent.live)
                .frame(minHeight: 32)
        } else if entry.phase == .current, entry.isPlayable {
            Button {
                service.playFromArchive(entry, on: channel)
            } label: {
                Label("START", systemImage: "backward.end.fill")
                    .font(.footnote.weight(.bold))
                    .tracking(0.6)
                    .foregroundStyle(Color.siloOnSurface)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .background(LiveTVSurface.row, in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Start Over")
            .accessibilityHint("Plays \(entry.title) from its start")
            .accessibilityIdentifier("liveTVWatchStartOver")
        } else if entry.phase == .past, entry.isPlayable {
            Button {
                service.playFromArchive(entry, on: channel)
            } label: {
                Image(systemName: "play.fill")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.siloOnSurface)
                    .frame(width: 34, height: 34)
                    .background(LiveTVSurface.row, in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Play \(entry.title)")
            .accessibilityHint("Plays this programme from the provider's archive")
        }
    }
}

enum LiveTVTimelineMetrics {
    /// The time column's width: "11:00 AM" fits at the row's text size.
    static let railX: CGFloat = 84
}
#endif
