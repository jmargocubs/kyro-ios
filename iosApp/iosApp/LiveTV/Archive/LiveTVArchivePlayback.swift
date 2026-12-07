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
                    behindLive: isLiveProgramme ? max(0, broadcast - offset) : nil)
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
    static let landingBudgetSeconds: Double = 8
    /// A re-request already within this of the target needs no correction.
    static let landingToleranceSeconds: TimeInterval = 0.25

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

#if os(iOS)
// MARK: Service orchestration

extension LiveTVService {
    /// Catch-up for a finished programme, or Start Over for the one on now, on the channel that is
    /// playing. False when the entry cannot be played or the provider cannot be addressed.
    @discardableResult
    func playFromArchive(_ entry: LiveTVProgrammeTimeline.Entry, on channel: LiveTVChannel) -> Bool {
        guard entry.isPlayable, entry.phase != .upcoming, let streamID = channel.streamID else { return false }
        let request = LiveTVArchiveRequest(kind: entry.phase == .current ? .startOver : .catchup,
                                           channelID: channel.id, streamID: streamID, programmeID: entry.id,
                                           programmeTitle: entry.title, programmeStart: entry.start,
                                           programmeEnd: entry.end)
        return startArchive(request, on: channel)
    }

    @discardableResult
    func startArchive(_ request: LiveTVArchiveRequest, on channel: LiveTVChannel) -> Bool {
        bindArchiveEvents()
        guard let url = archive.begin(request, channel: channel) else {
            KyroLifecycleJournal.record("livetv", "archive_unaddressable", "kind=\(request.kind.rawValue)")
            return false
        }
        if presentation.activeChannel?.id != channel.id { presentation.playerChannelChanged(to: channel) }
        playerSession.playArchive(channel, url: url, request: request)
        return true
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
        playerSession.play(channel)
    }

    /// Moves inside the archive programme. Inside what the engine holds it seeks; anywhere else
    /// (before the request's start, or ahead of what has arrived) it re-requests from that minute.
    ///
    /// Build 12: synchronous for the caller. The target becomes the session's pending position
    /// before anything awaits, so the bar stays where the viewer let go and a second skip adds to
    /// the first. Latest wins throughout: an older seek that answers late does nothing, and a
    /// re-request waits briefly so a run of presses costs the provider one request.
    func requestArchiveSeek(toProgrammeOffset target: TimeInterval, now: Date = .now) {
        guard let request = playerSession.activeArchive, let channel = playerSession.playbackChannel else { return }
        let position = LiveTVPlaybackPosition.archive(request, enginePosition: playerSession.playbackPosition, now: now)
        let clamped = position.clampedTarget(target)
        let current = position.programmeOffset
        let engineTarget = clamped - request.requestStart.timeIntervalSince(request.programmeStart)
        guard let serial = playerSession.beginArchiveSeek(toEnginePosition: engineTarget) else { return }
        let startedAt = ProcessInfo.processInfo.systemUptime
        Task { [weak self] in
            guard let self else { return }
            var outcome = await self.playerSession.performArchiveSeek(serial: serial)
            if outcome == .refused, engineTarget >= 0, LiveTVArchiveSeekPolicy.waitsInPlace(target: clamped, from: current) {
                for delay in LiveTVArchiveSeekPolicy.heldRetryDelays where outcome == .refused {
                    try? await Task.sleep(for: .seconds(delay))
                    guard self.playerSession.isLatestArchiveSeek(serial) else { return }
                    outcome = await self.playerSession.performArchiveSeek(serial: serial)
                }
            }
            switch outcome {
            case .landed:
                // Build 166: shows on a device run whether the panel's archive answers seeks in place.
                KyroLifecycleJournal.record("livetv", "archive_seek_engine",
                                            "offset_min=\(Int(clamped / 60)) ms=\(LiveTVArchiveSeekPolicy.milliseconds(since: startedAt))")
            case .superseded:
                break
            case .unconfirmed:
                // Native recovery can still finish on this connection. Do not turn a timeout into
                // a second provider request, or count it as a successful in-place seek.
                KyroLifecycleJournal.record("livetv", "archive_seek_unconfirmed",
                                            "ms=\(LiveTVArchiveSeekPolicy.milliseconds(since: startedAt))")
            case .refused:
                self.scheduleArchiveRerequest(request, offset: clamped, channel: channel, serial: serial, startedAt: startedAt)
            }
        }
    }

