#if os(iOS)
import SwiftUI

/// Archive navigation for iPhone. The directory reads the local channel catalog; opening a
/// channel loads only its own programme timeline, without opening a video connection.
struct LiveTVCatchUpBrowser: View {
    let service: LiveTVService
    @State private var query = ""
    @State private var channels: [LiveTVChannel] = []
    @State private var selected: LiveTVChannel?
    @State private var isLoading = true
    @State private var hasMore = false
    @State private var emptyReason: String?
    @State private var paging: Task<Void, Never>?
    private static let pageSize = 60

    private struct Search: Equatable {
        let provider: UUID?
        let revision: Int
        let query: String
    }

    private var search: Search {
        Search(provider: service.selectedProviderID, revision: service.channelCatalogRevision, query: query)
    }

    var body: some View {
        Group {
            if let selected {
                LiveTVCatchUpProgrammes(service: service, channel: selected) { self.selected = nil }
                    .id(selected.id)
            } else {
                directory
            }
        }
        .navigationTitle("Catch Up")
        .navigationBarTitleDisplayMode(.inline)
        .liveTVPageBackground()
        .modifier(LiveTVChannelCover(service: service, presenter: .list, isEnabled: true))
        .onAppear { service.presentation.surfaceAppeared(.list) }
        .task(id: search) { await load(search) }
        .onChange(of: service.selectedProviderID) { selected = nil }
        .onDisappear { paging?.cancel(); paging = nil }
        .accessibilityIdentifier("liveTVCatchUpBrowser")
    }

    private var directory: some View {
        VStack(spacing: 0) {
            if service.selectedProvider?.kind == .xtream {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Color.kyroSecondaryText).accessibilityHidden(true)
                    TextField("Find catch-up channels", text: $query)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .submitLabel(.search)
                        .accessibilityIdentifier("liveTVCatchUpSearch")
                    if !query.isEmpty {
                        Button { query = "" } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(Color.kyroSecondaryText)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Clear search")
                    }
                }
                .liveDirectorySearch()
                .liveDirectoryBand()
            }
            if isLoading {
                ProgressView("Finding catch-up channels…").frame(maxHeight: .infinity)
            } else if channels.isEmpty {
                ContentUnavailableView {
                    Label(query.isEmpty ? "No Catch-Up Channels" : "No Matching Channels",
                          systemImage: "clock.arrow.circlepath")
                } description: {
                    Text(query.isEmpty
                         ? emptyReason ?? "Only supported Xtream archives appear here."
                         : "Try another channel name or clear the search.")
                }
            } else {
                List {
                    ForEach(channels) { channel in
                        Button { selected = channel } label: {
                            HStack(spacing: 12) {
                                LiveTVChannelLogo(channel: channel, size: CGSize(width: 40, height: 36))
                                    .frame(width: 44, height: 44)
                                    .background(Color.kyroSurfaceElevated, in: RoundedRectangle(cornerRadius: 9))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(channel.name).fontWeight(.medium).foregroundStyle(Color.kyroOnSurface)
                                    Text(channel.category).font(.caption).foregroundStyle(Color.kyroSecondaryText)
                                }
                                Spacer(minLength: 8)
                                Image(systemName: "chevron.forward").font(.caption)
                                    .foregroundStyle(Color.kyroSecondaryText).accessibilityHidden(true)
                            }
                            .frame(minHeight: 56)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .liveDirectoryListRow()
                    }
                    if hasMore {
                        Button(paging == nil ? "More Channels" : "Loading more…", action: loadMore)
                            .disabled(paging != nil)
                    }
                }
                .liveDirectoryList()
                .scrollContentBackground(.hidden)
                .scrollDismissesKeyboard(.immediately)
            }
        }
    }

    private func load(_ expected: Search) async {
        paging?.cancel()
        paging = nil
        isLoading = true
        channels = []
        hasMore = false
        emptyReason = nil
        guard let provider = expected.provider else { isLoading = false; return }
        if !expected.query.isEmpty {
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
        }
        let page = await service.catchUpChannels(providerID: provider, query: expected.query, offset: 0, limit: Self.pageSize)
        let reason = page.isEmpty && expected.query.isEmpty ? await service.catchUpEmptyReason(providerID: provider) : nil
        guard !Task.isCancelled, search == expected else { return }
        channels = page
        emptyReason = reason
        hasMore = page.count == Self.pageSize
        isLoading = false
    }

    private func loadMore() {
        guard paging == nil, let provider = search.provider else { return }
        let expected = search
        let offset = channels.count
        paging = Task {
            let page = await service.catchUpChannels(providerID: provider, query: expected.query,
                                                     offset: offset, limit: Self.pageSize)
            guard !Task.isCancelled, search == expected else { return }
            channels.append(contentsOf: page)
            hasMore = page.count == Self.pageSize
            paging = nil
        }
    }
}

