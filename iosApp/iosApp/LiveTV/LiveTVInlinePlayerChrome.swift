import SwiftUI
#if os(iOS) || KYRO_ARCHIVE_INPUT_HOST_TESTS
import os

/// The presentation-to-command boundary, deliberately synchronous and independent of a seek.
enum LiveTVArchiveSkipInput {
    enum Origin: String { case portraitBack, portraitForward, fullscreenBack, fullscreenForward }

    private static let trace = OSSignposter(subsystem: "com.kyro.app", category: "ArchiveSkipInput")

    static func pressed(_ origin: Origin) {
        if trace.isEnabled { trace.emitEvent("Native button pressed", "\(origin.rawValue, privacy: .public)") }
        KyroLifecycleJournal.record("livetv", "archive_skip_pressed", origin.rawValue)
    }

    static func activate(_ origin: Origin, acknowledge: () -> Void, dispatch: () -> Void) {
        if trace.isEnabled {
            let id = trace.makeSignpostID()
            trace.emitEvent("Button activated", id: id, "\(origin.rawValue, privacy: .public)")
            acknowledge()
            trace.emitEvent("Visual acknowledgement requested", id: id)
            trace.emitEvent("Seek dispatch", id: id)
            dispatch()
        } else {
            acknowledge()
            dispatch()
        }
        // One export line per activation. These are UI requests, not rendered frames
        // or accepted seeks; use the adjacent seek_request/landing events for those.
        KyroLifecycleJournal.record("livetv", "archive_skip_activated", "\(origin.rawValue) ack_requested=1 dispatch_called=1")
    }
}
#endif

/// Sizes shared by the two inline players (the iPhone watch screen and Sports Hub), so their
/// controls match: small glass circles at the corners and one transport control in the middle,
/// with nothing written over the picture.
enum LiveTVInlineChromeMetrics {
    static let cornerButton: CGFloat = 34
    static let transportButton: CGFloat = 46
    static let edgeInset: CGFloat = 8
    static let pillHeight: CGFloat = 32
}

/// Moves the stream between an inline player and the full-screen player without the cover's
/// slide. Entering and leaving full screen rotates the screen; a cover that also slides while the
/// screen turns shows the player sideways and the screen underneath in the wrong orientation.
/// With the slide off, the cover swaps in one frame and the rotation is the only motion.
enum LiveTVCoverTransition {
    static func immediate(_ change: () -> Void) {
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction, change)
    }
}

#if os(iOS)
/// Native button: the glyph animates, not the target; activation never waits for the animation.
struct LiveTVArchiveSkipButton<Glyph: View>: View {
    let label: String
    let identifier: String
    let origin: LiveTVArchiveSkipInput.Origin
    let hitSize: CGFloat
    let onPress: () -> Void
    let action: () -> Void
    @ViewBuilder let glyph: () -> Glyph
    @State private var acknowledgement: UInt = 0
    @State private var showingAcknowledgement = false

    var body: some View {
        Button {
            LiveTVArchiveSkipInput.activate(origin, acknowledge: {
                showingAcknowledgement = true
                acknowledgement &+= 1
            }, dispatch: action)
        } label: {
            glyph()
        }
        .buttonStyle(LiveTVArchiveSkipPressStyle(hitSize: hitSize, highlighted: showingAcknowledgement, onPress: {
            onPress()
            LiveTVArchiveSkipInput.pressed(origin)
        }))
        .task(id: acknowledgement) {
            guard showingAcknowledgement else { return }
            do { try await Task.sleep(for: .milliseconds(240)) } catch { return }
            if !Task.isCancelled { showingAcknowledgement = false }
        }
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier)
    }
}

private struct LiveTVArchiveSkipPressStyle: ButtonStyle {
    let hitSize: CGFloat
    let highlighted: Bool
    let onPress: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.93 : 1)
            .frame(width: hitSize, height: hitSize)
            .background {
                Circle()
                    .fill(.black.opacity(0.55))
                    .overlay { Circle().strokeBorder(.white, lineWidth: 2) }
                    .opacity(configuration.isPressed || highlighted ? 1 : 0)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
            .onChange(of: configuration.isPressed) { _, pressed in
                if pressed { onPress() }
            }
    }
}

