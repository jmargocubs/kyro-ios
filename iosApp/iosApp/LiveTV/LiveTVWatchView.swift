#if os(iOS)
import AetherEngine
import SwiftUI

/// The portrait watch screen, opened by choosing a channel in the guide on iPhone.
///
/// Build 13: a compact header (minimize, channel, Channels, favorite),
/// the 16:9 frame hosting the one Live TV session's engine surface, the programme playing with
/// LIVE / Return to Live, and the programme timeline underneath, newest first, where an earlier
/// programme plays from the provider's archive in one tap without leaving the screen. The header's
/// Channels control swaps the timeline for the regular guide; a guide tap retunes the same session
/// in place. Full Screen hands the stream to the existing full-screen player, and Picture in
/// Picture goes through the same presentation as that player, so no second engine, session or
/// audio claim exists.
struct LiveTVWatchView: View {
    @Bindable var service: LiveTVService
    let presenter: LiveTVPresenter

    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab: LiveTVWatchTab = .details
    /// The guide tab mounts on first use and then stays, so its scroll position, filters and
    /// search survive switching to Details and back.
    @State private var hasOpenedGuide = false
    @State private var controls = LiveTVControlsVisibility(scheduler: LiveTVTaskScheduler())
    @State private var isShowingPlayerSettings = false
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverEnabled
    @State private var pictureInPicture = PictureInPictureCoordinator.shared
    @State private var orientationCoordinator = PlayerOrientationCoordinator.shared
    /// Lightweight stream metadata for Details badges; it does not read live diagnostics.
    @State private var quality = LiveTVWatchQualityMonitor()
    /// The channel last shown, so the screen keeps its content while the cover animates away.
    @State private var lastChannel: LiveTVChannel?
    /// The presentation this screen appeared under; see `LiveTVPresentation.presentationEpoch`.
    @State private var presentedEpoch: Int?
    /// True only after the nested full-screen Aether surface has bound. Until then the portrait
    /// surface remains mounted, preventing the previously observed empty-frame handoff.
    @State private var fullscreenSurfaceMounted = false
    /// Build 166: catch-up capability and the archive's listings behind the timeline.
    @State private var timelineModel = LiveTVProgrammeTimelineModel()
    /// Build 166: bumped by LIVE so the timeline scrolls back to what is playing.
    @State private var scrollToNowToken = 0
    @State private var pendingMinimize: LiveTVWatchMinimizeRequest?
    @State private var showRewindUnavailable = false

    private var presentation: LiveTVPresentation { service.presentation }
    private var session: LiveTVPlayerSession { service.playerSession }
    private var mode: LiveTVWatchSurfaceMode {
        .make(phase: presentation.phase, isExpanded: presentation.isWatchExpanded,
              isExpandedSurfaceMounted: fullscreenSurfaceMounted)
    }
    private var channel: LiveTVChannel? { mode.channel ?? lastChannel }

