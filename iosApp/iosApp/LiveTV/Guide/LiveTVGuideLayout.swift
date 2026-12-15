import CoreGraphics
import Foundation

enum LiveTVGuideChannelGeometry {
    /// Reserve at least 69% of a phone or split pane for the schedule. The row
    /// grows vertically when the name wraps; don't buy space by clipping text.
    static func columnWidth(viewport: CGFloat) -> CGFloat {
        let width = viewport > 0 && viewport.isFinite ? viewport : 390
        return min(168, floor(width * 0.31))
    }

    static let horizontalInset: CGFloat = 8
    static let verticalInset: CGFloat = 6
    static let statusHeight: CGFloat = 19
    static let spacing: CGFloat = 2

    static func rowHeight(nameHeight: CGFloat, minimum: CGFloat) -> CGFloat {
        max(minimum, ceil(nameHeight) + 2 * verticalInset + statusHeight + spacing + 4)
    }

    static func revealOffset<Row>(for index: Int, in rows: [Row], contextRows: Int,
                                  height: (Row) -> CGFloat) -> CGFloat {
        rows.prefix(max(0, index - max(0, contextRows))).reduce(0) { $0 + height($1) }
    }
}

/// Snapshot the row's provider/category when the menu opens. A confirmation
/// must not hide the same-named category on a different, newly selected provider.
struct LiveTVGuideCategoryHideRequest: Equatable, Sendable {
    let providerID: UUID
    let category: String

    init?(channel: LiveTVChannel, selectedProviderID: UUID?) {
        guard let providerID = selectedProviderID,
              channel.id.hasPrefix(providerID.uuidString + ":"),
              !channel.category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        self.providerID = providerID
        category = channel.category
    }

    func canApply(selectedProviderID: UUID?, visibleCategories: [String]) -> Bool {
        providerID == selectedProviderID && visibleCategories.contains(category)
    }
}

/// The guide's bounded time window and the mapping from instants to horizontal positions.
///
/// Positions come from absolute time, so a programme keeps its real width across a
/// daylight-saving change. Ticks are aligned to local half hours, including zones with 30- and
/// 45-minute offsets.
struct LiveTVGuideTimeline: Equatable, Sendable {
    struct Tick: Identifiable, Equatable, Sendable {
        let date: Date
        /// True on the local hour, for a stronger label.
        let isHour: Bool
        var id: TimeInterval { date.timeIntervalSince1970 }
    }

    struct Day: Identifiable, Equatable, Sendable {
        let date: Date
        var times: [Date]
        var id: Date { date }
    }

    static let slot: TimeInterval = 30 * 60

    let start: Date
    let end: Date
    let pointsPerMinute: CGFloat
    let timeZone: TimeZone

    init(now: Date, timeZone: TimeZone, lookBack: TimeInterval = 60 * 60, lookAhead: TimeInterval = 12 * 60 * 60,
         pointsPerMinute: CGFloat = 4) {
        let start = Self.halfHourFloor(now.addingTimeInterval(-lookBack), in: timeZone)
        let slots = ((now.addingTimeInterval(lookAhead).timeIntervalSince(start)) / Self.slot).rounded(.up)
        self.start = start
        end = start.addingTimeInterval(max(1, slots) * Self.slot)
        self.pointsPerMinute = pointsPerMinute
        self.timeZone = timeZone
    }

    var interval: DateInterval { DateInterval(start: start, end: end) }
    var width: CGFloat { x(for: end) }

    /// Horizontal position of `date`, clamped to the window.
    func x(for date: Date) -> CGFloat {
        let minutes = min(max(date.timeIntervalSince(start), 0), end.timeIntervalSince(start)) / 60
        return CGFloat(minutes) * pointsPerMinute
    }

    var ticks: [Tick] {
        stride(from: start.timeIntervalSince1970, to: end.timeIntervalSince1970, by: Self.slot).map { seconds in
            let date = Date(timeIntervalSince1970: seconds)
            let local = Int(seconds) + timeZone.secondsFromGMT(for: date)
            return Tick(date: date, isHour: local % 3_600 == 0)
        }
    }

