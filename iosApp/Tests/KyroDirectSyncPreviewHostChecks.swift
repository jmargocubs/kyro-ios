#if KYRO_STANDALONE_TESTS
import Foundation

@main
enum KyroDirectSyncPreviewHostChecks {
    static func main() throws {
        var model = KyroDirectSyncPreviewModel()
        try expect(!model.isDemo && model.currentEvent == nil, "demo starts inactive")
        model.advanceDemo()
        try expect(!model.isDemo, "cannot advance before choosing demo")

        model.startDemo()
        try expect(model.isDemo && model.currentEvent?.stage == .pairing, "demo starts at pairing")
        try expect(model.currentEvent?.fraction == nil, "pairing has no invented percentage")

        var seenStages: [KyroDirectSyncPreviewModel.Stage] = []
        while model.canAdvance {
            if let stage = model.currentEvent?.stage, seenStages.last != stage { seenStages.append(stage) }
            model.advanceDemo()
        }
        if let stage = model.currentEvent?.stage, seenStages.last != stage { seenStages.append(stage) }
        try expect(model.isComplete, "fixture flow reaches explicit demo completion")
        try expect(seenStages == KyroDirectSyncPreviewModel.Stage.allCases, "fixture flow covers every checklist stage")
        try expect(model.currentEvent?.completedRecords == KyroDirectSyncPreviewModel.fixtureRecordCount,
                   "completion count matches fixture record count")
        model.advanceDemo()
        try expect(model.isComplete, "completed demo cannot advance/replay network work")
        model.resetDemo()
        try expect(!model.isDemo && model.currentEvent == nil, "replay resets only the demo model")

        let invalid = KyroDirectSyncPreviewModel.Event(stage: .apply, completedRecords: 4, totalRecords: 3)
        try expect(invalid.fraction == nil, "invalid fixture counters stay indeterminate")
        try KyroDirectSyncCryptoHostChecks.run()
        try KyroDirectSyncProtocolHostChecks.run()
        print("KyroDirectSyncPreviewHostChecks: 10 checks passed")
    }

    private static func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
        guard condition() else { throw Failure.failed(message) }
    }

    enum Failure: Error { case failed(String) }
}
#endif
