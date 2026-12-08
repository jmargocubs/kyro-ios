import Foundation

/// Build 165: where playback is relative to the programme and to live, and what the player may
/// offer. Pure: the overlay and the programme panel draw this, they do not decide it.
///
/// Live-only: no seek bar thumb, no skip buttons, no "behind live". The programme bar shows how far
/// the broadcast has got, which is not a position the viewer can move.
/// Archive: the bar is the viewer's position inside the programme, skip and scrub are offered, and
/// Return to Live is always available.
struct LiveTVPlaybackPosition: Equatable, Sendable {
    enum Mode: Equatable, Sendable {
        case live
        case catchup
        case startOver
    }

    let mode: Mode
    /// Seconds into the programme the picture shows.
    let programmeOffset: TimeInterval
    let programmeDuration: TimeInterval
    /// Furthest point the viewer may move to: the programme's end for catch-up, the broadcast's
    /// current point for Start Over, the same for live.
    let reachableOffset: TimeInterval
    /// Seconds behind the live broadcast; nil for live and for catch-up of a finished programme.
    let behindLive: TimeInterval?

    var isSeekable: Bool { mode != .live }
    var progress: Double { programmeDuration > 0 ? min(1, max(0, programmeOffset / programmeDuration)) : 0 }
    /// Share of the programme that has been broadcast, for the Start Over bar's live marker.
    var reachableProgress: Double { programmeDuration > 0 ? min(1, max(0, reachableOffset / programmeDuration)) : 0 }

    /// Live: the broadcast's point in the current programme.
    static func live(programmeStart: Date, programmeEnd: Date, now: Date) -> Self {
        let duration = max(0, programmeEnd.timeIntervalSince(programmeStart))
        let offset = min(max(0, now.timeIntervalSince(programmeStart)), duration)
        return Self(mode: .live, programmeOffset: offset, programmeDuration: duration,
                    reachableOffset: offset, behindLive: nil)
    }

    /// Archive: the engine's position in `request`, at `now`.
    static func archive(_ request: LiveTVArchiveRequest, enginePosition: TimeInterval?, now: Date) -> Self {
        let duration = max(0, request.programmeEnd.timeIntervalSince(request.programmeStart))
        let broadcast = min(max(0, now.timeIntervalSince(request.programmeStart)), duration)
        let offset = min(request.programmeOffset(enginePosition: enginePosition ?? 0), duration)
        let isLiveProgramme = now < request.programmeEnd
        return Self(mode: request.kind == .startOver ? .startOver : .catchup,
                    programmeOffset: offset, programmeDuration: duration,
                    reachableOffset: isLiveProgramme ? broadcast : duration,
                    behindLive: request.kind == .timeShift
                        ? max(0, now.timeIntervalSince(request.programmeStart) - offset)
                        : isLiveProgramme ? max(0, broadcast - offset) : nil)
    }

    /// Where a skip of `delta` seconds lands, kept inside what can be reached. A Start Over skip
    /// forward stops 30 s short of the broadcast so it never asks the archive for the future.
    func skipTarget(by delta: TimeInterval) -> TimeInterval {
        clampedTarget(programmeOffset + delta)
    }

    func clampedTarget(_ target: TimeInterval) -> TimeInterval {
        let limit = mode == .startOver ? max(0, reachableOffset - 30) : max(0, reachableOffset - 5)
        return min(max(0, target), limit)
    }

    /// "12:30 behind live", "1:02:09 behind live".
    var behindLiveText: String? {
        guard let behindLive, behindLive >= 30 else { return nil }
        return "\(LiveTVNowPlayingInfo.clock(behindLive)) behind live"
    }
}

/// What ends an archive session.
enum LiveTVArchiveEndAction: Equatable, Sendable {
    /// Catch-up or Start Over played out: continue on the live stream, never leave a frozen frame.
    case returnToLive
    static func resolve(_ request: LiveTVArchiveRequest) -> Self { .returnToLive }
}