    /// True once the window no longer leaves room ahead of `now`, so the guide should re-anchor.
    func needsRebuild(at now: Date) -> Bool {
        now < start || end.timeIntervalSince(now) < 3 * 60 * 60
    }

    /// The scroll offset that shows `now` with `history` of the past before it.
    func scrollOffset(showing now: Date, history: TimeInterval = 30 * 60) -> CGFloat {
        max(0, x(for: now) - CGFloat(history / 60) * pointsPerMinute)
    }

    private var localCalendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        return calendar
    }

    /// Local day at the leading edge of the visible programme grid, even when
    /// the loaded window crosses midnight or the clocks change.
    func day(atOffset offset: CGFloat) -> Date {
        let points = offset.isFinite ? min(max(0, offset), max(0, width - pointsPerMinute / 60)) : 0
        return localCalendar.startOfDay(for: start.addingTimeInterval(TimeInterval(points / pointsPerMinute * 60)))
    }

    /// Jump destinations only within this already-loaded timeline. Use actual
    /// tick instants so spring gaps aren't offered and fall repeats are distinct.
    var jumpDays: [Day] {
        let calendar = localCalendar
        var days: [Day] = []
        for tick in ticks {
            let day = calendar.startOfDay(for: tick.date)
            if days.last?.date != day {
                days.append(Day(date: day, times: [tick.date]))
            } else if tick.isHour {
                days[days.count - 1].times.append(tick.date)
            }
        }
        return days
    }

    static func halfHourFloor(_ date: Date, in timeZone: TimeZone) -> Date {
        let offset = TimeInterval(timeZone.secondsFromGMT(for: date))
        let local = date.timeIntervalSince1970 + offset
        let floored = (local / slot).rounded(.down) * slot
        return Date(timeIntervalSince1970: floored - offset)
    }
}

/// The slice of the timeline a row needs to build, quantized to whole hours of scroll offset so
/// that scrolling changes it rarely and a row builds only the programmes near the screen instead
/// of everything in the 13-hour window.
///
/// `edge` is the span the viewport's leading edge can cross while the quantized offset is
/// unchanged; only programmes overlapping it can straddle that edge and need their title pinned.
struct LiveTVGuideVisibleSpan: Equatable, Sendable {
    /// Timeline x positions to build, one hour behind and one hour past the viewport.
    let render: ClosedRange<CGFloat>
    /// Timeline x positions the leading edge can reach before the span next changes.
    let edge: ClosedRange<CGFloat>

    /// - Parameters:
    ///   - offsetX: how far the grid is scrolled, which is also the timeline x at the leading edge.
    ///   - viewportWidth: the scroll view's width.
    ///   - bucketWidth: the quantization step, one hour of timeline.
    init(offsetX: CGFloat, viewportWidth: CGFloat, bucketWidth: CGFloat) {
        let bucket = max(0, (max(offsetX, 0) / bucketWidth).rounded(.down))
        let lower = bucket * bucketWidth
        render = max(0, lower - bucketWidth) ... lower + 2 * bucketWidth + max(viewportWidth, 0)
        edge = lower ... lower + bucketWidth
    }

    func renders(_ cell: LiveTVGuideCell) -> Bool {
        cell.x <= render.upperBound && cell.x + cell.width >= render.lowerBound
    }

    func pinsTitle(of cell: LiveTVGuideCell) -> Bool {
        cell.x <= edge.upperBound && cell.x + cell.width >= edge.lowerBound
    }
}

enum LiveTVGuideProgramState: Equatable, Sendable {
    case past
    case current
    case upcoming

    init(_ program: EPGProgram, at now: Date) {
        if program.end <= now { self = .past }
        else if program.start <= now { self = .current }
        else { self = .upcoming }
    }
}

/// Schedule progress, not player progress. Only measured for a valid airing slot.
struct LiveTVGuideAiringProgress: Equatable, Sendable {
    let fraction: Double
    let remainingMinutes: Int

