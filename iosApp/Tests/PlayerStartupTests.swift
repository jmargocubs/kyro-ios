#if KYRO_PLAYER_STARTUP_HOST_TESTS
@main
enum PlayerStartupHostChecks {
    enum InjectedFailure: Error { case engineUnavailable }

    final class Model {}

    @MainActor
    static func main() {
        let startup = PlayerStartup<Model>()
        let recovered = Model()
        var attempts = 0
        var failures = 0
        func open(adopting model: Model? = nil, replace: Bool = false) -> Model? {
            startup.open(adopting: model, needsReplacement: { _ in replace }, make: {
                attempts += 1
                if attempts != 3 { throw InjectedFailure.engineUnavailable }
                return recovered
            }, onFailure: { error in
                precondition(error is InjectedFailure)
                failures += 1
            })
        }

        precondition(open() == nil)
        guard case .failed = startup.state else { preconditionFailure("Expected recoverable failure") }
        precondition(open() == nil && attempts == 1 && failures == 1)
        startup.allowRetry()
        precondition(open() == nil && attempts == 2 && failures == 2)
        startup.allowRetry()
        precondition(open() === recovered && attempts == 3)
        precondition(open() === recovered && attempts == 3)
        precondition(open(replace: true) == nil && attempts == 4 && failures == 3)
        let restored = Model()
        precondition(open(adopting: restored) === restored && attempts == 4)
        precondition(open() === restored && attempts == 4)

        let freshCover = PlayerStartup<Model>()
        let adopted = freshCover.open(adopting: restored, needsReplacement: { _ in false }, make: {
            preconditionFailure("PiP restore must not attempt engine construction")
        }, onFailure: { _ in preconditionFailure("PiP restore failed") })
        precondition(adopted === restored)
        print("Player startup checks passed (failure, retry, reuse, replacement and PiP adoption)")
    }
}
#elseif os(iOS)
import XCTest
@testable import Kyro

extension PlayerViewModel {
    /// Tests not exercising engine creation require a working controller.
    @MainActor
    convenience init(libraryId: Int? = nil, bufferingQualityClock: PlayerPromptClock? = nil) {
        try! self.init(libraryId: libraryId, bufferingQualityClock: bufferingQualityClock,
                       makeController: { try AetherPlaybackController() })
    }
}

final class PlayerStartupTests: XCTestCase {
    private enum InjectedFailure: Error, Equatable { case engineUnavailable }

    @MainActor
    func testEngineConstructionFailureReachesPresentationWithoutCreatingModel() {
        let startup = PlayerStartup<PlayerViewModel>()
        var reported: InjectedFailure?
        let model = startup.open(needsReplacement: { $0.needsReplacementForPresentation }, make: {
            try PlayerViewModel(makeController: { throw InjectedFailure.engineUnavailable })
        }, onFailure: { reported = $0 as? InjectedFailure })

        XCTAssertNil(model)
        XCTAssertEqual(reported, .engineUnavailable)
        guard case .failed = startup.state else { return XCTFail("Expected engine-start error state") }
    }
}
#endif