/// Build 166: a player surface that opens over a channel (full screen from the watch screen, the
/// cover re-presented by a Picture in Picture restore) asks the session to play it. Live, that is
/// a no-op for the playing channel. From the archive it was a retune to live, which dropped the
/// programme and position the viewer was watching. The archive now stays unless it is stopped.
enum LiveTVArchiveContinuity {
    static func keepsArchive(presentedChannelID: String, activeChannelID: String?,
                             activeArchive: LiveTVArchiveRequest?, state: LiveTVPlaybackState) -> Bool {
        guard let activeArchive, activeChannelID == presentedChannelID,
              activeArchive.channelID == presentedChannelID else { return false }
        return state != .stopped
    }
}

/// Build 12: how archive seeks spend provider requests. A seek inside what the engine holds is a
/// local move and goes at once; a new provider request costs about a second of connecting and a
/// fresh connection, so repeated presses and scrubs are coalesced into one, latest position wins.
enum LiveTVArchiveSeekPolicy {
    /// A refused forward move this close to the playing position is usually data still arriving
    /// over the archive's one connection: wait for it in place before asking the provider again.
    static let waitableForwardSeconds: TimeInterval = 75
    /// In-place retries for such a move, seconds after the refusal. No provider request.
    static let heldRetryDelays: [Double] = [0.4, 0.8]
    /// A re-request waits this long for further presses; only the newest target is requested.
    static let rerequestDebounceSeconds: Double = 0.35
    /// After a minute-aligned re-request, how often and how long to try the exact landing.
    static let landingRetrySeconds: Double = 0.75
    /// Build 14: 8 s became 12 s. Each try can now wait on the data still arriving over the new
    /// connection (paused included), instead of giving up on its first unconfirmed answer.
    static let landingBudgetSeconds: Double = 12
    /// A re-request already within this of the target needs no correction.
    static let landingToleranceSeconds: TimeInterval = 0.25

    // Build 14: one seek's confirmation. Build 13 polled every 50 ms for up to 8 s and treated
    // anything but an exact event as nothing. The wait is now bounded at 6 s overall and 1.5 s
    // after the engine's own `.stalled` give-up (a late landing still counts inside that), and the
    // settled clock can confirm a landing. These bounds are not measured against the provider:
    // nothing the viewer sees waits on them (the pending target shows at once and a newer press
    // supersedes), they only decide how soon a seek that did not move is re-requested.
    static let confirmationTimeoutSeconds: Double = 6
    static let stalledLandingGraceSeconds: Double = 1.5
    static let positionToleranceSeconds: TimeInterval = 1.5
    /// The clock can still show the old position for a moment after the seek is issued.
    static let positionConfirmationDelaySeconds: Double = 0.3
    /// An unconfirmed seek whose engine position is this close to the target is treated as landed
    /// rather than re-requested (a keyframe or overshoot away, not a seek that did not happen).
    static let reconcileToleranceSeconds: TimeInterval = 10

    /// Worth waiting for in place: forward, and within reach of the download.
    static func waitsInPlace(target: TimeInterval, from current: TimeInterval) -> Bool {
        target > current && target - current <= waitableForwardSeconds
    }

    /// Xtream archives start on whole minutes, so a re-request for 12:40 starts at 12:00. Where the
    /// engine should then move to reach the target, or nil when the start is close enough.
    static func landingCorrection(for request: LiveTVArchiveRequest, targetOffset: TimeInterval) -> TimeInterval? {
        guard let position = request.enginePosition(forProgrammeOffset: targetOffset),
              position >= landingToleranceSeconds else { return nil }
        return position
    }

    /// Journal bucket for seek latency: timing only.
    static func milliseconds(since start: Double, now: Double = ProcessInfo.processInfo.systemUptime) -> Int {
        Int(max(0, (now - start) * 1_000).rounded())
    }
}

