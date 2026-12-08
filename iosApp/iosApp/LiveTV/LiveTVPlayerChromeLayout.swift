import Foundation

/// Build 162: what the full-screen Live TV and Sports player offers, decided once from facts the
/// player already has. Views draw this; they do not make their own policy.
///
/// Live channels are live-only: Kyro keeps no local timeshift buffer, so live playback never shows
/// a draggable bar, rewind or skip controls. Pause holds the picture until the provider drops the
/// stream. Build 165: archive playback (catch-up, Start Over) is seekable and gets them, plus Return
/// to Live; the channel step gives way to the skips there.
struct LiveTVPlayerChromeLayout: Equatable, Sendable {
    enum Context: Equatable, Sendable {
        /// An ordinary Live TV channel.
        case liveTV
        /// A Sports Hub event. `streamCount` counts every stream offered for it.
        case sports(streamCount: Int)
    }

    enum BottomAction: String, Equatable, Sendable, CaseIterable {
        case channels
        case otherStreams
        case pictureInPicture
        case rotate
    }

    /// Build 165: actions on the bottom-left, before the trailing row.
    enum LeadingAction: String, Equatable, Sendable {
        /// The in-player programme strip (Live TV) or the game panel (Sports).
        case programmes
        case game
    }

    let showsChannelStep: Bool
    let showsTransport: Bool
    let showsSeek: Bool
    /// Build 165: 10-second skips; only where the source is seekable.
    let showsSkip: Bool
    /// Build 165: the LIVE control returns to the live stream.
    let showsReturnToLive: Bool
    let offersLiveRewind: Bool
    let bottomActions: [BottomAction]
    let leadingActions: [LeadingAction]

    init(context: Context, state: LiveTVPlaybackState, canStepChannels: Bool,
         supportsPictureInPicture: Bool, showsRotate: Bool,
         playback: LiveTVPlaybackPosition.Mode = .live, offersPanel: Bool = false,
         offersLiveRewind: Bool = false) {
        let isSports: Bool
        let hasOtherStreams: Bool
        switch context {
        case .liveTV:
            isSports = false
            hasOtherStreams = false
        case .sports(let streamCount):
            isSports = true
            hasOtherStreams = streamCount > 1
        }
        // Channel up/down would leave the event's stream list, so Sports switches only through
        // Other Streams.
        let isSeekable = playback != .live
        showsChannelStep = !isSports && canStepChannels && !isSeekable
        showsTransport = LiveTVTransportControl(state: state) != nil
        self.offersLiveRewind = !isSports && !isSeekable && showsTransport && offersLiveRewind
        showsSeek = isSeekable
        showsSkip = isSeekable && showsTransport
        showsReturnToLive = isSeekable
        leadingActions = offersPanel ? [isSports ? .game : .programmes] : []
        var actions: [BottomAction] = []
        if hasOtherStreams { actions.append(.otherStreams) }
        // The channel picker stays available in both contexts, as in Build 161.
        actions.append(.channels)
        if supportsPictureInPicture { actions.append(.pictureInPicture) }
        if showsRotate { actions.append(.rotate) }
        bottomActions = actions
    }

    /// Build 165: what the centre shows around the transport.
    var centre: LiveTVPlayerCentreControls {
        if showsSkip { return .skip }
        if offersLiveRewind { return .liveRewind }
        return showsChannelStep ? .channelStep : .transportOnly
    }
}

/// Build 165: what the full-screen centre shows around the transport.
enum LiveTVPlayerCentreControls: Equatable, Sendable {
    /// Live-only: channel down, Pause, channel up.
    case channelStep
    /// Archive: back 10 s, Pause, forward 10 s.
    case skip
    /// Provider rewind as a separate live entry. Forward is disabled at live.
    case liveRewind
    /// Transport only (Sports, or no lineup to step through).
    case transportOnly
}

/// A live-only entry plan. It produces an ordinary Build 14 programme request, never a
/// channel-wide timeline. No new seek path is installed after the transition.
struct LiveTVProgrammePlayerActions {
    let startOver: LiveTVProgrammeTimeline.Entry?
    let rewind: LiveTVArchiveRequest?

    init(timeline: LiveTVProgrammeTimeline, channelID: String, streamID: Int?, now: Date) {
        guard let current = timeline.current, current.isPlayable,
              current.start <= now, now < current.end, let streamID, streamID > 0 else {
            startOver = nil
            rewind = nil
            return
        }
        startOver = current
        // The provider is not known to archive the most recent minutes. Do not guess a
        // different programme or use a whole minute that begins before this one.
        let target = now.addingTimeInterval(-120)
        let request = LiveTVArchiveRequest(kind: .startOver, channelID: channelID, streamID: streamID,
                                           programmeID: current.id, programmeTitle: current.title,
                                           programmeStart: current.start, programmeEnd: current.end)
                         .shifted(toProgrammeOffset: target.timeIntervalSince(current.start))
        rewind = target >= current.start && request.requestStart >= current.start ? request : nil
    }
}

/// The transport control a Live TV player shows for the session's state. Pause only while there is
/// something to pause; play only when paused. Connecting and failed show none, so a failure never
/// looks like active playback. Shared by the full-screen player and both inline players.
enum LiveTVTransportControl: Equatable {
    case pause
    case resume

    init?(state: LiveTVPlaybackState) {
        switch state {
        case .playing, .buffering: self = .pause
        case .paused: self = .resume
        case .connecting, .failed, .stopped: return nil
        }
    }

    var symbol: String {
        switch self {
        case .pause: "pause.fill"
        case .resume: "play.fill"
        }
    }

    var accessibilityLabel: String {
        switch self {
        case .pause: "Pause live stream"
        case .resume: "Resume live stream"
        }
    }

    /// Build 165: archive playback is not a live stream.
    func accessibilityLabel(seekable: Bool) -> String {
        guard seekable else { return accessibilityLabel }
        return self == .pause ? "Pause" : "Play"
    }
}

#if os(iOS) || KYRO_LIVETV_HOST_TESTS
/// Build 162: channel up and down in the full-screen player. Steps through the playing channel's
/// own provider category in provider order and wraps at either end, so the viewer stays in the
/// lineup they chose from. Bounded work: one offset query, one count and a one-row page.
enum LiveTVChannelStepper {
    @MainActor
    static func adjacent(to channel: LiveTVChannel, step: Int,
                         source: any LiveTVChannelPageSource) async -> LiveTVChannel? {
        guard step != 0, let providerID = source.selectedProviderID,
              channel.id.hasPrefix(providerID.uuidString) else { return nil }
        async let offset = source.channelOffset(providerID: providerID, channelID: channel.id, query: "",
                                                category: channel.category, favoritesOnly: false)
        async let count = source.channelCount(providerID: providerID, query: "",
                                              category: channel.category, favoritesOnly: false)
        guard let index = await offset else { return nil }
        let total = await count
        guard total > 1, !Task.isCancelled else { return nil }
        let target = ((index + step) % total + total) % total
        let page = await source.channelPage(providerID: providerID, query: "", category: channel.category,
                                            favoritesOnly: false, offset: target, limit: 1)
        guard !Task.isCancelled, let next = page.first, next.id != channel.id else { return nil }
        return next
    }
}
#endif