    var body: some View {
        let _ = KyroPerformanceDiagnostics.event("Watch body", .watchBody)
        VStack(spacing: 0) {
            header
            playerFrame
            if let channel {
                LiveTVWatchNowPlayingRow(service: service, channel: channel, playingArchive: playingArchive) {
                    select(.details)
                    scrollToNowToken &+= 1
                }
                Divider().opacity(0.5)
            }
            tabContent
        }
        .liveTVPageBackground()
        .tint(LiveTVAccent.primaryText)
        // A full-screen cover hides the app root's overlay, so the watch screen carries its own.
        .kyroPerformanceOverlay()
        .kyroGuidePerformanceScope("watch", isVisible: tab == .guide)
        .task(id: presentation.presentationEpoch) { [epoch = presentation.presentationEpoch] in
            // SwiftUI keeps the same cover mounted on a rapid reselect. Claim the new selection
            // even then, without letting a canceled task claim it for the outgoing presenter.
            guard !Task.isCancelled, epoch == presentation.presentationEpoch,
                  let channel = presentation.channel(for: presenter) else { return }
            pendingMinimize = nil
            presentedEpoch = epoch
            lastChannel = channel
            service.playPresentedChannel(channel)
            service.attachPictureInPicture()
        }
        .onAppear {
            orientationCoordinator.watchScreenDidAppear()
            // Build 68.1: shows on the next device run whether the screen is rebuilt while the app
            // goes to the background, and under which presentation.
            KyroLifecycleJournal.record("livetv", "watch_appear",
                                        "\(LiveTVPresentation.journalName(presentation.phase)) epoch=\(presentedEpoch ?? -1) pip_engaged=\(pictureInPicture.ownsEngagedSession(session)) app=\(KyroLifecycleJournal.applicationStateName())")
            attachQualityObservation()
            controls.setAccessibilityPinned(isVoiceOverEnabled)
            syncControls()
        }
        .onChange(of: isVoiceOverEnabled) { _, enabled in controls.setAccessibilityPinned(enabled) }
        .onChange(of: orientationCoordinator.observedOrientation) { _, orientation in
            if orientation == .landscape {
                expandForDeviceRotation()
            } else if presentation.isWatchExpandedByRotation {
                LiveTVCoverTransition.immediate { presentation.collapseWatch() }
            }
        }
        .onChange(of: mode.channel?.id) { oldValue, newValue in
            if let current = mode.channel { lastChannel = current }
            guard oldValue != newValue else { return }
            pendingMinimize = nil
            quality.reset(for: newValue)
            if oldValue != nil, newValue != nil { controls.channelChanged() }
        }
        .onChange(of: session.engine != nil) { _, _ in
            attachQualityObservation()
        }
        // Engine creation and portrait playback begin in the same run-loop turn. Keep the
        // observation tied to the actual engine identity as well as the channel, so an engine
        // that appears after the cover's first onAppear is attached without Stats being opened.
        // This is lifecycle-driven, not a metadata polling loop.
        .task(id: qualityObservationKey) {
            attachQualityObservation()
        }
        .onChange(of: mode.hostsSurface) { _, hostsSurface in
            // Back from full screen: the full-screen player cancelled its own controls; re-read
            // the session here so ours hide again.
            guard hostsSurface else { return }
            attachQualityObservation()
            syncControls()
            controls.interact()
        }
        .onChange(of: presentation.isWatchExpanded) { _, expanded in
            if !expanded { fullscreenSurfaceMounted = false }
            if !expanded, mode.hostsSurface { orientationCoordinator.watchScreenDidAppear() }
        }
        .onChange(of: session.state) {
            syncControls()
            resolveMinimize()
        }
        .onChange(of: pictureInPicture.hasSource) { resolveMinimize() }
        .onChange(of: pictureInPicture.isPossible) { resolveMinimize() }
        .task(id: pendingMinimize) { [request = pendingMinimize] in
            guard let request else { return }
            try? await Task.sleep(for: .seconds(10))
            if !Task.isCancelled, pendingMinimize == request { pendingMinimize = nil }
        }
        // Picture in Picture started from a button: the window takes the stream and this cover
        // closes, exactly as the full-screen player's does. AVKit's restore re-presents it.
        .onChange(of: pictureInPicture.controlStartToken) { _, _ in
            // Expanded, the full-screen player above hands the stream over and closes both.
            guard pictureInPicture.ownsEngagedSession(session), !presentation.isWatchExpanded,
                  presentedEpoch == presentation.presentationEpoch else { return }
            presentation.pictureInPictureStartedFromControl()
            dismiss()
        }
        // Automatic Picture in Picture on leaving the app keeps this cover; coming back lands on
        // it, so end the window into it. Expanded, the full-screen player does this itself.
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { pendingMinimize = nil }
            guard phase == .active, !presentation.isWatchExpanded else { return }
            pictureInPicture.stopForReturnToPresentedPlayer(owner: session)
        }
        .onDisappear {
            pendingMinimize = nil
            timelineModel.cancel()
            // A full-screen cover may make SwiftUI report this view as disappeared before its
            // player activates. Keep the landscape permission during that one-surface handoff.
            if !presentation.isWatchExpanded { orientationCoordinator.watchScreenDidDisappear() }
            controls.cancel()
            // Close stops the session itself. This only catches the screen being taken down some
            // other way, and only while it is still the presentation that owns the stream: an
            // earlier screen finishing its dismissal must not stop what a newer one is playing.
            // Build 68.1: never while the Picture in Picture window is starting or showing this
            // session; the window owns it until it closes or the app restores into a cover.
            let isPictureInPictureEngaged = pictureInPicture.ownsEngagedSession(session)
            let stops = LiveTVWatchScreen.shouldStopWhenWatchScreenDisappears(
                presentation: presentation, presentedAt: presentedEpoch,
                isPictureInPictureEngaged: isPictureInPictureEngaged)
            KyroLifecycleJournal.record("livetv", "watch_disappear",
                                        "\(LiveTVPresentation.journalName(presentation.phase)) epoch=\(presentedEpoch ?? -1) pip_engaged=\(isPictureInPictureEngaged) app=\(KyroLifecycleJournal.applicationStateName()) stop=\(stops)")
            if stops {
                session.stop(source: .viewLifecycle)
            }
        }
        .fullScreenCover(isPresented: Binding(
            get: { presentation.isWatchExpanded && mode.channel != nil },
            set: { if !$0 { presentation.collapseWatch() } }
        )) {
            if let channel = mode.channel {
                LiveTVPlayerView(channel: channel, channels: service.channels, session: session,
                                 service: service,
                                 naturalRotation: presentation.isWatchExpandedByRotation,
                                 onCollapse: { LiveTVCoverTransition.immediate { presentation.collapseWatch() } },
                                 onSurfaceMounted: { fullscreenSurfaceMounted = true },
                                 onSurfaceDismounted: { fullscreenSurfaceMounted = false })
            }
        }
    }

    // MARK: Player frame

    private var playerFrame: some View {
        ZStack {
            Color.black
            switch mode {
            case .video(let channel):
                video(channel)
            case .expanded:
                // Reached only after the incoming full-screen surface reported that it mounted.
                EmptyView()
            case .pictureInPicture:
                placeholder(symbol: "pip", title: "Playing in Picture in Picture")
            case .none:
                EmptyView()
            }
        }
        .aspectRatio(16 / 9, contentMode: .fit)
        .frame(maxWidth: .infinity)
        .clipped()
        .background(Color.black.ignoresSafeArea(edges: .top))
        .foregroundStyle(.white)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("liveTVWatchPlayer")
        .alert("Couldn’t load Catch Up", isPresented: $showRewindUnavailable) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("The provider’s replay could not be opened. You’re still watching live.")
        }
    }

    @ViewBuilder
    private func video(_ channel: LiveTVChannel) -> some View {
        if let aether = (session.engine as? AetherLiveTVEngine)?.engine {
            // Mounted only while this frame shows the stream. The full-screen player binds its
            // own surface; the engine moves its one layer to whichever surface is bound last.
            ZStack {
                AetherPlayerSurface(engine: aether)
                LiveTVSubtitleLayer(engine: aether)
                LiveTVAudioArtwork(engine: aether, channel: channel)
            }
                .task {
                    service.attachPictureInPicture()
                    presentation.watchScreenDidAppear(channel)
                }
        }
        Color.clear
            .contentShape(Rectangle())
            .onTapGesture { controls.toggle() }
        LiveTVInlineStatusOverlay(state: session.state, errorMessage: session.errorMessage) {
            if session.canRetry {
                Button("Retry") {
                    controls.interact()
                    session.retry()
                }
                .buttonStyle(.borderedProminent)
                .tint(LiveTVAccent.primary)
                .accessibilityHint(playingArchive == nil ? "Reconnects this channel" : "Requests this programme again")
            }
            // Build 166: a catch-up failure never strands the viewer on a dead archive.
            if playingArchive != nil {
                Button("Watch Live") {
                    controls.interact()
                    service.returnToLive()
                }
                .buttonStyle(.bordered)
                .tint(.white)
                .accessibilityHint("Plays the channel live")
                .accessibilityIdentifier("liveTVWatchFailureWatchLive")
            }
        }
        controlsOverlay(channel)
            .opacity(controls.isVisible ? 1 : 0)
            .allowsHitTesting(controls.isVisible)
            .animation(.easeInOut(duration: 0.2), value: controls.isVisible)
        // Keep the existing archive transport; live shows schedule progress, not a seek thumb.
        if let archive = playingArchive, session.state != .failed {
            LiveTVWatchArchiveChrome(service: service, request: archive, isVisible: controls.isVisible) {
                controls.interact()
            }
            .opacity(controls.isVisible ? 1 : 0)
            .allowsHitTesting(controls.isVisible)
            .animation(.easeInOut(duration: 0.2), value: controls.isVisible)
        } else if playingArchive == nil, session.state == .playing || session.state == .paused {
            LiveTVWatchLiveProgress(service: service, channel: channel, isVisible: controls.isVisible)
                .opacity(controls.isVisible ? 1 : 0)
                .allowsHitTesting(false)
                .accessibilityHidden(!controls.isVisible)
        }
    }

    /// Settings, Picture in Picture and Full Screen at the trailing corner and the transport
    /// control in the middle. Close lives in the header above the picture (Build 166), and the
    /// programme is named on the line below it, so nothing is written over the picture.
    private func controlsOverlay(_ channel: LiveTVChannel) -> some View {
        LiveTVInlineControlsOverlay(transport: LiveTVTransportControl(state: session.state)) {
            controls.interact()
            session.togglePlayback()
        } leading: {
            if playingArchive == nil, session.state == .playing || session.state == .paused {
                TimelineView(.everyMinute) { context in
                    if rewindRequest(for: channel, now: context.date) != nil {
                        LiveTVInlineIconButton(symbol: "gobackward", label: "Rewind live via Catch Up",
                                               identifier: "liveTVWatchRewindLive") {
                            controls.interact()
                            // Revalidate at the tap: the minute/programme/stream can have changed.
                            if let request = rewindRequest(for: channel, now: .now),
                               service.startArchive(request, on: channel) { return }
                            showRewindUnavailable = true
                        }
                        .accessibilityHint("Loads an earlier minute from the provider, not a live buffer")
                    }
                }
            }
        } trailing: {
            // Build 166: the compact quality popover, separate from audio and subtitle settings.
            LiveTVQualityMenuButton(service: service, channel: channel,
                                    detectedLabel: quality.badges.first?.text) { presenting in
                isShowingPlayerSettings = presenting
                syncControls()
                if !presenting { controls.interact() }
            }
            if let aether = (session.engine as? AetherLiveTVEngine)?.engine {
                LiveTVBasicControlsButton(engine: aether) { presenting in
                    isShowingPlayerSettings = presenting
                    syncControls()
                    // Build 162: closing settings brings the controls back for a full idle period.
                    if !presenting { controls.interact() }
                }
            }
            if pictureInPicture.isSupported, pictureInPicture.hasSource {
                LiveTVInlineIconButton(symbol: "pip.enter", label: "Picture in Picture",
                                       identifier: "liveTVWatchPictureInPicture") {
                    pendingMinimize = nil
                    controls.interact()
                    pictureInPicture.toggle()
                }
                .disabled(!pictureInPicture.isPossible)
            }
            LiveTVInlineIconButton(symbol: "arrow.up.left.and.arrow.down.right", label: "Full Screen",
                                   identifier: "liveTVWatchFullScreen") {
                expand()
            }
        }
    }

    private func placeholder(symbol: String, title: String) -> some View {
        VStack(spacing: 6) {
            Image(systemName: symbol).font(.title2)
            Text(title).font(.subheadline.weight(.semibold))
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Header and lower pane

    /// The reference's compact header: close at the leading edge, the channel's name centred,
    /// Channels (the guide) and favorite at the trailing edge.
    private var header: some View {
        HStack(spacing: 0) {
            Button(action: minimize) {
                Image(systemName: pendingMinimize == nil ? "chevron.down" : "hourglass")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.kyroOnSurface)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!pictureInPicture.isSupported || session.state == .failed || session.state == .stopped)
            .accessibilityLabel(pendingMinimize == nil ? "Minimize player" : "Cancel pending Picture in Picture")
            .accessibilityHint("Keeps playback in Picture in Picture when the stream is ready")
            .accessibilityIdentifier("liveTVWatchMinimize")
            Button(action: close) {
                Image(systemName: "xmark")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.kyroOnSurface)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Stop Live TV")
            .accessibilityHint("Stops playback and closes the player")
            .accessibilityIdentifier("liveTVWatchStop")
            Spacer(minLength: 0)
            Button {
                select(tab == .guide ? .details : .guide)
            } label: {
                Image(systemName: tab == .guide ? "list.bullet.below.rectangle" : "square.grid.2x2")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(tab == .guide ? LiveTVAccent.primaryText : Color.kyroOnSurface)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tab == .guide ? "Programmes" : "Channels")
            .accessibilityHint(tab == .guide ? "Shows this channel's programmes" : "Shows the guide to switch channel")
            .accessibilityIdentifier("liveTVWatchTab.\(tab == .guide ? LiveTVWatchTab.details.rawValue : LiveTVWatchTab.guide.rawValue)")
            if let channel {
                let isFavorite = service.isFavorite(channel)
                Button {
                    service.toggleFavorite(channel)
                } label: {
                    Image(systemName: isFavorite ? "star.fill" : "star")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(isFavorite ? LiveTVAccent.ember : Color.kyroOnSurface)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isFavorite ? "Remove \(channel.name) from Favorites" : "Add \(channel.name) to Favorites")
                .accessibilityIdentifier("liveTVWatchFavorite")
            }
        }
        .padding(.horizontal, 6)
        .frame(height: 48)
        .overlay {
            Text(channel?.name ?? "")
                .font(.headline)
                .foregroundStyle(Color.kyroOnSurface)
                .lineLimit(1)
                .padding(.horizontal, 104)
                .accessibilityAddTraits(.isHeader)
        }
        .background(LiveTVSurface.canvas)
    }

    /// The timeline, or the guide once Channels has been opened. The guide mounts on first use
    /// and then stays, so its scroll position, filters and search survive switching back.
    private var tabContent: some View {
        ZStack {
            if hasOpenedGuide {
                LiveTVWatchGuideTab(service: service, activeChannelID: mode.channel?.id,
                                    inheritsGuideContext: presenter == .guide, tune: switchTo)
                    .equatable()
                    .opacity(tab == .guide ? 1 : 0)
                    .allowsHitTesting(tab == .guide)
                    .accessibilityHidden(tab != .guide)
            }
            if tab == .details, let channel {
                LiveTVWatchProgrammesPane(service: service, channel: channel, model: timelineModel,
                                          playingArchive: playingArchive, scrollToNowToken: scrollToNowToken)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    /// The catch-up or Start Over request playing on the channel shown, if any.
    private var playingArchive: LiveTVArchiveRequest? {
        guard let archive = session.activeArchive, archive.channelID == channel?.id else { return nil }
        return archive
    }

    // MARK: Actions

    private func select(_ item: LiveTVWatchTab) {
        if item == .guide {
            pendingMinimize = nil
            hasOpenedGuide = true
        }
        tab = item
    }

    /// A channel chosen in the Guide tab plays here, through the same session.
    private func switchTo(_ selected: LiveTVChannel) {
        pendingMinimize = nil
        switch LiveTVWatchSwitch.resolve(selectedChannelID: selected.id, activeChannelID: mode.channel?.id) {
        case .alreadyPlaying:
            if session.state == .failed { session.retry() }
        case .retune:
            guard service.playFromPlayerPicker(selected) else { return }
            lastChannel = selected
        }
        controls.interact()
    }

    /// Explicit close is separate from the expanded player's minimize chevron.
    private func close() {
        pendingMinimize = nil
        controls.cancel()
        session.stop(source: .viewer)
        dismiss()
    }

    /// Wait for this tune's PiP source without changing tabs or losing search context.
    private func minimize() {
        if pendingMinimize != nil { pendingMinimize = nil; return }
        pendingMinimize = minimizeIdentity
        resolveMinimize()
    }

    private var minimizeIdentity: LiveTVWatchMinimizeRequest? {
        guard mode.hostsSurface, let channelID = mode.channel?.id, let presentedEpoch,
              presentedEpoch == presentation.presentationEpoch,
              session.activeChannelID == channelID, scenePhase == .active else { return nil }
        return .init(epoch: presentedEpoch, tune: session.controller.tuneID, channelID: channelID)
    }

    private func resolveMinimize() {
        guard let request = pendingMinimize else { return }
        switch request.action(current: minimizeIdentity, state: session.state, supported: pictureInPicture.isSupported,
                              ready: pictureInPicture.hasSource && pictureInPicture.isPossible,
                              engaged: pictureInPicture.isEngaged) {
        case .wait: break
        case .start:
            pendingMinimize = nil
            controls.cancel()
            pictureInPicture.toggle()
        case .cancel: pendingMinimize = nil
        }
    }

    private func rewindRequest(for channel: LiveTVChannel, now: Date) -> LiveTVArchiveRequest? {
        guard mode.channel?.id == channel.id, session.activeChannelID == channel.id,
              session.activeArchive == nil, session.state == .playing || session.state == .paused,
              timelineModel.channelID == channel.id, timelineModel.support?.isPlaybackImplemented == true,
              service.isChannelVisible(channel) else { return nil }
        return timelineModel.timeline(for: channel, service: service, now: now)
            .rewindFromLive(channel: channel, confirmedListings: timelineModel.listings, now: now,
                            isPlaceholder: LiveTVEventChannel.isPlaceholderTitle)
    }

    private func expand() {
        pendingMinimize = nil
        controls.cancel()
        LiveTVCoverTransition.immediate { presentation.expandWatch() }
    }

    private func expandForDeviceRotation() {
        guard mode.hostsSurface, !presentation.isWatchExpanded,
              !orientationCoordinator.suppressNaturalExpansionUntilUpright else { return }
        pendingMinimize = nil
        controls.cancel()
        LiveTVCoverTransition.immediate { presentation.expandWatch(byRotation: true) }
    }

    /// Build 162: a playback-state change while settings are open no longer arms the hide timer
    /// under the sheet.
    private func syncControls() {
        controls.update(state: session.state, isOverlayPresented: isShowingPlayerSettings)
    }

    private func attachQualityObservation() {
        quality.attach(
            to: (session.engine as? AetherLiveTVEngine)?.engine,
            channelID: mode.channel?.id ?? lastChannel?.id)
    }

    private var qualityObservationKey: String {
        let engineID = (session.engine as? AetherLiveTVEngine).map { ObjectIdentifier($0.engine) }
        return "\(mode.channel?.id ?? lastChannel?.id ?? ""):\(engineID.map(String.init(describing:)) ?? "none")"
    }
}

/// The Guide tab, insulated from the watch screen's own updates.
///
/// The watch screen redraws on playback state, control visibility, Picture in Picture readiness
/// and, while Details shows, engine metadata. Build 59 passed the guide a context holding a fresh
/// closure each time, which SwiftUI cannot compare, so every one of those redraws rebuilt the guide
/// body and every visible row, mounted behind Details too (measured on macOS: 14 row closures and
/// 14 row bodies per parent update). The guide now updates only for its own state, the service
/// it observes, and a change of playing channel.
private struct LiveTVWatchGuideTab: View, Equatable {
    let service: LiveTVService
    let activeChannelID: String?
    let inheritsGuideContext: Bool
    /// Always this watch screen's `switchTo`, which reaches its state through shared storage.
    let tune: (LiveTVChannel) -> Void

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.service === rhs.service && lhs.activeChannelID == rhs.activeChannelID
            && lhs.inheritsGuideContext == rhs.inheritsGuideContext
    }

    var body: some View {
        NavigationStack {
            LiveTVGuideView(service: service, watch: LiveTVGuideWatchContext(
                activeChannelID: activeChannelID, inheritsGuideContext: inheritsGuideContext, tune: tune))
        }
    }
}

/// Build 166: the line under the portrait player, after the reference: what is playing, the
/// channel and its window, and LIVE. LIVE is red while live; from the archive it is the Return to
/// Live control.
private struct LiveTVWatchNowPlayingRow: View {
    let service: LiveTVService
    let channel: LiveTVChannel
    let playingArchive: LiveTVArchiveRequest?
    let onLive: () -> Void

    var body: some View {
        TimelineView(.everyMinute) { context in
            let now = context.date
            let model = LiveTVWatchNowPlaying.make(
                channelName: channel.name, category: channel.category, archive: playingArchive,
                live: LiveTVNowPlayingInfo.make(
                    programs: service.guidePrograms(for: channel, overlapping: DateInterval(start: now, duration: 6 * 60 * 60)),
                    fallback: service.isGuideStale ? LiveTVProgramPair(current: nil, next: nil) : service.programPair(for: channel, at: now),
                    now: now, isPlaceholder: LiveTVEventChannel.isPlaceholderTitle))
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(model.title)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Color.kyroOnSurface)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        if let tag = model.tag {
                            Text(tag)
                                .font(.caption2.weight(.heavy))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(LiveTVAccent.primary, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }
                        Text(model.subtitle)
                            .font(.subheadline)
                            .foregroundStyle(Color.kyroSecondaryText)
                            .lineLimit(1)
                    }
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: 8)
                liveControl(isLive: model.isLive)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .accessibilityIdentifier("liveTVWatchNowPlaying")
    }

    /// The reference's LIVE capsule: a red dot while live (it scrolls the timeline back to now),
    /// a grey dot while the archive plays (it returns to live).
    private func liveControl(isLive: Bool) -> some View {
        Button {
            if !isLive { service.returnToLive() }
            onLive()
        } label: {
            HStack(spacing: 7) {
                Circle()
                    .fill(isLive ? LiveTVAccent.live : Color.white.opacity(0.45))
                    .frame(width: 8, height: 8)
                Text("LIVE")
                    .font(.footnote.weight(.bold))
                    .tracking(0.8)
                    .foregroundStyle(Color.kyroOnSurface)
            }
            .padding(.horizontal, 14)
            .frame(height: 36)
            .background(LiveTVSurface.row, in: Capsule())
            .overlay { Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(isLive ? "Live" : "Return to Live")
        .accessibilityHint(isLive ? "Shows what is on now" : "Leaves the archive and plays the channel live")
        .accessibilityIdentifier("liveTVWatchReturnToLive")
    }
}

/// Build 166: the portrait programme timeline (reference IMG_8880/8881). One newest-first list
/// grouped by day: a few upcoming programmes, the one on now, then earlier ones through the
/// provider's archive. The player above stays visible while this scrolls. Listings come from the
/// guide plus, for an Xtream channel with an archive, the panel's own list (one cached request);
/// rows are lazy, and the list is rebuilt only on the minute clock.
private struct LiveTVWatchProgrammesPane: View {
    let service: LiveTVService
    let channel: LiveTVChannel
    let model: LiveTVProgrammeTimelineModel
    let playingArchive: LiveTVArchiveRequest?
    /// Changes when LIVE asks the list to scroll back to now.
    let scrollToNowToken: Int
    @State private var expandedID: String?
    /// The programme whose archive request could not even be addressed (no panel clock, or every
    /// URL form failed in the last 30 minutes), so its row can say so instead of doing nothing.
    @State private var refusedID: String?

    var body: some View {
        TimelineView(.everyMinute) { context in
            let now = context.date
            let timeline = model.timeline(for: channel, service: service, now: now)
            let sections = timeline.portraitSections(now: now)
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(sections) { day in
                            dayHeader(day.title)
                                .id(day.id)
                            ForEach(day.entries) { entry in
                                row(entry, timeline: timeline, now: now)
                                    .id(entry.id)
                            }
                        }
                        footer(timeline)
                    }
                    .padding(.bottom, 24)
                }
                .scrollIndicators(.hidden)
                .onChange(of: scrollToNowToken) { _, _ in
                    let playing = playingArchive.flatMap { archive in
                        timeline.entries.first { $0.id == archive.programmeID || $0.start == archive.programmeStart }?.id
                    }
                    guard let target = playing ?? timeline.current?.id else { return }
                    withAnimation(.snappy) { proxy.scrollTo(target, anchor: .center) }
                }
            }
        }
        .task(id: channel.id) { model.load(channel, service: service) }
        .onChange(of: channel.id) { expandedID = nil }
        .accessibilityIdentifier("liveTVWatchTimeline")
    }

    private func dayHeader(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.footnote.weight(.semibold))
            .tracking(1.2)
            .foregroundStyle(Color.kyroSecondaryText)
            .padding(.leading, LiveTVTimelineMetrics.railX + 22)
            .padding(.top, 18)
            .padding(.bottom, 4)
            .accessibilityAddTraits(.isHeader)
    }

    private func row(_ entry: LiveTVProgrammeTimeline.Entry, timeline: LiveTVProgrammeTimeline, now: Date) -> some View {
        LiveTVWatchTimelineRow(
            entry: entry, now: now,
            // A version switch keeps the programme but the other channel's listing may carry its
            // own ID, so the same start on this channel also marks it.
            isPlayingArchive: playingArchive.map {
                $0.channelID == channel.id && ($0.programmeID == entry.id || $0.programmeStart == entry.start)
            } ?? false,
            isLivePlaying: playingArchive == nil && entry.phase == .current,
            isNextUpcoming: entry.id == timeline.next?.id,
            isExpanded: expandedID == entry.id,
            wasRefused: refusedID == entry.id,
            session: service.playerSession,
            onToggleDetails: {
                withAnimation(.snappy(duration: 0.2)) { expandedID = expandedID == entry.id ? nil : entry.id }
            },
            onPlay: {
                // One tap: the same session leaves live (or the previous programme) and plays this
                // one here; the player, title and timeline marker follow the session.
                refusedID = service.playFromArchive(entry, on: channel) ? nil : entry.id
            })
    }

    /// What the list cannot show, said plainly: still loading, nothing listed, or no catch-up on
    /// this channel (so there are no play controls to look for).
    @ViewBuilder
    private func footer(_ timeline: LiveTVProgrammeTimeline) -> some View {
        let note: String? = if timeline.entries.isEmpty {
            service.isGuideLoading || service.isGuideChannelLoading(channel) || model.isLoadingArchive
                ? nil : "No programme information for this channel."
        } else if model.isLoadingArchive, model.support?.source == .xtream {
            nil
        } else if let support = model.support, !support.isPlaybackImplemented {
            "This playlist marks the channel as having catch-up. Kyro plays catch-up from Xtream accounts only."
        } else if model.support == nil, model.channelID == channel.id, !model.isLoadingArchive {
            "Catch-up isn't available on this channel."
        } else if model.archiveListingFailed {
            "The provider's programme list didn't load. Earlier programmes from the guide are shown."
        } else {
            nil
        }
        if model.isLoadingArchive, model.support?.source == .xtream || timeline.entries.isEmpty {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                Text(timeline.entries.isEmpty ? "Loading programmes…" : "Loading earlier programmes…")
                    .font(.subheadline)
                    .foregroundStyle(Color.kyroSecondaryText)
            }
            .padding(.leading, LiveTVTimelineMetrics.railX + 22)
            .padding(.vertical, 14)
        } else if let note {
            Text(note)
                .font(.subheadline)
                .foregroundStyle(Color.kyroSecondaryText)
                .padding(.leading, LiveTVTimelineMetrics.railX + 22)
                .padding(.trailing, 16)
                .padding(.vertical, 14)
        }
    }
}