/// Build 14: what the seek coordinator needs from the session. `LiveTVPlayerSession` provides it;
/// tests provide a fake.
@MainActor
protocol LiveTVArchiveSeekSession: AnyObject {
    var activeArchive: LiveTVArchiveRequest? { get }
    /// The pending target while a seek is on its way, otherwise the engine's position.
    var playbackPosition: Double? { get }
    /// The engine's own position, ignoring any pending target.
    var observedEnginePosition: Double? { get }
    var isArchiveSeekReady: Bool { get }
    var state: LiveTVPlaybackState { get }
    func beginArchiveSeek(toEnginePosition seconds: Double) -> Int?
    func performArchiveSeek(serial: Int) async -> LiveTVArchiveSeekOutcome
    func isLatestArchiveSeek(_ serial: Int) -> Bool
    func abandonArchiveSeek(_ serial: Int)
    func recordPlaybackEvent(_ event: String, _ detail: String)
}

/// Build 14: archive seeking, moved out of the iOS-only service so its behaviour can be tested
/// with a fake session and a stepped clock.
///
/// The strategy for an Xtream archive, which is one forward-only connection with minute-aligned
/// starts:
/// - Every press sets the pending target at once (the bar and a following press see it) and is
///   sent to the engine; the newest press wins and older answers do nothing.
/// - Inside what the engine holds the move is local. A refused forward move within reach of the
///   download is retried in place briefly; anything else is one provider re-request for the
///   newest target, debounced so a run of presses costs one request.
/// - A seek the engine never confirmed is reconciled against where the engine actually is: near
///   the target it counts as landed; otherwise it is re-requested, so the viewer never has to
///   press the same button again.
/// - A re-request starts on the target's minute; the exact second is then sought inside it,
///   retried while the data arrives, paused or playing. If that runs out the picture stays on the
///   minute, which is the provider's own granularity.
@MainActor
final class LiveTVArchiveSeekCoordinator {
    private weak var session: (any LiveTVArchiveSeekSession)?
    /// Starts `request` as a continuation of the current viewing. False when it cannot be played.
    var rerequest: (LiveTVArchiveRequest) -> Bool
    var sleep: @MainActor (Double) async -> Void = { seconds in try? await Task.sleep(for: .seconds(seconds)) }
    var now: @MainActor () -> Double = { ProcessInfo.processInfo.systemUptime }
    /// Every seek outcome, for tests and the journal.
    private(set) var outcomes: [String] = []

    init(session: any LiveTVArchiveSeekSession, rerequest: @escaping (LiveTVArchiveRequest) -> Bool) {
        self.session = session
        self.rerequest = rerequest
    }

    private func record(_ event: String, _ detail: String) {
        outcomes.append(event)
        session?.recordPlaybackEvent(event, detail)
    }

    private func ms(since start: Double) -> Int { Int(max(0, (now() - start) * 1_000).rounded()) }

    func skip(by delta: TimeInterval, at date: Date = .now) {
        guard let session, let request = session.activeArchive else { return }
        // `playbackPosition` includes a pending target, so a second press adds to the first.
        let position = LiveTVPlaybackPosition.archive(request, enginePosition: session.playbackPosition, now: date)
        seek(toProgrammeOffset: position.skipTarget(by: delta), at: date)
    }

    /// Correct a new request's initial minute landing without another provider reload.
    func correctInitialLanding(_ request: LiveTVArchiveRequest, offset: TimeInterval) {
        guard let session, session.activeArchive == request,
              let position = LiveTVArchiveSeekPolicy.landingCorrection(for: request, targetOffset: offset),
              let serial = session.beginArchiveSeek(toEnginePosition: position) else { return }
        Task { @MainActor [weak self] in
            await self?.land(on: request, serial: serial, enginePosition: position)
        }
    }

    func seek(toProgrammeOffset target: TimeInterval, at date: Date = .now) {
        guard let session, let request = session.activeArchive else { return }
        let position = LiveTVPlaybackPosition.archive(request, enginePosition: session.playbackPosition, now: date)
        let clamped = position.clampedTarget(target)
        let current = position.programmeOffset
        let engineTarget = clamped - request.requestStart.timeIntervalSince(request.programmeStart)
        guard let serial = session.beginArchiveSeek(toEnginePosition: engineTarget) else { return }
        record("seek_request", "serial=\(serial) offset_s=\(Int(clamped)) from_s=\(Int(current)) state=\(session.state)")
        let startedAt = now()
        Task { @MainActor [weak self] in
            await self?.run(serial: serial, request: request, offset: clamped, current: current,
                            engineTarget: engineTarget, startedAt: startedAt)
        }
    }

