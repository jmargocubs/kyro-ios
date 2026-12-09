#if os(iOS)
import SwiftUI

/// Build 165: the full-screen Live TV and Sports player's controls.
///
/// Laid out like a broadcast guide rather than a generic video player: what is playing sits in the
/// bottom-left corner over a deep scrim (logo, channel, programme, its window and what is next),
/// the programme bar runs the full width under it, and the bottom row holds Programmes on the left
/// and quality, Channels and LIVE on the right. The centre carries only the transport. Everything
/// fades together; connecting, buffering and failures are drawn by the player outside this view.
///
/// Live-only playback shows the bar without a thumb and the channel step around Pause, because
/// nothing can be scrubbed. Archive playback (catch-up, Start Over) gets a draggable bar, 10-second
/// skips, time behind live and a LIVE control that returns to the live stream.
enum LiveTVPlayerChromeMetrics {
    static let button: CGFloat = 44
    static let step: CGFloat = 52
    static let transport: CGFloat = 76
    static let topScrim: CGFloat = 130
    static let bottomScrim: CGFloat = 300
    static let logo = CGSize(width: 92, height: 62)
}

/// A round player control: dark glass, a hairline rim, a white glyph.
struct LiveTVPlayerCircle: View {
    let symbol: String
    var diameter: CGFloat = LiveTVPlayerChromeMetrics.button
    var font: Font = .body.weight(.semibold)

    var body: some View {
        Image(systemName: symbol)
            .font(font)
            .foregroundStyle(.white)
            .frame(width: diameter, height: diameter)
            .background(Circle().fill(Color.black.opacity(0.32)))
            .background(.ultraThinMaterial, in: Circle())
            .overlay(Circle().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5))
            .environment(\.colorScheme, .dark)
            .contentShape(Circle())
    }
}

/// LIVE, in Live TV's reserved colour.
struct LiveTVPlayerLiveBadge: View {
    var body: some View {
        HStack(spacing: 4) {
            Circle().fill(.white).frame(width: 5, height: 5)
            Text("LIVE").font(.caption2.weight(.heavy)).tracking(0.6)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 7)
        .frame(height: 18)
        .background(LiveTVAccent.live, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Live")
    }
}

/// A labelled action along the bottom edge.
struct LiveTVPlayerActionPill: View {
    let title: String
    let symbol: String
    var identifier: String?
    var isCompact = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if isCompact {
                    LiveTVPlayerCircle(symbol: symbol)
                } else {
                    Label(title, systemImage: symbol)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .padding(.horizontal, 14)
                        .frame(height: LiveTVPlayerChromeMetrics.button)
                        .background(Capsule().fill(Color.black.opacity(0.32)))
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.16), lineWidth: 0.5))
                        .environment(\.colorScheme, .dark)
                        .contentShape(Capsule())
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityIdentifier(identifier ?? title)
    }
}

/// A plain text action on the scrim, like the reference's "︿ Programmes": no capsule, so the
/// bottom row reads as part of the broadcast graphic rather than a toolbar.
struct LiveTVPlayerTextAction: View {
    let title: String
    let symbol: String
    var identifier: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol).font(.subheadline.weight(.bold))
                Text(title).font(.headline)
            }
            .foregroundStyle(.white)
            .frame(minHeight: LiveTVPlayerChromeMetrics.button)
            .padding(.horizontal, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier ?? title)
    }
}

/// The LIVE control at the bottom right. At the live edge it is a status (red dot); behind live it
/// is a button that returns there.
struct LiveTVPlayerLiveControl: View {
    let isAtLive: Bool
    let onReturnToLive: () -> Void

    var body: some View {
        Button(action: onReturnToLive) {
            HStack(spacing: 7) {
                Circle()
                    .fill(isAtLive ? LiveTVAccent.live : Color.white.opacity(0.55))
                    .frame(width: 9, height: 9)
                Text("LIVE")
                    .font(.headline.weight(.bold))
                    .tracking(0.4)
                    .foregroundStyle(isAtLive ? .white : .white.opacity(0.85))
            }
            .padding(.horizontal, isAtLive ? 4 : 12)
            .frame(minHeight: LiveTVPlayerChromeMetrics.button)
            .background {
                if !isAtLive {
                    Capsule().fill(Color.white.opacity(0.14))
                        .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5))
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(isAtLive)
        .accessibilityLabel(isAtLive ? "Live" : "Return to Live")
        .accessibilityHint(isAtLive ? "" : "Leaves the archive and plays the channel live")
        .accessibilityIdentifier("liveTVPlayerLive")
    }
}

struct LiveTVFullScreenChrome<Leading: View, TopTrailing: View, Info: View, BottomLeading: View, BottomTrailing: View>: View {
    let isVisible: Bool
    let transport: LiveTVTransportControl?
    let centre: LiveTVPlayerCentreControls
    let onTransport: () -> Void
    let onStep: (Int) -> Void
    let onSkipPress: () -> Void
    let onSkip: (Double) -> Void
    @ViewBuilder let leading: () -> Leading
    @ViewBuilder let topTrailing: () -> TopTrailing
    /// The programme block and its bar.
    @ViewBuilder let info: () -> Info
    @ViewBuilder let bottomLeading: () -> BottomLeading
    @ViewBuilder let bottomTrailing: () -> BottomTrailing

