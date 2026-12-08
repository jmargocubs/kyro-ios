import AVFoundation
import AetherEngine
import Combine
import Observation
import SwiftUI

/// The production Live TV engine: a dedicated AetherEngine, separate from Silo's VOD playback
/// controller. It reports no watch progress and does not own Now Playing.
@MainActor
final class AetherLiveTVEngine: LiveTVEngineDriving, LiveTVFirstFrameReporting {
    let engine: AetherEngine
    var onPhase: ((LiveTVEnginePhase) -> Void)?
    /// Build 12: the engine's own first-frame latch (`hasFirstFrameReadyForDisplay`), which every
    /// `load()` resets. Audio-only sessions never raise it.
    var onFirstFrame: (() -> Void)?
    var onLiveSourceReset: (() -> Void)?
    var onSystemInterruption: (() -> Void)?
    var onSystemInterruptionEnded: (() -> Void)?
    var onAudioRouteLost: (() -> Void)?
    private var cancellables: Set<AnyCancellable> = []
    private let systemObservers = LiveTVNotificationTokens()
    private var runtimeCancellables: Set<AnyCancellable> = []
    private var runtimeSession: RuntimeAudioDiagnosticSession?
    private var runtimeID: UUID?
    private var runtimeGeneration = 0
    private var runtimeRoute = "unknown"

    init() throws {
        engine = try AetherEngine()
        engine.logTag = "livetv"
        engine.videoGravity = .resizeAspect
        // `playbackPhase` tracks motion, unlike `state`, which turns `.playing` as soon as the
        // engine calls play() on a live join that may not move for seconds.
        engine.$playbackPhase
            .sink { [weak self] phase in self?.publish(phase) }
            .store(in: &cancellables)
        engine.liveSourceReset
            .sink { [weak self] in self?.onLiveSourceReset?() }
            .store(in: &cancellables)
        engine.$hasFirstFrameReadyForDisplay
            .removeDuplicates()
            .filter { $0 }
            .sink { [weak self] _ in self?.onFirstFrame?() }
            .store(in: &cancellables)
        observeSystemAudioEvents()
    }

    func load(_ url: URL, route: LiveTVStreamRoute) async throws {
        // Live only, fast-zap joins. HLS takes the engine's live HLS route, whose ingest fallback
        // covers HEVC-in-TS carriage and refused mounts; everything else is read by the engine.
        var options = LoadOptions(isLive: true, liveJoinProfile: .fastZap, nativeRemoteHLS: route == .hls)
        if route == .audioOnly {
            options = LoadOptions(isLive: true, audioOnly: true, autoplay: true, preferredDecodePath: .software)
        }
        if case .archive(let duration) = route {
            // Build 165: Xtream archives answer every Range with a plausible 206 whose body is
            // elsewhere (AetherEngine #346), so the source is declared sequential and its length
            // stated; seeks then land only inside what is held, and anything else is re-requested.
            options = LoadOptions(isLive: false, sequentialOrigin: true, declaredDurationSeconds: duration)
        }
        do {
            _ = try await engine.load(url: url, options: options)
            #if os(iOS)
            KyroLifecycleJournal.record("livetv", "track_inventory",
                                        "route=\(engine.videoRoute) audio_tracks=\(engine.audioTracks.count) video_detected=\(engine.sourceVideoCodecName != nil ? 1 : 0)")
            #endif
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            throw LiveTVEngineLoadError(failure: Self.failure(engine.errorInfo), detail: Self.detail(engine.errorInfo))
        }
    }

    func recoverLiveSource() -> Bool { engine.retryLiveSourceRecovery() }

    var playbackPosition: Double? {
        switch engine.playbackPhase {
        case .idle, .loading, .error: nil
        default: engine.clock.currentTime
        }
    }

    /// Do not assume the async call returning means it landed. The seek ticket distinguishes an
    /// actual landing from a timeout (which can still recover) and a forward-only refusal.
    func seek(to seconds: Double) async -> Bool {
        await seekArchivePosition(to: seconds) == .landed
    }

    var isReadyForSeek: Bool { engine.isSessionReady }

