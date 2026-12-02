#if os(iOS)
import SwiftUI

/// Build 165: the full-screen Sports player's scoreboard, in the programme block's logo slot.
/// Away on the left and home on the right, as the Sports Hub draws them. Tennis and games without
/// a score show the logos (or flags) only; a score is never made up.
struct KyroSportsPlayerScoreboard: View {
    let game: KyroSportsGame

    private var showsScore: Bool { game.hasScore && !game.isTennis }

    var body: some View {
        HStack(spacing: 12) {
            side(game.away)
            if showsScore {
                Text("–").font(.title2.weight(.semibold)).foregroundStyle(.white.opacity(0.5))
            } else {
                Text("vs").font(.subheadline.weight(.semibold)).foregroundStyle(.white.opacity(0.55))
            }
            side(game.home, trailing: true)
        }
        .padding(.horizontal, 14)
        .frame(height: LiveTVPlayerChromeMetrics.logo.height + 20)
        .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.10), lineWidth: 0.5))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityIdentifier("kyroSportsPlayerScoreboard")
    }

    private func side(_ side: KyroGameTeam, trailing: Bool = false) -> some View {
        HStack(spacing: 10) {
            if trailing, showsScore { score(side) }
            VStack(spacing: 4) {
                KyroSportsTeamLogo(team: side.team, size: 34)
                Text(side.team.abbreviation)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white.opacity(0.8))
                    .lineLimit(1)
            }
            .frame(minWidth: 44)
            if !trailing, showsScore { score(side) }
        }
    }

    private func score(_ side: KyroGameTeam) -> some View {
        Text(side.score.map(String.init) ?? "–")
            .font(.system(size: 30, weight: .bold))
            .monospacedDigit()
            .foregroundStyle(game.status.isFinal && side.isWinner == false ? .white.opacity(0.6) : .white)
    }

    private var accessibilityText: String {
        guard showsScore else { return game.inlineMatchupTitle }
        return "\(game.away.team.fullName) \(game.away.score.map(String.init) ?? "no score"), \(game.home.team.fullName) \(game.home.score.map(String.init) ?? "no score")"
    }
}

extension KyroSportsGame {
    var isTennis: Bool { league == .atp || league == .wta }
}

/// Build 165: the Sports player's panel over the playing picture: the status, the line score where
/// the provider sends periods, where it is played and on what, and the event's other streams. The
/// stream keeps playing; nothing here polls (the hub's refresh keeps the game current).
struct KyroSportsPlayerGamePanel: View {
    let game: KyroSportsGame
    let channelName: String
    let hasOtherStreams: Bool
    let onOtherStreams: () -> Void
    let onChannels: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 16) {
                Button(action: onClose) {
                    Image(systemName: "chevron.down")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(.white)
                        .frame(width: 36, height: 36)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Hide game")
                .accessibilityIdentifier("kyroSportsPlayerGameClose")
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        if game.status.isLive { LiveTVPlayerLiveBadge() }
                        Text(game.statusLine)
                            .font(.headline)
                            .foregroundStyle(.white)
                    }
                    Text([game.league.shortName, game.venue, game.broadcast].compactMap { $0 }.joined(separator: " · "))
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.65))
                        .lineLimit(1)
                }
                Spacer(minLength: 12)
                if hasOtherStreams {
                    LiveTVPlayerActionPill(title: "Other Streams", symbol: "sportscourt",
                                           identifier: "kyroSportsPlayerGameOtherStreams", action: onOtherStreams)
                }
                LiveTVPlayerActionPill(title: "Channels", symbol: "square.grid.2x2",
                                       identifier: "kyroSportsPlayerGameChannels", isCompact: true, action: onChannels)
            }
            HStack(alignment: .top, spacing: 18) {
                KyroSportsPlayerScoreboard(game: game)
                if !game.periods.isEmpty, !game.isTennis {
                    lineScore
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(game.inlineMatchupTitle)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.white)
                        Text("Watching on \(channelName)")
                            .font(.subheadline)
                            .foregroundStyle(.white.opacity(0.65))
                    }
                    .frame(maxHeight: .infinity, alignment: .center)
                }
                Spacer(minLength: 0)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 14)
        .background {
            LinearGradient(stops: [.init(color: .black.opacity(0), location: 0),
                                   .init(color: .black.opacity(0.8), location: 0.22),
                                   .init(color: .black.opacity(0.94), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
        }
        .accessibilityIdentifier("kyroSportsPlayerGamePanel")
    }

    /// Periods across, away over home, with the total at the end. Scrolls when a game runs long.
    private var lineScore: some View {
        ScrollView(.horizontal) {
            Grid(alignment: .center, horizontalSpacing: 14, verticalSpacing: 6) {
                GridRow {
                    Text("").gridColumnAlignment(.leading)
                    ForEach(game.periods) { Text($0.label) }
                    Text("T").fontWeight(.bold)
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.white.opacity(0.55))
                row(game.away, scores: game.periods.map(\.awayScore))
                row(game.home, scores: game.periods.map(\.homeScore))
            }
            .monospacedDigit()
        }
        .scrollIndicators(.hidden)
        .accessibilityLabel("Line score")
    }

    private func row(_ side: KyroGameTeam, scores: [Int?]) -> some View {
        GridRow {
            Text(side.team.abbreviation).font(.subheadline.weight(.bold)).foregroundStyle(.white)
            ForEach(Array(scores.enumerated()), id: \.offset) { _, score in
                Text(score.map(String.init) ?? "–").font(.subheadline).foregroundStyle(.white.opacity(0.85))
            }
            Text(side.score.map(String.init) ?? "–").font(.subheadline.weight(.bold)).foregroundStyle(.white)
        }
    }
}
#endif