private struct LiveTVCatchUpProgrammes: View {
    let service: LiveTVService
    let channel: LiveTVChannel
    let showChannels: () -> Void
    @State private var model = LiveTVProgrammeTimelineModel()
    @State private var failure: String?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let timeline = model.timeline(for: channel, service: service, now: context.date)
            let days = LiveTVProgrammeTimeline(entries: timeline.entries.filter { $0.phase == .past })
                .days(now: context.date)
            List {
                Section {
                    Button("All Catch-Up Channels", systemImage: "chevron.left") {
                        model.cancel()
                        showChannels()
                    }
                    Text(channel.name).kyroSectionHeading()
                    if let failure { Label(failure, systemImage: "exclamationmark.circle") }
                    if model.channelID == nil || model.isLoadingArchive {
                        ProgressView("Loading programmes…")
                    } else if model.archiveListingFailed {
                        Text("The provider’s archive list didn’t load. Available guide programmes are shown.")
                    } else if days.isEmpty {
                        Text("No earlier programmes were found for this channel.")
                    } else if let earliest = timeline.entries.first(where: { $0.phase == .past && $0.isPlayable }) {
                        Text("Earliest replay listed: \(earliest.start.formatted(date: .abbreviated, time: .shortened)).")
                            .foregroundStyle(Color.kyroSecondaryText)
                    } else {
                        Text("Earlier programmes are listed, but none are marked as available for replay.")
                            .foregroundStyle(Color.kyroSecondaryText)
                    }
                }
                .liveDirectoryListRow()
                ForEach(days) { day in
                    Section {
                        ForEach(Array(day.entries.reversed())) { entry in
                            if entry.isPlayable {
                                Button { play(entry.id) } label: {
                                    HStack {
                                        programme(entry)
                                        Spacer(minLength: 8)
                                        Image(systemName: "play.circle").accessibilityHidden(true)
                                    }
                                }
                                .accessibilityHint("Plays this programme from the provider’s archive")
                            } else {
                                programme(entry)
                            }
                        }
                    } header: {
                        Text(day.title).textCase(nil).kyroSectionHeading()
                            .foregroundStyle(Color.kyroOnSurface)
                    }
                    .liveDirectoryListRow()
                }
            }
            .liveDirectoryList()
            .scrollContentBackground(.hidden)
        }
        .onAppear { model.load(channel, service: service) }
    }

    private func programme(_ entry: LiveTVProgrammeTimeline.Entry) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(entry.title).foregroundStyle(Color.kyroOnSurface)
            Text(entry.start.formatted(date: .omitted, time: .shortened) + (entry.isPlayable ? "" : " · Unavailable"))
                .font(.footnote).foregroundStyle(Color.kyroSecondaryText)
        }
        .frame(minHeight: 44, alignment: .leading)
    }

    private func play(_ id: String) {
        switch service.presentation.phase {
        case .pictureInPicture, .restoring:
            failure = "Close Picture in Picture before starting Catch Up."
            return
        default:
            break
        }
        let timeline = model.timeline(for: channel, service: service, now: .now)
        guard let provider = service.selectedProviderID,
              channel.id.hasPrefix(provider.uuidString + ":"), service.canPlay(channel),
              let entry = timeline.entries.first(where: { $0.id == id && $0.phase == .past && $0.isPlayable }),
              service.playFromArchive(entry, on: channel) else {
            failure = "This programme is no longer available from the archive."
            return
        }
        if service.sportsPlaybackIsActive { service.sportsPlayback.ordinaryPlaybackStarted() }
        _ = service.presentation.select(channel, from: .list)
        failure = nil
    }
}
#endif
