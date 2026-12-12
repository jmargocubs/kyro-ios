import Foundation

// Route and payload shape adapted from the pinned tvOS Build 17 schedule client.
// NCAAB already uses the ordinary iOS schedule; do not fetch it twice.
enum KyroSportsExtendedRoute: String, CaseIterable, Sendable {
    case ufc = "mma/ufc"
    case f1 = "racing/f1"
    case nascar = "racing/nascar-premier"

    var title: String {
        switch self {
        case .ufc: "UFC"
        case .f1: "Formula 1"
        case .nascar: "NASCAR Cup"
        }
    }

    var url: URL { URL(string: "https://site.api.espn.com/apis/site/v2/sports/\(rawValue)/scoreboard")! }
}

struct KyroSportsExtendedScheduleRow: Identifiable, Equatable, Sendable {
    enum Session: String, Sendable {
        case mainCard = "Main Card"
        case prelims = "Prelims"
        case race = "Race"
        case sprint = "Sprint"
        case practice = "Practice"
        case qualifying = "Qualifying"
        case unknown = "Session unconfirmed"
    }

    let id: String
    let title: String
    let start: Date?
    let session: Session
    let status: KyroGameStatus
    let fetchedAt: Date

    /// Even a provider's "in" status cannot make an unknown session, an old
    /// snapshot or a time-zone-free timestamp eligible for matching.
    func hasFreshLiveSession(at now: Date) -> Bool {
        guard session != .unknown, status.isLive, let start,
              (0...180).contains(now.timeIntervalSince(fetchedAt)) else { return false }
        return (-15 * 60...6 * 3_600).contains(now.timeIntervalSince(start))
    }
}

enum KyroSportsExtendedSchedule {
    private struct Payload: Decodable {
        struct Event: Decodable {
            struct Competition: Decodable {
                struct Kind: Decodable { let abbreviation: String? }
                struct Status: Decodable {
                    struct State: Decodable { let name: String?; let state: String?; let completed: Bool? }
                    let type: State?
                }
                struct Side: Decodable {
                    struct Athlete: Decodable { let displayName: String? }
                    let athlete: Athlete?
                }
                let id: String
                let date: String?
                let timeValid: Bool?
                let cardSegment: String?
                let type: Kind?
                let competitors: [Side]?
                let status: Status?
            }
            let name: String
            let competitions: [Competition]?
        }
        let events: [Event]?
    }

    static func rows(from data: Data, route: KyroSportsExtendedRoute, fetchedAt: Date) throws -> [KyroSportsExtendedScheduleRow] {
        let payload = try JSONDecoder().decode(Payload.self, from: data)
        let calendarFormat = ISO8601DateFormatter()
        let fractionalFormat = ISO8601DateFormatter()
        fractionalFormat.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var seen = Set<String>()
        var rows: [KyroSportsExtendedScheduleRow] = []
        for event in (payload.events ?? []).prefix(12) {
            for entry in (event.competitions ?? []).prefix(32) {
                guard !entry.id.isEmpty, seen.insert(entry.id).inserted else { continue }
                let session = session(route: route, abbreviation: entry.type?.abbreviation, segment: entry.cardSegment)
                let start = entry.timeValid == false ? nil : entry.date.flatMap { timestamp -> Date? in
                    guard timestamp.range(of: #"(?:Z|[+-]\d{2}:\d{2})$"#, options: .regularExpression) != nil else { return nil }
                    if let parsed = calendarFormat.date(from: timestamp) ?? fractionalFormat.date(from: timestamp) { return parsed }
                    // ESPN also serves minute precision (e.g. 2026-12-06T13:00Z).
                    let expanded = timestamp.replacingOccurrences(of: #"(T\d{2}:\d{2})(Z|[+-]\d{2}:\d{2})$"#,
                                                                  with: "$1:00$2", options: .regularExpression)
                    return calendarFormat.date(from: expanded)
                }
                let state = entry.status?.type
                let status: KyroGameStatus
                switch (state?.state, state?.name) {
                case ("in", "STATUS_IN_PROGRESS") where state?.completed != true: status = .live
                case ("pre", "STATUS_SCHEDULED"): status = .scheduled
                case ("post", "STATUS_FINAL"): status = .final
                case (_, "STATUS_POSTPONED"): status = .postponed
                case (_, "STATUS_CANCELED"): status = .canceled
                default: status = .unknown("unconfirmed")
                }
                let fighters = (entry.competitors ?? []).prefix(3).compactMap { $0.athlete?.displayName }
                let title = route == .ufc && fighters.count == 2 ? fighters.joined(separator: " vs ") : event.name
                rows.append(.init(id: "\(route.rawValue):\(entry.id)", title: String(title.prefix(180)), start: start,
                                  session: session, status: status, fetchedAt: fetchedAt))
            }
        }
        return Array(rows.sorted {
            ($0.start ?? .distantFuture, $0.id) < ($1.start ?? .distantFuture, $1.id)
        }.prefix(32))
    }

    private static func session(route: KyroSportsExtendedRoute, abbreviation: String?, segment: String?)
        -> KyroSportsExtendedScheduleRow.Session {
        if route == .ufc {
            switch segment?.lowercased().trimmingCharacters(in: .whitespacesAndNewlines) {
            case "main card": return .mainCard
            case "prelims", "preliminary card", "early prelims": return .prelims
            default: return .unknown
            }
        }
        switch abbreviation?.lowercased() {
        case "race": return .race
        case "sprint": return .sprint
        case "fp1", "fp2", "fp3", "practice": return .practice
        case "qual", "qualifying", "sprint qualifying", "sprint shootout": return .qualifying
        default: return .unknown
        }
    }
}

#if os(iOS)
enum KyroSportsExtendedScheduleClient {
    static func fetch(_ route: KyroSportsExtendedRoute) async throws -> [KyroSportsExtendedScheduleRow] {
        var request = URLRequest(url: route.url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              http.url?.host == route.url.host, data.count <= 2 * 1024 * 1024 else {
            throw URLError(.badServerResponse)
        }
        let fetchedAt = Date()
        let work = Task.detached(priority: .utility) {
            try KyroSportsExtendedSchedule.rows(from: data, route: route, fetchedAt: fetchedAt)
        }
        return try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
    }
}
#endif