    /// Build 14: `LiveTVSeekConfirmation` decides; this only feeds it AetherEngine's seek events
    /// (main actor, in order) and the settled clock. The wait is bounded and never blocks the
    /// viewer: the session's pending target already shows, and a newer press supersedes this one.
    func seekArchivePosition(to seconds: Double) async -> LiveTVArchiveSeekOutcome {
        guard engine.isSessionReady else { return .unconfirmed }
        let clamped = engine.duration > 0 ? max(0, min(seconds, engine.duration)) : max(0, seconds)
        let startedAt = ProcessInfo.processInfo.systemUptime
        var confirmation = LiveTVSeekConfirmation(requested: seconds, clamped: clamped)
        let watcher = engine.seekEvents.sink { event in
            let origin: LiveTVSeekConfirmation.Origin = switch event.origin {
            case .programmatic: .programmatic
            case .deferred: .deferred
            case .nativeScrub: .other
            }
            let signal: LiveTVSeekConfirmation.Signal = switch event.outcome {
            case .began: .began
            case .landed: .landed
            case .stalled: .stalled
            case .superseded: .superseded
            case .rejected(let reason): .rejected(notSeekable: reason == .sourceNotSeekable)
            }
            confirmation.observe(id: event.id, origin: origin, signal: signal, target: event.target,
                                 now: ProcessInfo.processInfo.systemUptime)
        }
        defer { watcher.cancel() }
        await engine.seek(to: seconds, exact: true)
        while confirmation.outcome == nil {
            if Task.isCancelled { return .superseded }
            let now = ProcessInfo.processInfo.systemUptime
            let settled: Bool = switch engine.playbackPhase {
            case .playing, .paused: true
            default: false
            }
            confirmation.observePosition(engine.clock.currentTime, settled: settled, startedAt: startedAt, now: now)
            if confirmation.outcome != nil || confirmation.hasExpired(startedAt: startedAt, now: now) { break }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return confirmation.outcome ?? .unconfirmed
    }

    func play() { engine.play() }

    func pause() { engine.pause() }

    func stop(final: Bool, releaseAudioSession: Bool) {
        finishRuntimeDiagnostics(phase: "stopped")
        // Silo's ownership rule: release only when no other Silo engine holds audio. Across
        // engines the release still belongs to the last one out (AetherEngine's shared output book).
        engine.deactivatesAudioSessionOnStop = releaseAudioSession
        engine.stop(finalTeardown: final)
    }

    private func publish(_ phase: PlaybackPhase) {
        let mapped: LiveTVEnginePhase = switch phase {
        case .idle: .idle
        case .loading: .loading
        case .playing: .playing
        case .paused: .paused
        case .seeking: .seeking
        case .rebuffering: .rebuffering
        case .stalled(let reconnecting): .stalled(reconnecting: reconnecting)
        case .ended: .ended
        // `errorInfo` is assigned before the state it describes.
        case .error: .failed(Self.failure(engine.errorInfo), detail: Self.detail(engine.errorInfo))
        }
        if case .playing = phase {
            if runtimeSession == nil { beginRuntimeDiagnostics() }
            else { captureRuntimeSnapshot() }
        } else if runtimeSession != nil {
            captureRuntimeSnapshot()
            switch phase {
            case .ended: finishRuntimeDiagnostics(phase: "ended")
            case .error: finishRuntimeDiagnostics(phase: "error")
            default: break
            }
        }
        onPhase?(mapped)
    }

    /// Selection metadata contains only an opaque UUID, generation and the app's route enum.
    func prepareRuntimeDiagnostics(sessionID: UUID, generation: Int, route: LiveTVStreamRoute) {
        finishRuntimeDiagnostics(phase: "replaced")
        runtimeID = sessionID
        runtimeGeneration = generation
        switch route {
        case .audioOnly: runtimeRoute = "audio_only"
        case .hls: runtimeRoute = "hls"
        case .archive: runtimeRoute = "archive"
        case .transportStream: runtimeRoute = "transport_stream"
        }
    }

    private func beginRuntimeDiagnostics() {
        guard let runtimeID else { return }
        let now = ProcessInfo.processInfo.systemUptime
        runtimeSession = RuntimeAudioDiagnosticSession(sessionID: runtimeID, generation: runtimeGeneration,
            route: runtimeRoute, startedAt: now, initial: runtimeSnapshot())
        persistRuntime()
        engine.$audioDelivery.sink { [weak self] _ in self?.captureRuntimeSnapshot() }.store(in: &runtimeCancellables)
        engine.$activeAudioDecoder.sink { [weak self] _ in self?.captureRuntimeSnapshot() }.store(in: &runtimeCancellables)
        engine.$audioTracks.sink { [weak self] _ in self?.captureRuntimeSnapshot() }.store(in: &runtimeCancellables)
        engine.$activeAudioTrackIndex.sink { [weak self] _ in self?.captureRuntimeSnapshot() }.store(in: &runtimeCancellables)
    }

    private func runtimeSnapshot() -> RuntimeAudioDiagnosticSession.Snapshot {
        let phase: String = switch engine.playbackPhase {
        case .idle: "idle"
        case .loading: "loading"
        case .playing: "playing"
        case .paused: "paused"
        case .seeking: "seeking"
        case .rebuffering: "rebuffering"
        case .stalled: "stalled"
        case .ended: "ended"
        case .error: "error"
        }
        return .init(phase: phase, delivery: engine.audioDelivery.rawValue,
            decoder: safeDecoderLabel(engine.activeAudioDecoder), selectedTrack: engine.activeAudioTrackIndex,
            trackCount: engine.audioTracks.count)
    }

    private func safeDecoderLabel(_ value: String?) -> String? {
        guard let value else { return nil }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789 .+-_/()")
        let normalized = String(value.unicodeScalars.map { allowed.contains($0) ? Character($0) : " " })
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        return normalized.isEmpty ? nil : String(normalized.prefix(80))
    }

    private func captureRuntimeSnapshot() {
        guard var runtimeSession else { return }
        guard runtimeSession.observe(runtimeSnapshot(), now: ProcessInfo.processInfo.systemUptime) else { return }
        self.runtimeSession = runtimeSession
        persistRuntime()
    }

    private func recordSystemAudioEvent(_ name: String, value: String) {
        guard var runtimeSession else { return }
        runtimeSession.systemEvent(name, value: value, now: ProcessInfo.processInfo.systemUptime)
        self.runtimeSession = runtimeSession
        persistRuntime()
    }

    private func finishRuntimeDiagnostics(phase: String) {
        guard var runtimeSession else { runtimeID = nil; return }
        runtimeSession.end(phase: phase, now: ProcessInfo.processInfo.systemUptime)
        self.runtimeSession = nil
        runtimeCancellables.removeAll()
        persist(runtimeSession.record)
        runtimeID = nil
    }

    private func persistRuntime() {
        guard let runtimeSession else { return }
        persist(runtimeSession.record)
    }

    private func persist(_ record: RuntimeAudioDiagnosticRecord) {
        PlaybackDiagnosticsStore.shared.appendRuntime(record)
    }

    private static func failure(_ info: PlaybackErrorInfo?) -> LiveTVPlaybackFailure {
        LiveTVPlaybackFailure.classifyEngine(kind: info?.kind.rawValue, code: info?.underlyingCode)
    }

    private static func detail(_ info: PlaybackErrorInfo?) -> String? {
        LiveTVPlaybackFailure.diagnosticDetail(kind: info?.kind.rawValue, code: info?.underlyingCode)
    }

    /// Interruptions and lost routes pause Live TV; it resumes only when the viewer asks.
    private func observeSystemAudioEvents() {
        #if os(iOS) || os(tvOS)
        let center = NotificationCenter.default
        systemObservers.add(center.addObserver(
            forName: AVAudioSession.interruptionNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            let options = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt
            let typeLabel = type == AVAudioSession.InterruptionType.began.rawValue ? "began"
                : (type == AVAudioSession.InterruptionType.ended.rawValue ? "ended" : "unknown")
            let audioSession = AVAudioSession.sharedInstance()
            KyroPiPDiagnostics.record(
                "live_tv_audio_interruption",
                state: "type=\(typeLabel) options=\(options.map(String.init) ?? "none") category=\(audioSession.category.rawValue) mode=\(audioSession.mode.rawValue) otherAudio=\(audioSession.isOtherAudioPlaying) secondarySilenced=\(audioSession.secondaryAudioShouldBeSilencedHint)"
            )
            if let type { MainActor.assumeIsolated { self?.recordSystemAudioEvent("audio_interruption", value: type == AVAudioSession.InterruptionType.began.rawValue ? "began" : "ended") } }
            if type == AVAudioSession.InterruptionType.began.rawValue {
                MainActor.assumeIsolated { self?.onSystemInterruption?() }
            } else if type == AVAudioSession.InterruptionType.ended.rawValue,
                      let raw = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt,
                      AVAudioSession.InterruptionOptions(rawValue: raw).contains(.shouldResume) {
                MainActor.assumeIsolated { self?.onSystemInterruptionEnded?() }
            }
        })
        systemObservers.add(center.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: nil, queue: .main
        ) { [weak self] notification in
            let reason = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt
            KyroPiPDiagnostics.record("live_tv_audio_route_change", state: "reason=\(reason.map(String.init) ?? "unknown")")
            if let reason { MainActor.assumeIsolated { self?.recordSystemAudioEvent("audio_route_change", value: String(reason)) } }
            guard reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue else { return }
            MainActor.assumeIsolated { self?.onAudioRouteLost?() }
        })
        #endif
    }
}

extension LiveTVPlayerSession {
    static func makeDefault() -> LiveTVPlayerSession {
        #if os(iOS)
        let reference = LiveTVSessionReference()
        #endif
        let session = LiveTVPlayerSession(
            scheduler: LiveTVTaskScheduler(),
            makeEngine: { try AetherLiveTVEngine() },
            isOtherVideoActive: {
                #if os(iOS)
                // Engaged covers PiP starting as well as active. Live TV's own window is the stream
                // being tuned, so only another player's window blocks it.
                let coordinator = PictureInPictureCoordinator.shared
                return LiveTVPictureInPicturePolicy.isOtherVideoActive(
                    isEngaged: coordinator.isEngaged,
                    liveTVOwnsEngagement: reference.session.map(coordinator.ownsEngagedSession) ?? false)
                #else
                false
                #endif
            },
            isOwnPictureInPictureEngaged: {
                #if os(iOS)
                reference.session.map(PictureInPictureCoordinator.shared.ownsEngagedSession) ?? false
                #else
                false
                #endif
            }
        )
        #if os(iOS)
        reference.session = session
        // Build 14: an unrequested pause is recovered only while Kyro is in the foreground.
        session.controller.isApplicationActive = { UIApplication.shared.applicationState == .active }
        #endif
        return session
    }
}