    func requestArchiveSkip(by delta: TimeInterval, now: Date = .now) {
        guard let request = playerSession.activeArchive else { return }
        // `playbackPosition` includes a pending target, so a second press adds to the first.
        let position = LiveTVPlaybackPosition.archive(request, enginePosition: playerSession.playbackPosition, now: now)
        requestArchiveSeek(toProgrammeOffset: position.skipTarget(by: delta), now: now)
    }

    /// One provider request for the newest target of a run of refused seeks.
    private func scheduleArchiveRerequest(_ request: LiveTVArchiveRequest, offset: TimeInterval, channel: LiveTVChannel,
                                          serial: Int, startedAt: Double) {
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(LiveTVArchiveSeekPolicy.rerequestDebounceSeconds))
            guard let self else { return }
            // The viewer may have moved on while the engine answered.
            guard self.playerSession.isLatestArchiveSeek(serial), self.playerSession.activeArchive == request else {
                self.playerSession.abandonArchiveSeek(serial)
                return
            }
            let moved = request.shifted(toProgrammeOffset: offset)
            guard moved != request else {
                // The target's minute is the one playing, just not downloaded yet: asking the
                // provider again would restart the same request. Wait for the data instead.
                let enginePosition = offset - request.requestStart.timeIntervalSince(request.programmeStart)
                self.landArchiveSeek(on: request, serial: serial, enginePosition: enginePosition)
                return
            }
            KyroLifecycleJournal.record("livetv", "archive_seek_rerequest",
                                        "offset_min=\(Int(offset / 60)) waited_ms=\(LiveTVArchiveSeekPolicy.milliseconds(since: startedAt))")
            guard self.startArchive(moved, on: channel) else {
                self.playerSession.abandonArchiveSeek(serial)
                return
            }
            guard self.playerSession.activeArchive == moved,
                  self.playerSession.state != .failed,
                  let enginePosition = LiveTVArchiveSeekPolicy.landingCorrection(for: moved, targetOffset: offset),
                  let newSerial = self.playerSession.beginArchiveSeek(toEnginePosition: enginePosition) else { return }
            self.landArchiveSeek(on: moved, serial: newSerial, enginePosition: enginePosition)
        }
    }

    /// The re-request started on the minute before the target. Once it plays, move to the exact
    /// target inside it, retrying while the data arrives; any viewer seek or new load ends this.
    private func landArchiveSeek(on request: LiveTVArchiveRequest, serial: Int, enginePosition: TimeInterval) {
        let startedAt = ProcessInfo.processInfo.systemUptime
        Task { [weak self] in
            while LiveTVArchiveSeekPolicy.milliseconds(since: startedAt) < Int(LiveTVArchiveSeekPolicy.landingBudgetSeconds * 1_000) {
                try? await Task.sleep(for: .seconds(LiveTVArchiveSeekPolicy.landingRetrySeconds))
                guard let self, !Task.isCancelled, self.playerSession.activeArchive == request,
                      self.playerSession.isLatestArchiveSeek(serial) else { return }
                guard self.playerSession.state == .playing else { continue }
                switch await self.playerSession.performArchiveSeek(serial: serial) {
                case .landed:
                    KyroLifecycleJournal.record("livetv", "archive_seek_landing",
                                                "ok=1 delta_s=\(Int(enginePosition)) ms=\(LiveTVArchiveSeekPolicy.milliseconds(since: startedAt))")
                    return
                case .superseded: return
                case .refused: continue
                case .unconfirmed:
                    KyroLifecycleJournal.record("livetv", "archive_seek_landing", "ok=0 reason=unconfirmed")
                    return
                }
            }
            guard let self, self.playerSession.isLatestArchiveSeek(serial) else { return }
            self.playerSession.abandonArchiveSeek(serial)
            KyroLifecycleJournal.record("livetv", "archive_seek_landing", "ok=0 delta_s=\(Int(enginePosition))")
        }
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