    private func run(serial: Int, request: LiveTVArchiveRequest, offset: TimeInterval, current: TimeInterval,
                     engineTarget: TimeInterval, startedAt: Double) async {
        guard let session else { return }
        var outcome = await session.performArchiveSeek(serial: serial)
        if outcome == .refused, engineTarget >= 0, LiveTVArchiveSeekPolicy.waitsInPlace(target: offset, from: current) {
            for delay in LiveTVArchiveSeekPolicy.heldRetryDelays where outcome == .refused {
                await sleep(delay)
                guard session.isLatestArchiveSeek(serial) else { return }
                outcome = await session.performArchiveSeek(serial: serial)
            }
        }
        switch outcome {
        case .landed:
            let actual = session.observedEnginePosition.map { String(format: "%.1f", $0 - engineTarget) } ?? "na"
            record("seek_landed", "serial=\(serial) ms=\(ms(since: startedAt)) delta_s=\(actual)")
        case .superseded:
            record("seek_superseded", "serial=\(serial)")
        case .unconfirmed:
            guard session.isLatestArchiveSeek(serial), session.activeArchive == request else { return }
            if let position = session.observedEnginePosition,
               abs(position - engineTarget) <= LiveTVArchiveSeekPolicy.reconcileToleranceSeconds {
                session.abandonArchiveSeek(serial)
                record("seek_reconciled", "serial=\(serial) ms=\(ms(since: startedAt)) delta_s=\(String(format: "%.1f", position - engineTarget))")
                return
            }
            record("seek_unconfirmed", "serial=\(serial) ms=\(ms(since: startedAt)) action=rerequest")
            await scheduleRerequest(request, offset: offset, serial: serial, startedAt: startedAt)
        case .refused:
            record("seek_refused", "serial=\(serial) ms=\(ms(since: startedAt))")
            await scheduleRerequest(request, offset: offset, serial: serial, startedAt: startedAt)
        }
    }

    /// One provider request for the newest target of a run of refused or unconfirmed seeks.
    private func scheduleRerequest(_ request: LiveTVArchiveRequest, offset: TimeInterval, serial: Int,
                                   startedAt: Double) async {
        await sleep(LiveTVArchiveSeekPolicy.rerequestDebounceSeconds)
        guard let session else { return }
        // The viewer may have moved on while the engine answered.
        guard session.isLatestArchiveSeek(serial), session.activeArchive == request else {
            session.abandonArchiveSeek(serial)
            return
        }
        let moved = request.shifted(toProgrammeOffset: offset)
        guard moved != request else {
            // The target's minute is the one playing, just not downloaded yet: asking the
            // provider again would restart the same request. Wait for the data instead.
            let enginePosition = offset - request.requestStart.timeIntervalSince(request.programmeStart)
            await land(on: request, serial: serial, enginePosition: enginePosition)
            return
        }
        record("seek_rerequest", "serial=\(serial) offset_min=\(Int(offset / 60)) waited_ms=\(ms(since: startedAt))")
        guard rerequest(moved) else {
            session.abandonArchiveSeek(serial)
            record("seek_failed", "serial=\(serial) reason=unaddressable")
            return
        }
        guard session.activeArchive == moved, session.state != .failed else { return }
        guard let enginePosition = LiveTVArchiveSeekPolicy.landingCorrection(for: moved, targetOffset: offset) else {
            record("seek_landed", "serial=\(serial) ms=\(ms(since: startedAt)) via=rerequest_minute")
            return
        }
        guard let newSerial = session.beginArchiveSeek(toEnginePosition: enginePosition) else { return }
        await land(on: moved, serial: newSerial, enginePosition: enginePosition)
    }