/// Removes block-based observers when their owner goes away.
private final class LiveTVNotificationTokens: @unchecked Sendable {
    private var tokens: [NSObjectProtocol] = []
    func add(_ token: NSObjectProtocol) { tokens.append(token) }
    deinit { for token in tokens { NotificationCenter.default.removeObserver(token) } }
}

struct LiveTVPlayerView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var channel: LiveTVChannel
    @State private var isShowingChannelPicker = false
    /// Sports Hub only: the event's other streams.
    @State private var isShowingOtherStreams = false
    @State private var controls = LiveTVControlsVisibility(scheduler: LiveTVTaskScheduler())
    #if os(iOS)
    @State private var orientationCoordinator = PlayerOrientationCoordinator.shared
    @State private var pictureInPicture = PictureInPictureCoordinator.shared
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityVoiceOverEnabled) private var isVoiceOverEnabled
    /// Stream facts for the title row (resolution, frame rate); no telemetry polling.
    @State private var quality = LiveTVWatchQualityMonitor()
    /// Audio, subtitles and picture settings (or the AirPlay picker) are open.
    @State private var isShowingPlayerSettings = false
    /// The latest channel up/down lookup. A newer press cancels it, so only one retune happens.
    @State private var channelStep: Task<Void, Never>?
    /// Build 165: the programme strip over the playing picture.
    @State private var isShowingProgrammes = false
    /// Build 165: the Sports player's game panel over the playing picture.
    @State private var isShowingGame = false
    @State private var programmeModel = LiveTVProgrammeTimelineModel()
    #endif
    /// Fixed when the cover opens: full screen from an inline player is landscape on iPhone.
    @State private var orientation: LiveTVFullScreenOrientation
    /// The presentation this player appeared under; see `LiveTVPresentation.presentationEpoch`.
    @State private var presentedEpoch: Int?
    let channels: [LiveTVChannel]
    let session: LiveTVPlayerSession
    /// Owns the shared presentation and Picture in Picture hand-off; nil for a bare player.
    let service: LiveTVService?
    /// Set when the iPhone watch screen expanded into this player. Back then returns there and
    /// the stream plays on; the watch screen owns stopping it.
    let onCollapse: (() -> Void)?
    /// Watch-only surface handoff callbacks. The incoming surface reports mounted after Aether has
    /// bound it, allowing the portrait surface to unmount without an empty-frame interval.
    let onSurfaceMounted: (() -> Void)?
    let onSurfaceDismounted: (() -> Void)?
    /// A system-driven watch expansion follows the device back to portrait; the manual button
    /// keeps the existing landscape override, including under Portrait Orientation Lock.
    let naturalRotation: Bool

    init(channel: LiveTVChannel, channels: [LiveTVChannel], session: LiveTVPlayerSession,
         service: LiveTVService? = nil, naturalRotation: Bool = false,
         onCollapse: (() -> Void)? = nil,
         onSurfaceMounted: (() -> Void)? = nil,
         onSurfaceDismounted: (() -> Void)? = nil) {
        _channel = State(initialValue: channel)
        self.channels = channels
        self.session = session
        self.service = service
        self.onCollapse = onCollapse
        self.onSurfaceMounted = onSurfaceMounted
        self.onSurfaceDismounted = onSurfaceDismounted
        self.naturalRotation = naturalRotation
        #if os(iOS)
        let isPhone = UIDevice.current.userInterfaceIdiom == .phone
        #else
        let isPhone = false
        #endif
        _orientation = State(initialValue: .resolve(
            isPhone: isPhone,
            isExpandedFromInline: !naturalRotation && (onCollapse != nil || service?.presentation.isFullScreenFromInline == true)))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let aether = (session.engine as? AetherLiveTVEngine)?.engine {
                // The engine swaps its own layer per route; the surface only hosts it, so rotation
                // remounts the view without recreating the engine.
                ZStack {
                    AetherPlayerSurface(engine: aether)
                        .task {
                            onSurfaceMounted?()
                            service?.presentation.playerDidAppear(channel)
                        }
                        .onDisappear { onSurfaceDismounted?() }
                    LiveTVSubtitleLayer(engine: aether)
                    #if os(iOS)
                    LiveTVAudioArtwork(engine: aether, channel: channel)
                    #endif
                }
                .ignoresSafeArea()
            }

            // Taps on the bare video toggle the controls; hidden controls let taps through to here.
            Color.clear
                .contentShape(Rectangle())
                .ignoresSafeArea()
                .onTapGesture {
                    #if os(iOS)
                    if isShowingPanel { closeProgrammes(); return }
                    #endif
                    controls.toggle()
                }

            #if os(iOS)
            // Build 162: one chrome for Live TV and Sports. Status stays outside it, so connecting,
            // buffering and failure always show, whatever the controls are doing.
            if !isShowingPanel {
                fullScreenChrome
                    .transition(.opacity)
            }
            statusOverlay
                .allowsHitTesting(session.state == .failed)
            if isShowingProgrammes, let service {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    LiveTVProgrammeStrip(
                        service: service, channel: channel, model: programmeModel,
                        playingArchive: session.activeArchive,
                        onChannels: { isShowingChannelPicker = true },
                        onPlayed: closeProgrammes,
                        onClose: closeProgrammes)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if isShowingGame, let sports = service?.sportsPlayback, let game = sports.currentGame {
                VStack(spacing: 0) {
                    Spacer(minLength: 0)
                    KyroSportsPlayerGamePanel(
                        game: game, channelName: LiveTVChannel.displayName(channel.name),
                        hasOtherStreams: sportsPlayback != nil,
                        onOtherStreams: { isShowingOtherStreams = true },
                        onChannels: { isShowingChannelPicker = true },
                        onClose: closeProgrammes)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            #else
            VStack(spacing: 0) {
                HStack {
                    if let onCollapse {
                        // Expanded from the watch screen: Back returns to it without a retune.
                        Button {
                            controls.cancel()
                            #if os(iOS)
                            orientationCoordinator.manualInlineCollapseRequested()
                            orientationCoordinator.deactivatePlayer()
                            #endif
                            onCollapse()
                        } label: {
                            Image(systemName: "arrow.down.right.and.arrow.up.left")
                                .font(.headline.weight(.semibold))
                                .frame(width: 44, height: 44)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                        .accessibilityLabel("Exit Full Screen")
                        .accessibilityHint("Returns to the channel details and guide; the channel keeps playing")
                        .accessibilityIdentifier("liveTVWatchCollapsePlayer")
                    } else if let service, service.presentation.canCollapseToInline {
                        // Expanded from Sports Hub's inline player: Back returns there and the
                        // stream plays on. The inline player has its own Stop.
                        Button {
                            controls.cancel()
                            #if os(iOS)
                            orientationCoordinator.manualInlineCollapseRequested()
                            orientationCoordinator.deactivatePlayer()
                            #endif
                            LiveTVCoverTransition.immediate { service.presentation.collapseToInline() }
                        } label: {
                            Image(systemName: "arrow.down.right.and.arrow.up.left")
                                .font(.headline.weight(.semibold))
                                .frame(width: 44, height: 44)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                        .accessibilityLabel("Back to Sports")
                        .accessibilityHint("Keeps the game playing above the Sports Hub")
                        .accessibilityIdentifier("kyroSportsCollapsePlayer")
                    } else {
                        Button {
                            controls.cancel()
                            session.stop(source: .viewer)
                            #if os(iOS)
                            orientationCoordinator.deactivatePlayer()
                            #endif
                            dismiss()
                        } label: {
                            Image(systemName: "xmark")
                                .font(.headline.weight(.semibold))
                                .frame(width: 44, height: 44)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                        .accessibilityLabel("Stop Live TV")
                    }

                    Spacer()
                    Text(channel.name)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(1)
                    Spacer()

                    HStack(spacing: 0) {
                    #if os(iOS)
                    if orientation.showsRotateControl {
                        Button {
                            controls.interact()
                            orientationCoordinator.toggleLiveTVOrientation()
                        } label: {
                            Image(systemName: orientationCoordinator.observedOrientation == .landscape
                                  ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                                .font(.headline.weight(.semibold))
                                .frame(width: 44, height: 44)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                        .accessibilityLabel(orientationCoordinator.observedOrientation == .landscape
                                            ? "Return to portrait" : "Rotate to landscape")
                        .accessibilityHint("Changes Live TV orientation without stopping playback")
                    }
                    #endif

                    #if os(iOS)
                    if let aether = (session.engine as? AetherLiveTVEngine)?.engine {
                        LiveTVBasicControlsButton(engine: aether) { presenting in
                            controls.update(state: session.state, isOverlayPresented: presenting)
                        }
                    }
                    #endif

                    #if os(iOS)
                    if pictureInPicture.isSupported, pictureInPicture.hasSource {
                        Button {
                            controls.interact()
                            pictureInPicture.toggle()
                        } label: {
                            Image(systemName: pictureInPicture.isActive ? "pip.exit" : "pip.enter")
                                .font(.headline.weight(.semibold))
                                .frame(width: 44, height: 44)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                        .disabled(!pictureInPicture.isPossible && !pictureInPicture.isActive)
                        .accessibilityLabel(pictureInPicture.isActive ? "Exit Picture in Picture" : "Picture in Picture")
                    }
                    #endif

                    #if os(iOS)
                    if let sports = sportsPlayback {
                        Button {
                            controls.interact()
                            isShowingOtherStreams = true
                        } label: {
                            Image(systemName: "sportscourt")
                                .font(.headline.weight(.semibold))
                                .frame(width: 44, height: 44)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                        .accessibilityLabel("Other streams")
                        .accessibilityHint("Shows other broadcasts of \(sports.context.map { $0.game.away.team.nickname + " and " + $0.game.home.team.nickname } ?? "this event")")
                        .accessibilityIdentifier("kyroSportsOtherStreamsButton")
                    }
                    #endif

                    Button {
                        controls.interact()
                        isShowingChannelPicker = true
                    } label: {
                        Image(systemName: "list.bullet")
                            .font(.headline.weight(.semibold))
                            .frame(width: 44, height: 44)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .accessibilityLabel("Switch channel")
                    }
                    .opacity(controls.isVisible ? 1 : 0)
                    .allowsHitTesting(controls.isVisible)
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)

                Spacer()

                statusOverlay

                Spacer()

                if let transport = LiveTVTransportControl(state: session.state) {
                    Button {
                        controls.interact()
                        session.togglePlayback()
                    } label: {
                        Image(systemName: transport.symbol)
                            .font(.title2.weight(.bold))
                            .frame(width: 58, height: 58)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                    .accessibilityLabel(transport.accessibilityLabel)
                    .accessibilityHint("Temporary live-stream pause; the provider may not retain paused video.")
                    .padding(.bottom, 30)
                    .opacity(controls.isVisible ? 1 : 0)
                    .allowsHitTesting(controls.isVisible)
                } else {
                    Color.clear.frame(height: 88)
                }
            }
            .foregroundStyle(.white)
            #endif
        }
        .animation(.easeInOut(duration: 0.2), value: controls.isVisible)
        #if os(iOS)
        .statusBarHidden()
        #endif
        .task {
            if let service {
                service.playPresentedChannel(channel)
                service.attachPictureInPicture()
            } else {
                session.play(channel)
            }
        }
        .onAppear {
            if presentedEpoch == nil { presentedEpoch = service?.presentation.presentationEpoch }
            #if os(iOS)
            // One geometry request either way. Full screen from the watch screen or Sports Hub is
            // locked landscape; activating free rotation first would queue a portrait request
            // that can win the race against the landscape one.
            switch orientation {
            case .landscapeLocked: orientationCoordinator.activateLiveTVLandscapePlayer()
            case .rotatesFreely: orientationCoordinator.activateLiveTVPlayer()
            }
            controls.setAccessibilityPinned(isVoiceOverEnabled)
            #endif
            // Build 162: this cover usually opens over a stream that is already playing (expanded
            // from the watch screen or Sports Hub). No state change follows, so read it now or the
            // controls never hide and a tap does nothing.
            syncControls()
        }
        #if os(iOS)
        .onChange(of: isVoiceOverEnabled) { _, enabled in controls.setAccessibilityPinned(enabled) }
        .task(id: qualityKey) {
            quality.attach(to: (session.engine as? AetherLiveTVEngine)?.engine, channelID: channel.id)
        }
        #endif
        .onChange(of: channel) { oldValue, newValue in
            guard oldValue.id != newValue.id else { return }
            controls.channelChanged()
        }
        // The cover stays up across a retune (its identity is the presenter, not the channel), so
        // a switch made elsewhere, such as Sports Hub moving to another stream, renames it here.
        .onChange(of: service?.presentation.activeChannel?.id) { _, _ in
            guard let active = service?.presentation.activeChannel, active.id != channel.id,
                  case .presented = service?.presentation.phase else { return }
            channel = active
        }
        #if os(iOS)
        // Picture in Picture started from the button: only the cover closes. The stream plays on in
        // the window, and AVKit's restore control re-presents this player.
        .onChange(of: pictureInPicture.controlStartToken) { _, _ in
            guard pictureInPicture.ownsEngagedSession(session) else { return }
            if orientation == .landscapeLocked {
                // Release landscape now, not when the cover has finished closing: otherwise the
                // screens underneath are drawn sideways until it has. The cover swaps out in one
                // frame and the requested rotation back to portrait runs unanimated
                // (`PlayerRotationTransitionHost`), so the whole hand-off is a cut.
                orientationCoordinator.deactivatePlayer()
                LiveTVCoverTransition.immediate {
                    service?.presentation.pictureInPictureStartedFromControl()
                    dismiss()
                }
            } else {
                service?.presentation.pictureInPictureStartedFromControl()
                dismiss()
            }
        }
        // Automatic Picture in Picture on leaving the app keeps this cover, so coming back lands on
        // the player itself; end the window into it.
        .onChange(of: scenePhase) { _, phase in
            KyroPiPDiagnostics.record("live_tv_scene_phase", state: String(describing: phase))
            if phase == .active { pictureInPicture.stopForReturnToPresentedPlayer(owner: session) }
        }
        #endif
        .onChange(of: session.state) { syncControls() }
        #if os(iOS)
        .onChange(of: orientationCoordinator.observedOrientation) { _, orientation in
            guard naturalRotation, orientation == .portrait, let presentation = service?.presentation else { return }
            if presentation.isWatchExpandedByRotation {
                LiveTVCoverTransition.immediate { presentation.collapseWatch() }
            } else if presentation.isInlineExpandedByRotation, presentation.canCollapseToInline {
                LiveTVCoverTransition.immediate { _ = presentation.collapseToInline() }
            }
        }
        #endif
        .onChange(of: isShowingChannelPicker) { syncControls() }
        .onChange(of: isShowingOtherStreams) { syncControls() }
        .onDisappear {
            controls.cancel()
            #if os(iOS)
            channelStep?.cancel()
            channelStep = nil
            programmeModel.cancel()
            #endif
            // Close stops the session itself; this only catches the cover being taken down some
            // other way. A cover closed for Picture in Picture leaves the stream playing in the
            // window, and one collapsed into Sports Hub's inline player leaves it playing there.
            // Expanded from the watch screen, the watch screen underneath owns the stream. And a
            // cover that is no longer the current presentation owns nothing: its dismissal can
            // finish after a restore or a new selection has started the next one.
            if onCollapse == nil, shouldStopOnDisappear {
                session.stop(source: .viewLifecycle)
            }
            #if os(iOS)
            orientationCoordinator.deactivatePlayer()
            #endif
        }
        .sheet(isPresented: $isShowingChannelPicker) {
            LiveTVChannelPickerView(channels: channels, selectedChannelID: channel.id, service: service) { selected in
                if let service {
                    guard service.playFromPlayerPicker(selected) else { return }
                } else {
                    session.play(selected)
                }
                channel = selected
                isShowingChannelPicker = false
            }
        }
        #if os(iOS)
        .sheet(isPresented: $isShowingOtherStreams) {
            if let sports = sportsPlayback ?? service?.sportsPlayback {
                KyroSportsOtherStreamsSheet(coordinator: sports, select: { match in
                    guard sports.switchTo(match) else { return }
                    channel = match.channel
                    isShowingOtherStreams = false
                }, dismiss: { isShowingOtherStreams = false })
            }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { _ in
            orientationCoordinator.refreshInterfaceOrientation()
        }
        #endif
    }

    private func syncControls() {
        #if os(iOS)
        let settingsOpen = isShowingPlayerSettings || isShowingPanel
        #else
        let settingsOpen = false
        #endif
        controls.update(state: session.state,
                        isOverlayPresented: isShowingChannelPicker || isShowingOtherStreams || settingsOpen)
    }

    #if os(iOS)
    // MARK: Build 162 chrome

    private var qualityKey: String {
        let engineID = (session.engine as? AetherLiveTVEngine).map { ObjectIdentifier($0.engine) }
        return "\(channel.id):\(engineID.map(String.init(describing:)) ?? "none")"
    }

    /// The archive request playing, or nil for live.
    private var playbackMode: LiveTVPlaybackPosition.Mode {
        guard let archive = session.activeArchive else { return .live }
        return archive.kind == .startOver ? .startOver : .catchup
    }

    private var isSportsPresented: Bool {
        guard let sports = service?.sportsPlayback else { return false }
        return sports.phase == .presented && sports.context != nil
    }

    private func chromeLayout(offersLiveRewind: Bool) -> LiveTVPlayerChromeLayout {
        let context: LiveTVPlayerChromeLayout.Context
        if let sports = service?.sportsPlayback, sports.phase == .presented, let event = sports.context {
            context = .sports(streamCount: event.eventSwitchRows.count)
        } else {
            context = .liveTV
        }
        return LiveTVPlayerChromeLayout(
            context: context, state: session.state, canStepChannels: false,
            supportsPictureInPicture: pictureInPicture.isSupported && pictureInPicture.hasSource,
            showsRotate: orientation.showsRotateControl,
            playback: playbackMode, offersPanel: programmePanelAvailable,
            offersLiveRewind: offersLiveRewind)
    }

    /// Build 165: the in-player panel (Programmes for Live TV, Game for Sports) needs the service.
    private var programmePanelAvailable: Bool { service != nil }

    private var isShowingPanel: Bool { isShowingProgrammes || isShowingGame }

    private func closeProgrammes() {
        withAnimation(.snappy(duration: 0.25)) {
            isShowingProgrammes = false
            isShowingGame = false
        }
        syncControls()
        controls.interact()
    }

    /// Build 165: what the programme block shows at `now`. Live: the guide's listing on now, its
    /// window, what follows and how far the broadcast has got, or just the channel when the guide
    /// has nothing usable (never a guessed programme). Archive: the requested programme and the
    /// viewer's position in it. Sports: the event over the stream.
    private func programmeContent(now: Date) -> LiveTVPlayerProgrammeBlock.Content {
        let channelName = LiveTVChannel.displayName(channel.name)
        if let request = session.activeArchive {
            let position = LiveTVPlaybackPosition.archive(request, enginePosition: session.playbackPosition, now: now)
            return .init(kicker: channelName, title: request.programmeTitle,
                         tag: request.kind == .startOver ? "START OVER" : "CATCH-UP",
                         window: Self.windowText(start: request.programmeStart, end: request.programmeEnd),
                         upNext: nil,
                         clock: position.behindLiveText
                            ?? "\(LiveTVNowPlayingInfo.clock(position.programmeOffset)) / \(LiveTVNowPlayingInfo.clock(position.programmeDuration))",
                         position: position)
        }
        if let sports = service?.sportsPlayback, sports.phase == .presented, let game = sports.currentGame {
            // The scoreboard carries the teams and score; the text names the event, its status and
            // the stream. The hub's refresh keeps `currentGame` current.
            return .init(kicker: "\(game.league.shortName) · \(KyroSportsInlineStrip.compactChannelName(channel.name))",
                         title: game.inlineMatchupTitle, tag: nil, window: game.statusLine,
                         upNext: nil, clock: nil, position: nil)
        }
        guard let service,
              let info = LiveTVNowPlayingInfo.make(
                programs: service.guidePrograms(for: channel, overlapping: DateInterval(start: now, duration: 6 * 60 * 60)),
                fallback: service.isGuideStale ? LiveTVProgramPair(current: nil, next: nil) : service.programPair(for: channel, at: now),
                now: now, isPlaceholder: LiveTVEventChannel.isPlaceholderTitle) else {
            let category = channel.category.trimmingCharacters(in: .whitespacesAndNewlines)
            return .init(kicker: category.isEmpty ? "Live TV" : category, title: channelName, tag: nil,
                         window: nil, upNext: nil, clock: nil, position: nil)
        }
        return .init(kicker: channelName, title: info.title, tag: nil,
                     window: Self.windowText(start: info.start, end: info.end), upNext: info.nextTitle,
                     clock: "\(LiveTVNowPlayingInfo.clock(info.elapsed)) / \(LiveTVNowPlayingInfo.clock(info.duration))",
                     position: .live(programmeStart: info.start, programmeEnd: info.end, now: now))
    }

    /// "1:00 – 2:00 PM".
    private static func windowText(start: Date, end: Date) -> String {
        "\(start.formatted(date: .omitted, time: .shortened)) – \(end.formatted(date: .omitted, time: .shortened))"
    }

    @ViewBuilder
    private var fullScreenChrome: some View {
        if let service, !isSportsPresented, session.activeArchive == nil {
            LiveTVProgrammePlayerControls(service: service, channel: channel, model: programmeModel) { plan, startOver, rewind in
                fullScreenChrome(startOver: plan?.startOver == nil ? nil : { startOver("fullscreen") },
                                 liveRewind: plan?.rewind == nil ? nil : { rewind("fullscreen") })
            }
        } else {
            fullScreenChrome(startOver: nil, liveRewind: nil)
        }
    }

    private func fullScreenChrome(startOver: (() -> Void)?, liveRewind: (() -> Void)?) -> some View {
        let layout = chromeLayout(offersLiveRewind: liveRewind != nil)
        return LiveTVFullScreenChrome(
            isVisible: controls.isVisible,
            transport: LiveTVTransportControl(state: session.state),
            centre: layout.centre,
            onTransport: {
                controls.interact()
                session.togglePlayback()
            },
            onStep: stepChannel,
            onLiveRewind: {
                controls.interact()
                liveRewind?()
            },
            onSkip: { delta in
                controls.interact()
                guard let service else { return }
                service.requestArchiveSkip(by: delta)
            }
        ) {
            leadingChromeButton
        } topTrailing: {
            // Build 166: audio, subtitles and picture keep their own control, up here; quality
            // moved to the bottom row as a compact popover.
            if let aether = (session.engine as? AetherLiveTVEngine)?.engine {
                LiveTVBasicControlsButton(engine: aether) { presenting in
                    isShowingPlayerSettings = presenting
                    syncControls()
                    if !presenting { controls.interact() }
                }
            }
            ForEach(layout.bottomActions.filter { $0 == .pictureInPicture || $0 == .rotate }, id: \.self) { action in
                bottomAction(action, isCompact: true)
            }
        } info: {
            // Ticks once a second only while the controls show; hidden, nothing redraws.
            TimelineView(.animation(minimumInterval: 1, paused: !controls.isVisible)) { context in
                LiveTVPlayerProgrammeBlock(
                    channel: channel, content: programmeContent(now: context.date),
                    scoreboard: sportsScoreboard,
                    onScrub: layout.showsSeek && service != nil ? { offset in
                        controls.interact()
                        guard let service else { return }
                        service.requestArchiveSeek(toProgrammeOffset: offset)
                    } : nil)
            }
        } bottomLeading: {
            if let startOver {
                LiveTVStartOverButton {
                    controls.interact()
                    startOver()
                }
            }
            ForEach(layout.leadingActions, id: \.self) { action in
                leadingAction(action)
            }
            ForEach(layout.bottomActions.filter { $0 == .otherStreams }, id: \.self) { action in
                bottomAction(action, isCompact: false)
            }
        } bottomTrailing: {
            // Build 166: the reference's "FHD ⌃": the channel's provider versions in a compact
            // popover anchored here, with each version's replay. The same control as portrait.
            if let service {
                LiveTVQualityMenuButton(service: service, channel: channel,
                                        detectedLabel: quality.badges.first?.text, style: .fullScreen,
                                        onPresentationChanged: { presenting in
                                            isShowingPlayerSettings = presenting
                                            syncControls()
                                            // Closing it brings the controls back for a full idle period.
                                            if !presenting { controls.interact() }
                                        },
                                        onSwitched: { channel = $0 })
            }
            ForEach(layout.bottomActions.filter { $0 == .channels }, id: \.self) { action in
                bottomAction(action, isCompact: true)
            }
            LiveTVPlayerLiveControl(isAtLive: !layout.showsReturnToLive) {
                controls.interact()
                service?.returnToLive()
            }
        }
    }

    @ViewBuilder
    private func leadingAction(_ action: LiveTVPlayerChromeLayout.LeadingAction) -> some View {
        switch action {
        case .programmes:
            LiveTVPlayerTextAction(title: "Programmes", symbol: "chevron.up", identifier: "liveTVPlayerProgrammes") {
                withAnimation(.snappy(duration: 0.25)) { isShowingProgrammes = true }
                syncControls()
            }
            .accessibilityHint("Shows earlier and upcoming programmes over the picture")
        case .game:
            LiveTVPlayerTextAction(title: "Game", symbol: "chevron.up", identifier: "kyroSportsPlayerGame") {
                withAnimation(.snappy(duration: 0.25)) { isShowingGame = true }
                syncControls()
            }
            .accessibilityHint("Shows the score, status and other streams over the picture")
        }
    }

    /// The live scoreboard in the logo slot while a Sports Hub event plays.
    private var sportsScoreboard: AnyView? {
        guard let sports = service?.sportsPlayback, sports.phase == .presented, session.activeArchive == nil,
              let game = sports.currentGame else { return nil }
        return AnyView(KyroSportsPlayerScoreboard(game: game))
    }

    /// Back to the watch screen or Sports Hub, or Stop for a bare player. Unchanged actions and
    /// identifiers from Build 161.
    @ViewBuilder
    private var leadingChromeButton: some View {
        if let onCollapse {
            Button {
                controls.cancel()
                orientationCoordinator.manualInlineCollapseRequested()
                orientationCoordinator.deactivatePlayer()
                onCollapse()
            } label: {
                LiveTVPlayerCircle(symbol: "chevron.down")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Exit Full Screen")
            .accessibilityHint("Returns to the channel details and guide; the channel keeps playing")
            .accessibilityIdentifier("liveTVWatchCollapsePlayer")
        } else if let service, service.presentation.canCollapseToInline {
            Button {
                controls.cancel()
                orientationCoordinator.manualInlineCollapseRequested()
                orientationCoordinator.deactivatePlayer()
                LiveTVCoverTransition.immediate { service.presentation.collapseToInline() }
            } label: {
                LiveTVPlayerCircle(symbol: "chevron.down")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Back to Sports")
            .accessibilityHint("Keeps the game playing above the Sports Hub")
            .accessibilityIdentifier("kyroSportsCollapsePlayer")
        } else {
            Button {
                controls.cancel()
                session.stop(source: .viewer)
                orientationCoordinator.deactivatePlayer()
                dismiss()
            } label: {
                LiveTVPlayerCircle(symbol: "xmark")
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Stop Live TV")
            .accessibilityIdentifier("liveTVPlayerStop")
        }
    }

    @ViewBuilder
    private func bottomAction(_ action: LiveTVPlayerChromeLayout.BottomAction, isCompact: Bool) -> some View {
        switch action {
        case .otherStreams:
            LiveTVPlayerActionPill(title: "Other Streams", symbol: "sportscourt",
                                   identifier: "kyroSportsOtherStreamsButton", isCompact: isCompact) {
                controls.interact()
                isShowingOtherStreams = true
            }
        case .channels:
            LiveTVPlayerActionPill(title: "Channels", symbol: "square.grid.2x2",
                                   identifier: "liveTVPlayerChannels", isCompact: isCompact) {
                controls.interact()
                isShowingChannelPicker = true
            }
            .accessibilityHint("Switch channel")
        case .pictureInPicture:
            LiveTVPlayerActionPill(title: pictureInPicture.isActive ? "Exit Picture in Picture" : "Picture in Picture",
                                   symbol: pictureInPicture.isActive ? "pip.exit" : "pip.enter",
                                   identifier: "liveTVPlayerPictureInPicture", isCompact: isCompact) {
                controls.interact()
                pictureInPicture.toggle()
            }
            .disabled(!pictureInPicture.isPossible && !pictureInPicture.isActive)
        case .rotate:
            let isLandscape = orientationCoordinator.observedOrientation == .landscape
            LiveTVPlayerActionPill(title: isLandscape ? "Portrait" : "Landscape",
                                   symbol: isLandscape ? "rectangle.portrait.rotate" : "rectangle.landscape.rotate",
                                   identifier: "liveTVPlayerRotate", isCompact: isCompact) {
                controls.interact()
                orientationCoordinator.toggleLiveTVOrientation()
            }
            .accessibilityHint("Changes Live TV orientation without stopping playback")
        }
    }

    /// Channel up/down within the playing channel's category. Rapid presses cancel the previous
    /// lookup before it can retune, so the session only ever connects to the last choice.
    private func stepChannel(_ step: Int) {
        guard let service else { return }
        controls.interact()
        channelStep?.cancel()
        let from = channel
        channelStep = Task { @MainActor in
            guard let next = await LiveTVChannelStepper.adjacent(to: from, step: step, source: service),
                  !Task.isCancelled, channel.id == from.id else { return }
            guard service.playFromPlayerPicker(next) else { return }
            channel = next
        }
    }
    #endif

    private var shouldStopOnDisappear: Bool {
        guard let service else { return true }
        guard let presentedEpoch else { return false }
        #if os(iOS)
        // Build 68.1: the same rule as the watch screen. A full-screen player rebuilt while the
        // automatic window shows its stream must not stop it.
        let isPictureInPictureEngaged = pictureInPicture.ownsEngagedSession(session)
        let stops = service.presentation.shouldStopWhenPlayerDisappears(
            presentedAt: presentedEpoch, isPictureInPictureEngaged: isPictureInPictureEngaged)
        KyroLifecycleJournal.record("livetv", "player_disappear",
                                    "\(LiveTVPresentation.journalName(service.presentation.phase)) epoch=\(presentedEpoch) pip_engaged=\(isPictureInPictureEngaged) app=\(KyroLifecycleJournal.applicationStateName()) stop=\(stops)")
        return stops
        #else
        return service.presentation.shouldStopWhenPlayerDisappears(presentedAt: presentedEpoch)
        #endif
    }

    /// The Sports Hub event this player is showing, when it has more than one stream. Ordinary
    /// Live TV playback has no event context and shows no Other Streams control.
    #if os(iOS)
    private var sportsPlayback: KyroSportsPlaybackCoordinator? {
        guard let service, service.sportsPlayback.phase == .presented,
              let context = service.sportsPlayback.context,
              !context.eventAlternatives.isEmpty else { return nil }
        return service.sportsPlayback
    }
    #endif

    /// Build 14 (owner decision): only a first connection and a genuine failure are drawn over the
    /// video. Buffering, seeking and reconnecting show nothing; diagnostics keep the detail.
    @ViewBuilder
    private var statusOverlay: some View {
        switch session.surfaceStatus {
        case .initialConnection:
            statusCapsule("Connecting…")
        case .failure:
            VStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle.fill").font(.title2)
                Text(session.errorMessage ?? LiveTVPlaybackFailure.unknown.message)
                    .font(.subheadline).multilineTextAlignment(.center)
                if let detail = session.failureDetail {
                    Text(detail).font(.caption2.monospaced()).foregroundStyle(.white.opacity(0.7))
                }
                HStack(spacing: 12) {
                    if session.canRetry {
                        Button("Retry") {
                            controls.interact()
                            session.retry()
                        }
                            .buttonStyle(.borderedProminent)
                            .accessibilityHint(session.activeArchive == nil ? "Reconnects this channel" : "Requests this programme again")
                    }
                    #if os(iOS)
                    // Build 165: a catch-up or Start Over that fails can always fall back to live.
                    if session.activeArchive != nil, let service {
                        Button("Watch Live") {
                            controls.interact()
                            service.returnToLive()
                        }
                        .buttonStyle(.bordered)
                        .tint(.white)
                        .accessibilityIdentifier("liveTVPlayerArchiveWatchLive")
                    }
                    #endif
                }
            }
            .foregroundStyle(.white)
            .padding(18)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.top, 82)
            .padding(.horizontal, 28)
        case .none:
            EmptyView()
        }
    }

    private func statusCapsule(_ title: String) -> some View {
        ProgressView(title)
            .tint(.white)
            .foregroundStyle(.white)
            .padding(16)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.top, 82)
    }

}

/// Hosts Aether's decoded subtitle cue stream over the Live TV surface. Aether deliberately keeps
/// subtitle decoding separate from its video surface; without this host overlay a selected EIA-608
/// track can be active (and show a checkmark) while its cues have nowhere to draw.
@MainActor
struct LiveTVSubtitleLayer: View {
    let engine: AetherEngine
    @State private var assSubtitles: ASSSubtitleSession
    @State private var cueHold = SubtitleCueHold()

    init(engine: AetherEngine) {
        self.engine = engine
        _assSubtitles = State(initialValue: ASSSubtitleSession(engine: engine))
    }

    var body: some View {
        AetherSubtitleOverlay(
            engine: engine,
            assSubtitles: assSubtitles,
            cueHold: cueHold,
            sourceTime: engine.clock.sourceTime,
            primaryUsesMovieTimeline: false,
            secondaryUsesMovieTimeline: false,
            livePrimaryCues: [],
            liveSecondaryCues: [],
            appearance: PlayerSettings.shared.effectiveSubtitleAppearance,
            subtitleSyncMs: PlayerSettings.shared.subtitleSyncMs)
    }
}

private struct LiveTVChannelPickerView: View {
    @Environment(\.dismiss) private var dismiss
    let channels: [LiveTVChannel]
    let selectedChannelID: String
    let service: LiveTVService?
    let onSelect: (LiveTVChannel) -> Void
    @State private var query = ""
    @State private var search = LiveTVChannelSearchModel()
    #if os(iOS)
    @State private var paged = LiveTVPagedChannelModel()
    #endif

    var body: some View {
        NavigationStack {
            List {
                ForEach(orderedCategories, id: \.self) { category in
                    Section(category) {
                        ForEach(groups[category] ?? []) { candidate in
                            Button {
                                onSelect(candidate)
                            } label: {
                                HStack {
                                    Text(candidate.name).lineLimit(1)
                                    Spacer()
                                    if candidate.id == selectedChannelID {
                                        Image(systemName: "checkmark").foregroundStyle(.tint)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .onAppear { loadMoreIfNeeded(candidate) }
                        }
                    }
                }
            }
            .navigationTitle("Select Channel")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "Search channels")
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .task { updateSearch() }
            .onChange(of: query) { updateSearch() }
            .onDisappear { search.cancel() }
        }
    }

    private func updateSearch() {
        #if os(iOS)
        if let service {
            paged.reset(service: service, providerID: service.selectedProviderID,
                        catalogRevision: service.channelCatalogRevision, query: query,
                        category: nil, favoritesOnly: false)
            return
        }
        #endif
        search.update(channels: channels, query: query, category: nil, favoritesOnly: false, favoriteIDs: [])
    }

    private var groups: [String: [LiveTVChannel]] {
        #if os(iOS)
        if service != nil { return paged.groups }
        #endif
        return search.groups
    }

    private var orderedCategories: [String] {
        #if os(iOS)
        if service != nil { return paged.orderedCategories }
        #endif
        return search.orderedCategories
    }

    private func loadMoreIfNeeded(_ channel: LiveTVChannel) {
        #if os(iOS)
        if let service { paged.loadPageIfNeeded(around: channel, service: service) }
        #endif
    }
}

#if os(iOS)
struct LiveTVAudioArtwork: View {
    @ObservedObject var engine: AetherEngine
    let channel: LiveTVChannel

    var body: some View {
        if case .audio = engine.videoRoute {
            VStack(spacing: 8) {
                LiveTVChannelLogo(channel: channel, size: CGSize(width: 64, height: 64))
                Text("Audio Playback").font(.caption.weight(.semibold))
            }
            .foregroundStyle(.white)
            .allowsHitTesting(false)
        }
    }
}

/// The shared Phase B1 entry point used by both the portrait watch frame and the full-screen
/// Live TV player. It owns no playback state: all selections go directly to the session's one
/// AetherEngine, and the sheet observes the engine's published track inventory.
struct LiveTVBasicControlsButton: View {
    @ObservedObject private var engine: AetherEngine
    /// Build 165: the stream's detected quality ("FHD"), shown on the settings control. IPTV live
    /// channels carry one rendition, so this labels the stream; it does not switch it.
    let qualityLabel: String?
    let onPresentationChanged: (Bool) -> Void
    @State private var isShowingControls = false

    init(engine: AetherEngine, qualityLabel: String? = nil, onPresentationChanged: @escaping (Bool) -> Void) {
        _engine = ObservedObject(wrappedValue: engine)
        self.qualityLabel = qualityLabel
        self.onPresentationChanged = onPresentationChanged
    }

    private var route: LiveTVStatsSample.Route {
        switch engine.videoRoute {
        case .none: .none
        case .remoteBypass: .remoteHLS
        case .loopback: .loopbackHLS
        case .software: .software
        case .audio: .audioOnly
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            if route != .none {
                Button {
                    onPresentationChanged(true)
                    isShowingControls = true
                } label: {
                    if let qualityLabel {
                        HStack(spacing: 5) {
                            Text(qualityLabel).font(.headline.weight(.bold))
                            Image(systemName: "chevron.down").font(.caption.weight(.bold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 6)
                        .frame(minWidth: 44, minHeight: 44)
                        .contentShape(Rectangle())
                    } else {
                        Image(systemName: "slider.horizontal.3")
                            .font(.headline.weight(.semibold))
                            .frame(width: 44, height: 44)
                            .background(.ultraThinMaterial, in: Circle())
                    }
                }
                .accessibilityLabel(qualityLabel.map { "Live TV Controls, \($0)" } ?? "Live TV Controls")
                .accessibilityHint("Choose audio, subtitles, or picture aspect")
                .accessibilityIdentifier("liveTVBasicControls")

            }

            if LiveTVPlayerControlCapabilities.canRouteOutput(route: route) {
                AirPlayRoutePicker { presenting in
                    onPresentationChanged(presenting)
                }
                .frame(width: 44, height: 44)
                .siloPlayerGlass(in: Circle(), interactive: true)
            }
        }
        .sheet(isPresented: $isShowingControls) {
            LiveTVBasicControlsSheet(engine: engine)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .onChange(of: isShowingControls) { _, shown in
            onPresentationChanged(shown)
        }
    }
}

private struct LiveTVBasicControlsSheet: View {
    @ObservedObject var engine: AetherEngine
    @Environment(\.dismiss) private var dismiss
    @State private var aspect: VideoGravity
    @State private var isShowingStreamInformation = false

    init(engine: AetherEngine) {
        self._engine = ObservedObject(wrappedValue: engine)
        self._aspect = State(initialValue: Self.aspect(for: engine.videoGravity))
    }

    private var route: LiveTVStatsSample.Route {
        switch engine.videoRoute {
        case .none: .none
        case .remoteBypass: .remoteHLS
        case .loopback: .loopbackHLS
        case .software: .software
        case .audio: .audioOnly
        }
    }

    private static func aspect(for gravity: AVLayerVideoGravity) -> VideoGravity {
        VideoGravity.allCases.first {
            $0.avGravity.rawValue == gravity.rawValue
        } ?? .fit
    }

    var body: some View {
        NavigationStack {
            List {
                if LiveTVPlayerControlCapabilities.canSelectAudio(
                    route: route, trackCount: engine.audioTracks.count) {
                    Section("Audio") {
                        ForEach(engine.audioTracks) { track in
                            Button {
                                engine.selectAudioTrack(index: track.id)
                            } label: {
                                LiveTVTrackRow(
                                    title: LiveTVTrackLabel.audio(track),
                                    isSelected: engine.activeAudioTrackIndex == track.id)
                            }
                        }
                    }
                }

                if LiveTVPlayerControlCapabilities.canSelectSubtitles(
                    route: route, trackCount: engine.subtitleTracks.count) {
                    Section("Subtitles") {
                        Button {
                            engine.clearSubtitle()
                        } label: {
                            LiveTVTrackRow(
                                title: "Off",
                                isSelected: engine.activeSubtitleTrackIndex == nil)
                        }

                        ForEach(engine.subtitleTracks) { track in
                            Button {
                                engine.selectSubtitleTrack(index: track.id)
                            } label: {
                                LiveTVTrackRow(
                                    title: LiveTVTrackLabel.subtitle(track),
                                    isSelected: engine.activeSubtitleTrackIndex == track.id)
                            }
                        }
                    }
                }

                if LiveTVPlayerControlCapabilities.canChangeAspect(route: route) {
                    Section("Video") {
                        Picker("Aspect", selection: Binding(
                            get: { aspect },
                            set: { newValue in
                                aspect = newValue
                                PlayerSettings.shared.setVideoGravity(newValue)
                                engine.videoGravity = newValue.avGravity
                            })) {
                            ForEach(VideoGravity.allCases, id: \.self) { gravity in
                                Text(gravity.label).tag(gravity)
                            }
                        }
                    }
                }

                if LiveTVPlayerControlCapabilities.canShowStreamInformation(route: route) {
                    Section("Support") {
                        Button {
                            isShowingStreamInformation = true
                        } label: {
                            Label("Stream Information", systemImage: "chart.xyaxis.line")
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                        }
                        .accessibilityHint("Shows technical information about the playing stream")
                        .accessibilityIdentifier("liveTVStreamInformation")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Live TV Controls")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .sheet(isPresented: $isShowingStreamInformation) {
            LiveTVStreamStatsSheet(engine: engine)
        }
        .preferredColorScheme(.dark)
    }
}

private struct LiveTVTrackRow: View {
    let title: String
    let isSelected: Bool

    var body: some View {
        HStack {
            Text(title)
                .lineLimit(2)
            Spacer(minLength: 12)
            if isSelected {
                Image(systemName: "checkmark")
                    .fontWeight(.semibold)
                    .foregroundStyle(.tint)
            }
        }
        .contentShape(Rectangle())
    }
}

private enum LiveTVTrackLabel {
    static func audio(_ track: TrackInfo) -> String {
        let candidates: [String?] = [track.name, track.language, track.isAtmos ? "Atmos" : nil,
                                     track.isAtmos ? nil : TrackLabels.audioLayout(
                                        channelLayout: track.channelLayout, channels: track.channels),
                                     track.codec.isEmpty ? nil : track.codec.uppercased()]
        var parts = candidates.compactMap { value -> String? in
            guard let value, !value.isEmpty else { return nil }
            return value
        }
        if parts.isEmpty { parts = ["Audio track \(track.id)"] }
        return parts.joined(separator: " · ")
    }

    static func subtitle(_ track: TrackInfo) -> String {
        let candidates: [String?] = [track.name, track.language, track.codec.isEmpty ? nil : track.codec.uppercased(),
                                     track.isForced ? "Forced" : nil, track.isHearingImpaired ? "SDH" : nil]
        var parts = candidates.compactMap { value -> String? in
            guard let value, !value.isEmpty else { return nil }
            return value
        }
        if parts.isEmpty { parts = ["Subtitle track \(track.id)"] }
        return parts.joined(separator: " · ")
    }
}
#endif