    init?(_ program: EPGProgram, at now: Date) {
        let duration = program.end.timeIntervalSince(program.start)
        let elapsed = now.timeIntervalSince(program.start)
        let remaining = program.end.timeIntervalSince(now)
        guard duration.isFinite, duration > 0, elapsed >= 0, elapsed < duration,
              remaining.isFinite, remaining > 0,
              let minutes = Int(exactly: (remaining / 60).rounded(.up)) else { return nil }
        fraction = min(1, max(0, elapsed / duration))
        remainingMinutes = minutes
    }
}

/// Pick the provider's distinct information without inventing missing text or
/// collapsing meaningful paragraph breaks in the description.
struct LiveTVGuideProgramCopy: Equatable, Sendable {
    let subtitle: String?
    let summary: String?
    let tags: [String]

    init(_ program: EPGProgram) {
        func trimmed(_ value: String?) -> String? {
            guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !value.isEmpty else { return nil }
            return value
        }
        func identity(_ value: String) -> String {
            value.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
        }
        var used = Set([identity(program.title)])
        subtitle = trimmed(program.subtitle).flatMap { used.insert(identity($0)).inserted ? $0 : nil }
        summary = trimmed(program.summary).flatMap { used.insert(identity($0)).inserted ? $0 : nil }
        var seenTags: Set<String> = []
        tags = [program.episode, program.category].compactMap(trimmed).filter {
            seenTags.insert(identity($0)).inserted
        }
    }
}

/// What a tap on a programme does. Only the airing programme tunes; anything else shows details.
enum LiveTVGuideAction: Equatable, Sendable {
    case tune
    case showDetails

    init(_ program: EPGProgram, at now: Date) {
        self = LiveTVGuideProgramState(program, at: now) == .current ? .tune : .showDetails
    }
}

/// One programme placed on the timeline, clipped to the window.
struct LiveTVGuideCell: Identifiable, Equatable, Sendable {
    let program: EPGProgram
    let x: CGFloat
    let width: CGFloat
    /// True when the programme began before the window, so its leading edge is cut off.
    let startsBeforeWindow: Bool
    var id: String { program.id }

    static let minimumWidth: CGFloat = 3

    static func cells(for programs: [EPGProgram], in timeline: LiveTVGuideTimeline) -> [LiveTVGuideCell] {
        programs.compactMap { program in
            guard program.end > timeline.start, program.start < timeline.end else { return nil }
            let x = timeline.x(for: program.start)
            let width = max(minimumWidth, timeline.x(for: program.end) - x)
            return LiveTVGuideCell(program: program, x: x, width: width, startsBeforeWindow: program.start < timeline.start)
        }
    }
}

/// Which screen the guide shows instead of, or above, its grid.
enum LiveTVGuideContentState: Equatable, Sendable {
    case setup
    case loading
    case failed(String)
    case noChannels
    case noMatches
    case ready

    static func resolve(hasProviders: Bool, isLoading: Bool, errorMessage: String?, channelCount: Int,
                        visibleCount: Int) -> Self {
        guard hasProviders else { return .setup }
        guard channelCount > 0 else {
            if isLoading { return .loading }
            if let errorMessage { return .failed(errorMessage) }
            return .noChannels
        }
        // A failed refresh keeps the last channels visible; the banner reports it.
        return visibleCount == 0 ? .noMatches : .ready
    }

    /// The one-line notice above a ready grid, if any.
    static func banner(errorMessage: String?, catalogNotice: String? = nil, guideMessage: String?,
                       isGuideStale: Bool, isGuideLoading: Bool) -> String? {
        // Hard import failures first, then soft channel-cap notices, then guide status.
        if let errorMessage { return errorMessage }
        if let catalogNotice { return catalogNotice }
        if isGuideLoading { return nil }
        if let guideMessage { return guideMessage }
        return isGuideStale ? "Program guide unavailable" : nil
    }
}