    /// The re-request started on the minute before the target. Once it can seek, move to the
    /// exact second inside it, retrying while the data arrives; any newer seek or load ends this.
    private func land(on request: LiveTVArchiveRequest, serial: Int, enginePosition: TimeInterval) async {
        let startedAt = now()
        var tries = 0
        while now() - startedAt < LiveTVArchiveSeekPolicy.landingBudgetSeconds {
            await sleep(LiveTVArchiveSeekPolicy.landingRetrySeconds)
            guard let session, session.activeArchive == request, session.isLatestArchiveSeek(serial) else { return }
            guard session.isArchiveSeekReady else { continue }
            tries += 1
            switch await session.performArchiveSeek(serial: serial) {
            case .landed:
                record("seek_landed", "serial=\(serial) via=landing tries=\(tries) ms=\(ms(since: startedAt))")
                return
            case .superseded:
                return
            case .refused, .unconfirmed:
                continue
            }
        }
        guard let session, session.isLatestArchiveSeek(serial) else { return }
        session.abandonArchiveSeek(serial)
        record("seek_landing_gave_up", "serial=\(serial) tries=\(tries) delta_s=\(Int(enginePosition)) kept=minute")
    }
}

#if os(iOS)
// MARK: Service orchestration

extension LiveTVService {
    /// Catch-up for a finished programme, or Start Over for the one on now, on the channel that is
    /// playing. False when the entry cannot be played or the provider cannot be addressed.
    @discardableResult
    func playFromArchive(_ entry: LiveTVProgrammeTimeline.Entry, on channel: LiveTVChannel,
                         continuation: Bool = false) -> Bool {
        guard entry.isPlayable, entry.phase != .upcoming, let streamID = channel.streamID else { return false }
        let request = LiveTVArchiveRequest(kind: entry.phase == .current ? .startOver : .catchup,
                                           channelID: channel.id, streamID: streamID, programmeID: entry.id,
                                           programmeTitle: entry.title, programmeStart: entry.start,
                                           programmeEnd: entry.end)
        guard startArchive(request, on: channel, continuation: continuation) else { return false }
        if continuation { archiveSeeks.correctInitialLanding(request, offset: 0) }
        return true
    }

    func startOverFromLive(_ entry: LiveTVProgrammeTimeline.Entry, on channel: LiveTVChannel, now: Date = .now) {
        guard playerSession.canStartTimeShift(on: channel), entry.phase == .current,
              entry.start <= now, now < entry.end else { return }
        playerSession.recordPlaybackEvent("start_over_request", "start_min=\(Int(entry.start.timeIntervalSince1970 / 60))")
        _ = playFromArchive(entry, on: channel, continuation: true)
    }

    func liveRewindRequest(on channel: LiveTVChannel, target: Date, now: Date) -> LiveTVArchiveRequest? {
        guard playerSession.canStartTimeShift(on: channel) else { return nil }
        return LiveTVLiveRewind.request(channelID: channel.id, streamID: channel.streamID,
                                       support: channel.archive ?? archive.cachedSupport(for: channel.id),
                                       panelZoneKnown: archive.panelZone(for: channel) != nil,
                                       target: target, now: now)
    }

    func rewindFromLive(on channel: LiveTVChannel, now: Date = .now) {
        if playerSession.activeArchive?.channelID == channel.id {
            requestArchiveSkip(by: -10, now: now)
            return
        }
        let target = now.addingTimeInterval(-10)
        guard let request = liveRewindRequest(on: channel, target: target, now: now) else { return }
        playerSession.recordPlaybackEvent("live_to_archive",
            "requested_min=\(Int(target.timeIntervalSince1970 / 60)) archive_min=\(Int(request.requestStart.timeIntervalSince1970 / 60))")
        _ = startArchive(request, on: channel, continuation: true)
    }

    @discardableResult
    func startArchive(_ request: LiveTVArchiveRequest, on channel: LiveTVChannel, continuation: Bool = false) -> Bool {
        bindArchiveEvents()
        guard let url = archive.begin(request, channel: channel) else {
            KyroLifecycleJournal.record("livetv", "archive_unaddressable", "kind=\(request.kind.rawValue)")
            return false
        }
        if presentation.activeChannel?.id != channel.id { presentation.playerChannelChanged(to: channel) }
        playerSession.playArchive(channel, url: url, request: request, continuation: continuation)
        return true
    }

