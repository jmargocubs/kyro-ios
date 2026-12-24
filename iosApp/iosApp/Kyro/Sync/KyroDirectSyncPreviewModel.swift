#if os(iOS) || KYRO_STANDALONE_TESTS
import Foundation

/// Explicitly a fixture-driven onboarding preview. It never performs discovery,
/// scans a QR code, reads account data, or sends anything over the network.
struct KyroDirectSyncPreviewModel: Equatable, Sendable {
    enum Stage: Int, CaseIterable, Equatable, Sendable {
        case pairing
        case selectData
        case confirmOnPhone
        case confirmOnTV
        case offerSummary
        case transfer
        case validate
        case finalApproval
        case apply
        case complete

        var title: String {
            switch self {
            case .pairing: "Pair with Apple TV"
            case .selectData: "Choose data and consent"
            case .confirmOnPhone: "Confirm on iPhone"
            case .confirmOnTV: "Confirm pairing on Apple TV"
            case .offerSummary: "Review encrypted offer summary"
            case .transfer: "Transfer encrypted fixture"
            case .validate: "Validate the snapshot"
            case .finalApproval: "Approve import on Apple TV"
            case .apply: "Apply the approved changes"
            case .complete: "Demo complete"
            }
        }
    }

    struct Event: Equatable, Sendable {
        let stage: Stage
        let completedRecords: Int?
        let totalRecords: Int?

        var fraction: Double? {
            guard let completedRecords, let totalRecords,
                  completedRecords >= 0, totalRecords > 0, completedRecords <= totalRecords else { return nil }
            return Double(completedRecords) / Double(totalRecords)
        }
    }

    /// Three harmless mock records: two preferences and one public favorite.
    /// No provider URLs, credentials, account IDs, or personal data are present.
    static let fixtureRecordCount = 3
    static let fixtureEvents: [Event] = [
        Event(stage: .pairing, completedRecords: nil, totalRecords: nil),
        Event(stage: .selectData, completedRecords: 0, totalRecords: fixtureRecordCount),
        Event(stage: .confirmOnPhone, completedRecords: 0, totalRecords: fixtureRecordCount),
        Event(stage: .confirmOnTV, completedRecords: 0, totalRecords: fixtureRecordCount),
        Event(stage: .offerSummary, completedRecords: 0, totalRecords: fixtureRecordCount),
        Event(stage: .transfer, completedRecords: 0, totalRecords: fixtureRecordCount),
        Event(stage: .transfer, completedRecords: 1, totalRecords: fixtureRecordCount),
        Event(stage: .transfer, completedRecords: 2, totalRecords: fixtureRecordCount),
        Event(stage: .transfer, completedRecords: 3, totalRecords: fixtureRecordCount),
        Event(stage: .validate, completedRecords: 3, totalRecords: fixtureRecordCount),
        Event(stage: .finalApproval, completedRecords: 3, totalRecords: fixtureRecordCount),
        Event(stage: .apply, completedRecords: 0, totalRecords: fixtureRecordCount),
        Event(stage: .apply, completedRecords: 1, totalRecords: fixtureRecordCount),
        Event(stage: .apply, completedRecords: 2, totalRecords: fixtureRecordCount),
        Event(stage: .apply, completedRecords: 3, totalRecords: fixtureRecordCount),
        Event(stage: .complete, completedRecords: 3, totalRecords: fixtureRecordCount),
    ]

    private(set) var eventIndex: Int?

    var currentEvent: Event? {
        guard let eventIndex, Self.fixtureEvents.indices.contains(eventIndex) else { return nil }
        return Self.fixtureEvents[eventIndex]
    }

    var isDemo: Bool { eventIndex != nil }
    var isComplete: Bool { currentEvent?.stage == .complete }
    var canAdvance: Bool { isDemo && !isComplete }

    func isStageComplete(_ stage: Stage) -> Bool {
        guard let currentEvent else { return false }
        return currentEvent.stage.rawValue > stage.rawValue
    }

    mutating func startDemo() {
        eventIndex = 0
    }

    mutating func advanceDemo() {
        guard canAdvance, let eventIndex else { return }
        self.eventIndex = min(eventIndex + 1, Self.fixtureEvents.count - 1)
    }

    mutating func resetDemo() {
        eventIndex = nil
    }
}
#endif
