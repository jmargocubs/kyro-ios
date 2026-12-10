#if os(iOS)
import Observation
import SwiftUI

/// Build 166: the playing channel's quality versions for the compact selector. Looked up once
/// per channel from the local catalog (no provider request) and kept while it plays.
@MainActor
@Observable
final class LiveTVQualityMenuModel {
    private(set) var channelID: String?
    private(set) var variants: [LiveTVQualityVariant] = []
    @ObservationIgnored private var task: Task<Void, Never>?

    func load(_ channel: LiveTVChannel, service: LiveTVService) {
        guard channelID != channel.id else { return }
        task?.cancel()
        channelID = channel.id
        // Keep the previous list while a version switch looks up the same group again, so the
        // label does not flicker; drop it when the channel is unrelated.
        if !variants.contains(where: { $0.channel.id == channel.id }) { variants = [] }
        task = Task { [weak self] in
            let variants = await service.qualityVariants(for: channel)
            guard let self, !Task.isCancelled, self.channelID == channel.id else { return }
            self.variants = variants
        }
    }

    func cancel() {
        task?.cancel()
        task = nil
    }
}

/// The quality control on the player: the playing version's label ("FHD") with a chevron. It
/// opens a compact popover anchored to itself, never a sheet, and it is separate from the
/// audio, subtitle and picture settings control.
struct LiveTVQualityMenuButton: View {
    enum Style {
        /// The portrait player's corner: a small glass capsule.
        case inline
        /// The full-screen player's bottom row: text with a chevron, like the reference.
        case fullScreen
    }

    let service: LiveTVService
    let channel: LiveTVChannel
    /// What the engine measured in the picture ("FHD"), used only when the provider's name has no
    /// quality tag and there is no other version, and shown in the popover as "detected".
    let detectedLabel: String?
    var style: Style = .inline
    let onPresentationChanged: (Bool) -> Void
    /// The version now playing, so a surface holding its own channel copy can follow.
    var onSwitched: (LiveTVChannel) -> Void = { _ in }
    @State private var model = LiveTVQualityMenuModel()
    @State private var isPresented = false

    private var current: LiveTVQualityVariant? { model.variants.first { $0.channel.id == channel.id } }

    /// The provider's tag when there is one or a choice exists; otherwise the detected quality.
    private var label: String? {
        if let current, current.name.isTagged || model.variants.count > 1 { return current.label }
        return detectedLabel
    }

    var body: some View {
        let visibleVariants = model.variants.filter { $0.channel.id == channel.id || service.isChannelVisible($0.channel) }
        ZStack {
            if let label {
                Button {
                    isPresented = true
                } label: {
                    chip(label)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Quality, \(label)")
                .accessibilityHint(visibleVariants.count > 1 ? "Choose another version of this channel" : "Shows this channel's quality and replay")
                .accessibilityIdentifier("liveTVQualityButton")
                .popover(isPresented: $isPresented, attachmentAnchor: .rect(.bounds),
                         arrowEdge: style == .fullScreen ? .bottom : .top) {
                    LiveTVQualityPopover(service: service, variants: visibleVariants.isEmpty && current == nil
                                            ? [LiveTVQualityVariant(channel: channel, name: .parse(channel.name),
                                                                    archive: nil, isArchiveKnown: false)]
                                            : visibleVariants,
                                         playingChannelID: channel.id, detectedLabel: detectedLabel) { variant in
                        isPresented = false
                        if service.isChannelVisible(variant.channel), service.switchQuality(to: variant) { onSwitched(variant.channel) }
                    }
                }
            }
        }
        .task(id: channel.id) { model.load(channel, service: service) }
        .onChange(of: isPresented) { _, shown in onPresentationChanged(shown) }
        .onDisappear { model.cancel() }
    }

    @ViewBuilder
    private func chip(_ label: String) -> some View {
        let content = HStack(spacing: 5) {
            Text(label)
                .font(style == .fullScreen ? .headline.weight(.bold) : .footnote.weight(.bold))
                .lineLimit(1)
            Image(systemName: "chevron.up")
                .font(.caption2.weight(.bold))
                .rotationEffect(.degrees(isPresented ? 180 : 0))
                .accessibilityHidden(true)
        }
        .foregroundStyle(.white)
        switch style {
        case .inline:
            content
                .padding(.horizontal, 10)
                .frame(height: LiveTVInlineChromeMetrics.cornerButton)
                .background(.ultraThinMaterial, in: Capsule())
                .environment(\.colorScheme, .dark)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        case .fullScreen:
            content
                .padding(.horizontal, 8)
                .frame(minWidth: 44, minHeight: LiveTVPlayerChromeMetrics.button)
                .contentShape(Rectangle())
        }
    }
}

/// The popover itself (references IMG_8880 and IMG_8883): a small dark surface titled Quality,
/// one row per version with a checkmark on the playing one and its replay below the name. While
/// an archived programme plays, a version that cannot play it says why and cannot be chosen.
private struct LiveTVQualityPopover: View {
    let service: LiveTVService
    let variants: [LiveTVQualityVariant]
    let playingChannelID: String
    let detectedLabel: String?
    let onSelect: (LiveTVQualityVariant) -> Void

    var body: some View {
        let archive = service.playerSession.activeArchive
        let now = Date()
        VStack(alignment: .leading, spacing: 0) {
            Text("Quality")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.6))
                .padding(.horizontal, 16)
                .padding(.top, 14)
                .padding(.bottom, 6)
                .accessibilityAddTraits(.isHeader)
            ForEach(variants) { variant in
                let choice = LiveTVQualityVariants.choice(
                    for: variant, playingChannelID: playingChannelID, archive: archive,
                    panelZoneKnown: service.archive.panelZone(for: variant.channel) != nil, now: now)
                row(variant, choice: choice)
            }
            if let footnote {
                Text(footnote)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.5))
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 16)
                    .padding(.top, 4)
            }
            Color.clear.frame(height: 10)
        }
        .frame(width: 264, alignment: .leading)
        .environment(\.colorScheme, .dark)
        .presentationCompactAdaptation(.popover)
        .presentationBackground(Color(white: 0.13))
        .accessibilityIdentifier("liveTVQualityPopover")
    }

    /// Says what the rows are: separate provider channels, and what the engine measured.
    private var footnote: String? {
        let versions = variants.count > 1 ? "Each version is a separate provider channel." : nil
        let detected = detectedLabel.map { "Stream detected as \($0)." }
        let parts = [versions, detected].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " ")
    }

    private func row(_ variant: LiveTVQualityVariant, choice: LiveTVQualityVariants.Choice) -> some View {
        let isCurrent = choice == .current
        let unavailable: String? = if case .unavailableForArchive(let reason) = choice { reason } else { nil }
        return Button {
            onSelect(variant)
        } label: {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Image(systemName: "checkmark")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(LiveTVAccent.primaryText)
                    .opacity(isCurrent ? 1 : 0)
                    .frame(width: 20)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(variant.label)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                    Text(unavailable ?? variant.replayText)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                    if service.playerSession.activeArchive == nil, let note = variant.reliability.note {
                        Text(note)
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .opacity(unavailable == nil ? 1 : 0.45)
        }
        .buttonStyle(.plain)
        .disabled(unavailable != nil)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
        .accessibilityIdentifier("liveTVQualityOption.\(variant.label)")
    }
}
#endif