    /// Build 14: an archive seek's provider re-request, on the channel playing.
    func continueArchive(_ request: LiveTVArchiveRequest) -> Bool {
        guard let channel = playerSession.playbackChannel, channel.id == request.channelID else { return false }
        return startArchive(request, on: channel, continuation: true)
    }

    /// Build 166: the quality selector chose another version of the channel. Live, it tunes that
    /// version. From the archive, it plays the same programme from the same minute on that version
    /// (one connection: the old one closes first), and refuses rather than falling back to live
    /// when the version cannot play it.
    @discardableResult
    func switchQuality(to variant: LiveTVQualityVariant, now: Date = .now) -> Bool {
        guard let playing = playerSession.playbackChannel else { return playFromPlayerPicker(variant.channel) }
        let request = playerSession.activeArchive
        let choice = LiveTVQualityVariants.choice(for: variant, playingChannelID: playing.id, archive: request,
                                                  panelZoneKnown: archive.panelZone(for: variant.channel) != nil, now: now)
        KyroLifecycleJournal.record("livetv", "quality_switch",
                                    "to=\(variant.label) archive=\(request != nil) choice=\(String(describing: choice).prefix(24))")
        switch choice {
        case .current, .unavailableForArchive: return false
        case .available:
            guard let request else { return playFromPlayerPicker(variant.channel) }
            guard let streamID = variant.channel.streamID else { return false }
            let position = LiveTVPlaybackPosition.archive(request, enginePosition: playerSession.playbackPosition, now: now)
            let moved = request.retargeted(channelID: variant.channel.id, streamID: streamID,
                                           programmeOffset: position.programmeOffset)
            return startArchive(moved, on: variant.channel)
        }
    }

    /// Back to the live stream of the channel playing from its archive. One session throughout:
    /// the archive connection closes before the live one opens.
    func returnToLive() {
        guard playerSession.activeArchive != nil, let channel = playerSession.playbackChannel else { return }
        archive.endAttempt()
        KyroLifecycleJournal.record("livetv", "archive_return_to_live", "")
        playerSession.play(channel, preservingPauseWhenReturning: true)
    }

    /// Moves inside the archive programme (see `LiveTVArchiveSeekCoordinator`). Synchronous for
    /// the caller: the target is the session's pending position before anything awaits.
    func requestArchiveSeek(toProgrammeOffset target: TimeInterval, now: Date = .now) {
        archiveSeeks.seek(toProgrammeOffset: target, at: now)
    }

    func requestArchiveSkip(by delta: TimeInterval, now: Date = .now) {
        if delta > 0, let request = playerSession.activeArchive, request.kind == .timeShift {
            let position = LiveTVPlaybackPosition.archive(request, enginePosition: playerSession.playbackPosition, now: now)
            if position.programmeOffset + delta >= position.reachableOffset - LiveTVLiveRewind.archiveLag {
                returnToLive()
                return
            }
        }
        archiveSeeks.skip(by: delta, at: now)
    }

    /// Wires the controller's archive callbacks to verification once.
    private func bindArchiveEvents() {
        let controller = playerSession.controller
        guard controller.onArchiveEvent == nil else { return }
        controller.onArchiveEvent = { [weak self] event in
            guard let self else { return }
            switch event {
            case .started(let request):
                self.archive.attemptStarted(request, channel: self.playerSession.playbackChannel)
            case .ended(let request):
                KyroLifecycleJournal.record("livetv", "archive_ended", "kind=\(request.kind.rawValue)")
                switch LiveTVArchiveEndAction.resolve(request) {
                case .returnToLive: self.returnToLive()
                }
            }
        }
        controller.onArchiveStartFailure = { [weak self] request, failure in
            guard let self, let url = self.archive.attemptFailedBeforeStart(request, channel: self.playerSession.playbackChannel) else {
                return false
            }
            KyroLifecycleJournal.record("livetv", "archive_fallback_format", "after=\(failure)")
            self.playerSession.restartArchive(url: url)
            return true
        }
    }
}
#endif