/// A small glass circle for a corner of an inline player.
struct LiveTVInlineIconButton: View {
    let symbol: String
    let label: String
    var identifier: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.footnote.weight(.bold))
                .frame(width: LiveTVInlineChromeMetrics.cornerButton, height: LiveTVInlineChromeMetrics.cornerButton)
                .background(.ultraThinMaterial, in: Circle())
                .environment(\.colorScheme, .dark)
                // The visible circle is 34 points; the hit area meets the 44-point minimum.
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .accessibilityLabel(label)
        .accessibilityIdentifier(identifier ?? label)
    }
}

/// The inline players' corner and centre controls over the video. The caller supplies its own
/// leading and trailing buttons; the transport control and gradient scrims are common.
struct LiveTVInlineControlsOverlay<Leading: View, Trailing: View>: View {
    let transport: LiveTVTransportControl?
    let onTransport: () -> Void
    @ViewBuilder let leading: () -> Leading
    @ViewBuilder let trailing: () -> Trailing

    var body: some View {
        ZStack {
            // A light scrim at the top only, so the corner buttons read on bright pictures.
            LinearGradient(colors: [.black.opacity(0.45), .clear], startPoint: .top, endPoint: .center)
                .allowsHitTesting(false)
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    leading()
                    Spacer(minLength: 0)
                    trailing()
                }
                .padding(.horizontal, LiveTVInlineChromeMetrics.edgeInset - 5)
                .padding(.top, LiveTVInlineChromeMetrics.edgeInset - 5)
                Spacer(minLength: 0)
            }
            if let transport {
                Button(action: onTransport) {
                    Image(systemName: transport.symbol)
                        .font(.title3.weight(.bold))
                        .frame(width: LiveTVInlineChromeMetrics.transportButton,
                               height: LiveTVInlineChromeMetrics.transportButton)
                        .background(.ultraThinMaterial, in: Circle())
                        .environment(\.colorScheme, .dark)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
                .accessibilityLabel(transport.accessibilityLabel)
                .accessibilityHint("Temporary live-stream pause; the provider may not retain paused video.")
            }
        }
    }
}

/// First-connection and failure status for an inline player, in one compact glass panel.
///
/// Build 14 (owner decision): nothing is drawn while playback buffers, seeks or reconnects. The
/// video and the normal transport controls stay clean; the session's diagnostics keep the detail.
struct LiveTVInlineStatusOverlay<Actions: View>: View {
    let state: LiveTVPlaybackState
    let errorMessage: String?
    @ViewBuilder let failureActions: () -> Actions

    var body: some View {
        switch LiveTVSurfaceStatus(state: state) {
        case .initialConnection:
            panel { ProgressView("Connecting…").tint(.white).font(.footnote) }
        case .failure:
            panel {
                VStack(spacing: 8) {
                    Text(errorMessage ?? LiveTVPlaybackFailure.unknown.message)
                        .font(.footnote).multilineTextAlignment(.center).lineLimit(3)
                    HStack(spacing: 8) { failureActions() }
                        .controlSize(.small)
                }
            }
        case .none:
            EmptyView()
        }
    }

    private func panel<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .foregroundStyle(.white)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .environment(\.colorScheme, .dark)
            // Keep transient status clear of the centered play/pause affordance. The 44pt top
            // inset also leaves the corner controls' hit targets unobscured.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.top, 44)
            .padding(.horizontal, 24)
    }
}

/// A compact capsule action for the information area below an inline player.
struct LiveTVInlinePillButton: View {
    let title: String
    let symbol: String
    var tint: Color = Color.siloOnSurface
    var identifier: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label {
                Text(title).lineLimit(1)
            } icon: {
                Image(systemName: symbol).foregroundStyle(tint)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.siloOnSurface)
            .padding(.horizontal, 12)
            .frame(height: LiveTVInlineChromeMetrics.pillHeight)
            .background(LiveTVSurface.row, in: Capsule())
            .overlay { Capsule().strokeBorder(Color.white.opacity(0.08), lineWidth: 1) }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier ?? title)
    }
}
#endif