    var body: some View {
        ZStack {
            scrims
            VStack(spacing: 0) {
                HStack(alignment: .center, spacing: 12) {
                    leading()
                    Spacer(minLength: 12)
                    HStack(spacing: 10) { topTrailing() }
                }
                Spacer(minLength: 8)
                centreControls
                Spacer(minLength: 8)
                info()
                HStack(spacing: 14) {
                    bottomLeading()
                    Spacer(minLength: 12)
                    HStack(spacing: 16) { bottomTrailing() }
                }
                .padding(.top, 10)
            }
            .padding(.horizontal, 24)
            .padding(.top, 10)
            .padding(.bottom, 8)
        }
        .opacity(isVisible ? 1 : 0)
        .allowsHitTesting(isVisible)
        .accessibilityHidden(!isVisible)
    }

    private var scrims: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.black.opacity(0.66), .black.opacity(0.22), .clear],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: LiveTVPlayerChromeMetrics.topScrim)
            Spacer(minLength: 0)
            // Deep enough that white programme text stays readable over a bright picture.
            LinearGradient(stops: [.init(color: .clear, location: 0),
                                   .init(color: .black.opacity(0.45), location: 0.35),
                                   .init(color: .black.opacity(0.86), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .frame(height: LiveTVPlayerChromeMetrics.bottomScrim)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private var centreControls: some View {
        HStack(spacing: 52) {
            switch centre {
            case .channelStep:
                sideButton("backward.end.fill", label: "Previous channel", id: "liveTVPlayerPreviousChannel") { onStep(-1) }
            case .skip:
                archiveSkipButton(back: true)
            case .transportOnly:
                EmptyView()
            }
            if let transport {
                Button(action: onTransport) {
                    Image(systemName: transport.symbol)
                        .font(.system(size: 34, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: LiveTVPlayerChromeMetrics.transport, height: LiveTVPlayerChromeMetrics.transport)
                        .background(Circle().fill(Color.black.opacity(0.42)))
                        .background(.ultraThinMaterial, in: Circle())
                        .environment(\.colorScheme, .dark)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(transport.accessibilityLabel(seekable: centre == .skip))
                .accessibilityHint(centre == .skip ? "" : "Temporary live-stream pause; the provider may not retain paused video.")
                .accessibilityIdentifier("liveTVPlayerTransport")
            }
            switch centre {
            case .channelStep:
                sideButton("forward.end.fill", label: "Next channel", id: "liveTVPlayerNextChannel") { onStep(1) }
            case .skip:
                archiveSkipButton(back: false)
            case .transportOnly:
                EmptyView()
            }
        }
    }

    private func archiveSkipButton(back: Bool) -> some View {
        LiveTVArchiveSkipButton(label: back ? "Back 10 seconds" : "Forward 10 seconds",
                                identifier: back ? "liveTVPlayerSkipBack" : "liveTVPlayerSkipForward",
                                origin: back ? .fullscreenBack : .fullscreenForward,
                                hitSize: LiveTVPlayerChromeMetrics.step,
                                onPress: onSkipPress,
                                action: { onSkip(back ? -10 : 10) }) {
            Image(systemName: back ? "gobackward.10" : "goforward.10")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.45), radius: 6)
        }
    }

    /// Bare glyphs beside the transport, as in the reference: no glass, so the centre stays light.
    private func sideButton(_ symbol: String, label: String, id: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.45), radius: 6)
                .frame(width: LiveTVPlayerChromeMetrics.step, height: LiveTVPlayerChromeMetrics.step)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}

// MARK: Programme block

/// The bottom-left programme block and the full-width bar under it (Reference A).
struct LiveTVPlayerProgrammeBlock: View {
    struct Content: Equatable {
        /// Small, secondary line above the title: the channel (or, for Sports, the stream).
        let kicker: String
        let title: String
        /// A short tag after the title: "CATCH-UP", "START OVER".
        let tag: String?
        /// "1:00 – 2:00 PM", or nil when the guide has no listing.
        let window: String?
        let upNext: String?
        /// Right-aligned on the time row: "45:04 / 1:00:00" or "35:04 behind live".
        let clock: String?
        let position: LiveTVPlaybackPosition?
    }

    let channel: LiveTVChannel?
    let content: Content
    /// Draws a scoreboard in place of the logo and title (Sports).
    var scoreboard: AnyView? = nil
    /// Called with a programme offset when the viewer releases the bar; nil when not seekable.
    let onScrub: ((TimeInterval) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .bottom, spacing: 16) {
                if let scoreboard {
                    scoreboard
                } else if let channel {
                    LiveTVChannelLogo(channel: channel, size: LiveTVPlayerChromeMetrics.logo, placeholderStyle: .clear)
                        .padding(10)
                        .frame(width: LiveTVPlayerChromeMetrics.logo.width + 20, height: LiveTVPlayerChromeMetrics.logo.height + 20)
                        .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(content.kicker)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.62))
                        .lineLimit(1)
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(content.title)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        if let tag = content.tag {
                            Text(tag)
                                .font(.caption2.weight(.heavy))
                                .tracking(0.6)
                                .foregroundStyle(.white)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(LiveTVAccent.primary, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                                .fixedSize()
                        }
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 14) {
                        if let window = content.window {
                            Text(window)
                                .font(.body.weight(.medium))
                                .monospacedDigit()
                                .foregroundStyle(.white.opacity(0.92))
                                .fixedSize()
                        }
                        if let upNext = content.upNext {
                            HStack(spacing: 6) {
                                Text("Up next").foregroundStyle(.white.opacity(0.55))
                                Text(upNext).foregroundStyle(.white.opacity(0.82))
                            }
                            .font(.body.weight(.medium))
                            .lineLimit(1)
                        }
                        Spacer(minLength: 8)
                        if let clock = content.clock {
                            Text(clock)
                                .font(.body.weight(.semibold))
                                .monospacedDigit()
                                .foregroundStyle(.white)
                                .fixedSize()
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
            if let position = content.position {
                LiveTVProgrammeProgressBar(position: position, onScrub: onScrub)
            }
        }
    }
}

/// The programme bar. Live: the broadcast's progress, no thumb (nothing to drag). Archive: the
/// viewer's position with a draggable thumb; Start Over also shades how far the broadcast has got.
struct LiveTVProgrammeProgressBar: View {
    let position: LiveTVPlaybackPosition
    let onScrub: ((TimeInterval) -> Void)?
    @State private var dragProgress: Double?

    private var isScrubbable: Bool { position.isSeekable && onScrub != nil }

    var body: some View {
        GeometryReader { proxy in
            let width = max(1, proxy.size.width)
            let shown = dragProgress ?? position.progress
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.22)).frame(height: 5)
                if position.mode == .startOver {
                    Capsule().fill(Color.white.opacity(0.34))
                        .frame(width: max(5, width * position.reachableProgress), height: 5)
                }
                Capsule().fill(LiveTVAccent.live)
                    .frame(width: max(5, width * shown), height: 5)
                if isScrubbable {
                    Circle().fill(.white)
                        .frame(width: dragProgress == nil ? 18 : 24, height: dragProgress == nil ? 18 : 24)
                        .shadow(color: .black.opacity(0.35), radius: 3)
                        .offset(x: width * shown - (dragProgress == nil ? 9 : 12))
                }
            }
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let limit = position.programmeDuration > 0
                        ? position.clampedTarget(.infinity) / position.programmeDuration : 1
                    dragProgress = min(max(0, value.location.x / width), limit)
                }
                .onEnded { _ in
                    if let dragProgress { onScrub?(dragProgress * position.programmeDuration) }
                    dragProgress = nil
                }, including: isScrubbable ? .all : .subviews)
        }
        .frame(height: 26)
        .animation(.easeOut(duration: 0.12), value: dragProgress == nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(position.isSeekable ? "Playback position" : "Programme progress")
        .accessibilityValue("\(LiveTVNowPlayingInfo.clock(position.programmeOffset)) of \(LiveTVNowPlayingInfo.clock(position.programmeDuration))")
        .modifier(LiveTVScrubAdjustable(position: position, onScrub: isScrubbable ? onScrub : nil))
    }
}

/// VoiceOver: swipe up or down to move 30 seconds when the bar can be scrubbed.
private struct LiveTVScrubAdjustable: ViewModifier {
    let position: LiveTVPlaybackPosition
    let onScrub: ((TimeInterval) -> Void)?

    func body(content: Content) -> some View {
        if let onScrub {
            content.accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: onScrub(position.skipTarget(by: 30))
                case .decrement: onScrub(position.skipTarget(by: -30))
                @unknown default: break
                }
            }
        } else {
            content
        }
    }
}
#endif
