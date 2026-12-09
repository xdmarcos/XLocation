import CoreLocation
import Synchronization
import XLocation

/// A fake of the public `LocationService` protocol, written the way an app would mock it
/// (only the public API, no `@testable` access).
final class FakeLocationService: LocationService {
    private struct State {
        var authorization: LocationAuthorization
        var requestAnswer: LocationAuthorization
        var requestedLevels: [AuthorizationLevel] = []
        var startedConfigurations: [LocationUpdateConfiguration] = []
        var nextID = 0
        var authorizationContinuations: [Int: AsyncStream<LocationAuthorization>.Continuation] = [:]
        var eventContinuations: [Int: AsyncStream<LocationEvent>.Continuation] = [:]
    }

    private let state: Mutex<State>

    init(authorization: LocationAuthorization = .notDetermined, requestAnswer: LocationAuthorization = .whenInUse) {
        state = Mutex(State(authorization: authorization, requestAnswer: requestAnswer))
    }

    // MARK: LocationService

    func authorization() async -> LocationAuthorization {
        state.withLock { $0.authorization }
    }

    func authorizationUpdates() -> AsyncStream<LocationAuthorization> {
        let (stream, continuation) = AsyncStream.makeStream(of: LocationAuthorization.self)
        let (id, current) = state.withLock { state in
            let id = state.nextID
            state.nextID += 1
            state.authorizationContinuations[id] = continuation
            return (id, state.authorization)
        }
        continuation.onTermination = { _ in
            self.state.withLock { _ = $0.authorizationContinuations.removeValue(forKey: id) }
        }
        continuation.yield(current)
        return stream
    }

    func requestAuthorization(_ level: AuthorizationLevel) async -> LocationAuthorization {
        let answer = state.withLock { state in
            state.requestedLevels.append(level)
            return state.requestAnswer
        }
        changeAuthorization(to: answer)
        return answer
    }

    func locationUpdates(_ configuration: LocationUpdateConfiguration) -> AsyncStream<LocationEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: LocationEvent.self)
        let id = state.withLock { state in
            let id = state.nextID
            state.nextID += 1
            state.eventContinuations[id] = continuation
            state.startedConfigurations.append(configuration)
            return id
        }
        continuation.onTermination = { _ in
            self.state.withLock { _ = $0.eventContinuations.removeValue(forKey: id) }
        }
        return stream
    }

    func currentLocation(timeout: Duration) async throws(LocationError) -> CLLocation {
        throw .locationUnavailable
    }

    // MARK: Test controls

    var requestedLevels: [AuthorizationLevel] { state.withLock { $0.requestedLevels } }
    var startedConfigurations: [LocationUpdateConfiguration] { state.withLock { $0.startedConfigurations } }
    var activeUpdateCount: Int { state.withLock { $0.eventContinuations.count } }

    func changeAuthorization(to authorization: LocationAuthorization) {
        let continuations = state.withLock { state in
            state.authorization = authorization
            return Array(state.authorizationContinuations.values)
        }
        continuations.forEach { $0.yield(authorization) }
    }

    func send(_ event: LocationEvent) {
        let continuations = state.withLock { Array($0.eventContinuations.values) }
        continuations.forEach { $0.yield(event) }
    }

    /// Ends every running updates stream, as if the service stopped on its own.
    func finishUpdates() {
        let continuations = state.withLock { Array($0.eventContinuations.values) }
        continuations.forEach { $0.finish() }
    }
}