/// One timeline row: start time, the rail with its marker, the title, and the trailing control.
/// The programme on now is bold with a white marker and START (where the archive can restart it);
/// the archive programme playing is red with its playback position; earlier programmes the
/// archive holds carry a play button; upcoming ones are quieter and never playable.
private struct LiveTVWatchTimelineRow: View {
    let entry: LiveTVProgrammeTimeline.Entry
    let now: Date
    let isPlayingArchive: Bool
    let isLivePlaying: Bool
    let isNextUpcoming: Bool
    let isExpanded: Bool
    let wasRefused: Bool
    let session: LiveTVPlayerSession
    let onToggleDetails: () -> Void
    let onPlay: () -> Void

    private var isCurrent: Bool { entry.phase == .current }
    private var isUpcoming: Bool { entry.phase == .upcoming }
    private var isEmphasised: Bool { isCurrent || isPlayingArchive }
    private var tapPlays: Bool { entry.phase == .past && entry.isPlayable && !isPlayingArchive }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Text(entry.start, format: .dateTime.hour().minute())
                .font(isEmphasised ? .subheadline.weight(.semibold) : .subheadline)
                .monospacedDigit()
                .foregroundStyle(isEmphasised ? Color.kyroOnSurface : Color.kyroSecondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: LiveTVTimelineMetrics.railX - 8, alignment: .trailing)
                .padding(.top, 3)
            rail
            VStack(alignment: .leading, spacing: 6) {
                // Build 166: tapping an earlier programme the archive holds plays it; any other
                // row (and Details in a playable row's menu) shows its time and description.
                Button(action: tapPlays ? onPlay : onToggleDetails) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(entry.title)
                            .font(isEmphasised ? .headline : .body)
                            .foregroundStyle(titleColor)
                            .lineLimit(isExpanded ? nil : 1)
                            .multilineTextAlignment(.leading)
                        if isPlayingArchive {
                            LiveTVWatchArchiveRowProgress(session: session)
                        } else if isCurrent {
                            LiveTVTimelineBar(value: LiveTVWatchDetails.progress(start: entry.start, end: entry.end, now: now),
                                              tint: Color.kyroOnSurface.opacity(0.7))
                        }
                        if wasRefused {
                            Text("Catch-up couldn't be requested right now. Try again in a few minutes.")
                                .font(.caption)
                                .foregroundStyle(LiveTVAccent.live)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if isExpanded { details }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .contextMenu {
                    if tapPlays {
                        Button(isExpanded ? "Hide Details" : "Details", systemImage: "info.circle", action: onToggleDetails)
                    }
                }
                .accessibilityHint(tapPlays ? "Plays this programme from the provider's archive"
                                   : (isExpanded ? "Hides the description" : "Shows the time and description"))
                .accessibilityAction(named: isExpanded ? "Hide Details" : "Details", onToggleDetails)
            }
            .padding(.leading, 8)
            trailingControl
                .padding(.trailing, 12)
        }
        .padding(.vertical, isEmphasised ? 12 : 10)
        .opacity(isUpcoming ? 0.75 : 1)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(isPlayingArchive ? "liveTVWatchTimelinePlaying" : (isCurrent ? "liveTVWatchTimelineNow" : "liveTVWatchTimelineRow"))
    }

    private var titleColor: Color {
        if isPlayingArchive { return LiveTVAccent.live }
        if entry.phase == .past && !entry.isPlayable { return Color.kyroSecondaryText }
        return Color.kyroOnSurface
    }

    private var rail: some View {
        ZStack(alignment: .top) {
            Rectangle().fill(Color.white.opacity(0.14)).frame(width: 1.5)
            Circle()
                .fill(isPlayingArchive ? LiveTVAccent.live : (isCurrent ? Color.kyroOnSurface : Color.white.opacity(0.35)))
                .frame(width: isEmphasised ? 12 : 7, height: isEmphasised ? 12 : 7)
                .padding(.top, isEmphasised ? 6 : 8)
        }
        .frame(width: 16)
        .padding(.horizontal, 3)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private var details: some View {
        Text("\(LiveTVWatchNowPlaying.window(entry.start, entry.end)) · \(LiveTVWatchDetails.durationText(start: entry.start, end: entry.end))")
            .font(.caption)
            .foregroundStyle(Color.kyroSecondaryText)
        if let subtitle = entry.subtitle {
            Text(subtitle).font(.subheadline).foregroundStyle(Color.kyroSecondaryText)
        }
        if let summary = entry.summary {
            Text(summary)
                .font(.subheadline)
                .foregroundStyle(Color.kyroOnSurface.opacity(0.88))
                .fixedSize(horizontal: false, vertical: true)
        }
        if entry.phase == .past, !entry.isPlayable, let reason = entry.availability.reason {
            Text(reason).font(.caption).foregroundStyle(Color.kyroSecondaryText)
        }
    }

    @ViewBuilder
    private var trailingControl: some View {
        if isPlayingArchive {
            Image(systemName: "play.fill")
                .font(.footnote.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 34, height: 34)
                .background(LiveTVAccent.live, in: Circle())
                .frame(width: 44, height: 44)
                .accessibilityLabel("Playing")
        } else if isCurrent, entry.isPlayable {
            Button(action: onPlay) {
                Label("START", systemImage: "backward.end.fill")
                    .font(.footnote.weight(.bold))
                    .tracking(0.6)
                    .foregroundStyle(Color.kyroOnSurface)
                    .padding(.horizontal, 14)
                    .frame(height: 36)
                    .background(LiveTVSurface.row, in: Capsule())
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Start Over")
            .accessibilityHint("Plays \(entry.title) from its start")
            .accessibilityIdentifier("liveTVWatchStartOver")
        } else if entry.phase == .past, entry.isPlayable {
            Button(action: onPlay) {
                Image(systemName: "play.fill")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.kyroOnSurface)
                    .frame(width: 34, height: 34)
                    .background(LiveTVSurface.row, in: Circle())
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Play \(entry.title)")
            .accessibilityHint("Plays this programme from the provider's archive")
        } else if isNextUpcoming {
            Text(LiveTVWatchDetails.startsInText(start: entry.start, now: now))
                .font(.caption)
                .foregroundStyle(Color.kyroSecondaryText)
                .lineLimit(1)
                .frame(minHeight: 32)
        }
    }
}

/// Live progress comes from known programming, never from a made-up duration or live buffer.
private struct LiveTVWatchLiveProgress: View {
    let service: LiveTVService
    let channel: LiveTVChannel
    let isVisible: Bool

    var body: some View {
        TimelineView(.everyMinute) { context in
            let now = context.date
            if let info = LiveTVNowPlayingInfo.make(
                programs: service.guidePrograms(for: channel, overlapping: DateInterval(start: now, duration: 60)),
                fallback: service.isGuideStale ? LiveTVProgramPair(current: nil, next: nil) : service.programPair(for: channel, at: now),
                now: now, isPlaceholder: LiveTVEventChannel.isPlaceholderTitle) {
                TimelineView(.animation(minimumInterval: 1, paused: !isVisible)) { clock in
                    LiveTVProgrammeProgressBar(
                        position: .live(programmeStart: info.start, programmeEnd: info.end, now: clock.date), onScrub: nil)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 2)
                        .background {
                            LinearGradient(colors: [.clear, .black.opacity(0.56)], startPoint: .top, endPoint: .bottom)
                        }
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
                .accessibilityIdentifier("liveTVWatchLiveProgress")
            }
        }
    }
}

/// Build 166: archive playback in the portrait player (IMG_8882): the position and length at the
/// top-left, 10-second skips around Pause, and a scrubbable bar along the bottom. Ticks once a
/// second only while the controls show. Seeks inside what the engine holds stay in place; others
/// re-request from that minute (`LiveTVService.seekArchive`).
private struct LiveTVWatchArchiveChrome: View {
    let service: LiveTVService
    let request: LiveTVArchiveRequest
    let isVisible: Bool
    let onInteract: () -> Void

    var body: some View {
        ZStack {
            LinearGradient(colors: [.clear, .black.opacity(0.5)], startPoint: .center, endPoint: .bottom)
                .allowsHitTesting(false)
            TimelineView(.animation(minimumInterval: 1, paused: !isVisible)) { context in
                let position = LiveTVPlaybackPosition.archive(request, enginePosition: service.playerSession.playbackPosition,
                                                              now: context.date)
                VStack(spacing: 0) {
                    HStack {
                        Text(position.behindLiveText
                             ?? "\(LiveTVNowPlayingInfo.clock(position.programmeOffset)) / \(LiveTVNowPlayingInfo.clock(position.programmeDuration))")
                            .font(.footnote.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .padding(.horizontal, 10)
                            .frame(height: 30)
                            .background(.ultraThinMaterial, in: Capsule())
                            .environment(\.colorScheme, .dark)
                            .accessibilityLabel("Position \(LiveTVNowPlayingInfo.clock(position.programmeOffset)) of \(LiveTVNowPlayingInfo.clock(position.programmeDuration))")
                        .allowsHitTesting(false) // Status only; never consume a playback tap.
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, LiveTVInlineChromeMetrics.edgeInset)
                    .padding(.top, LiveTVInlineChromeMetrics.edgeInset + 2)
                    Spacer(minLength: 0)
                    LiveTVProgrammeProgressBar(position: position) { offset in
                        onInteract()
                        service.requestArchiveSeek(toProgrammeOffset: offset)
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 2)
                }
            }
            HStack(spacing: 96) {
                skip(-10, symbol: "gobackward.10", label: "Back 10 seconds")
                skip(10, symbol: "goforward.10", label: "Forward 10 seconds")
            }
        }
        .accessibilityIdentifier("liveTVWatchArchiveChrome")
    }

    private func skip(_ delta: TimeInterval, symbol: String, label: String) -> some View {
        LiveTVArchiveSkipButton(label: label, identifier: delta < 0 ? "liveTVWatchSkipBack" : "liveTVWatchSkipForward",
                                origin: delta < 0 ? .portraitBack : .portraitForward, hitSize: 44,
                                onPress: onInteract,
                                action: {
                                    onInteract()
                                    service.requestArchiveSkip(by: delta)
                                }) {
            Image(systemName: symbol)
                .font(.footnote.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: LiveTVInlineChromeMetrics.cornerButton, height: LiveTVInlineChromeMetrics.cornerButton)
                .background(.ultraThinMaterial, in: Circle())
                .environment(\.colorScheme, .dark)
        }
    }
}

/// The playing archive row's position bar, refreshed once a second on its own so the rest of
/// the list does not redraw.
private struct LiveTVWatchArchiveRowProgress: View {
    let session: LiveTVPlayerSession

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let value = session.activeArchive.map {
                LiveTVPlaybackPosition.archive($0, enginePosition: session.playbackPosition, now: context.date).progress
            } ?? 0
            LiveTVTimelineBar(value: value, tint: LiveTVAccent.live)
        }
    }
}

/// A slim progress capsule under a timeline title.
private struct LiveTVTimelineBar: View {
    let value: Double
    let tint: Color

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.14))
                Capsule().fill(tint).frame(width: max(4, proxy.size.width * min(max(value, 0), 1)))
            }
        }
        .frame(width: 150, height: 4)
        .accessibilityHidden(true)
    }
}
#endif
