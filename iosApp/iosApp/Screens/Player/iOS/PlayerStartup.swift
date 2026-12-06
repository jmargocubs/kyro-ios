#if os(iOS) || KYRO_PLAYER_STARTUP_HOST_TESTS
import Observation

/// Owns the result of local player construction, not a playback or server session.
/// Re-rendering or reappearing after a failure must not retry behind the viewer's back.
@MainActor
@Observable
final class PlayerStartup<Model> {
    enum State {
        case idle
        case ready(Model)
        case failed
    }

    private(set) var state = State.idle

    func open(
        adopting restored: Model? = nil,
        needsReplacement: (Model) -> Bool,
        make: () throws -> Model,
        onFailure: (Error) -> Void
    ) -> Model? {
        if let restored {
            state = .ready(restored)
            return restored
        }
        switch state {
        case .ready(let model) where !needsReplacement(model):
            return model
        case .failed:
            return nil
        case .idle, .ready:
            do {
                let model = try make()
                state = .ready(model)
                return model
            } catch {
                state = .failed
                onFailure(error)
                return nil
            }
        }
    }

    func allowRetry() {
        if case .failed = state { state = .idle }
    }
}
#endif
