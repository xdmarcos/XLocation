import CoreLocation
import Synchronization
import XLocation

/// A controllable `LocationService` for view model tests.
final class FakeLocationService: LocationService {
    private struct State {
        var authorization: LocationAuthorization
        var requestAnswer: LocationAuthorization
        var currentLocationResult: Result<CLLocation, LocationError>
        var requestedLevels: [AuthorizationLevel] = []
        var requestedTimeouts: [Duration] = []
        var startedConfigurations: [LocationUpdateConfiguration] = []
        var nextID = 0
        var authorizationContinuations: [Int: AsyncStream<LocationAuthorization>.Continuation] = [:]
        var eventContinuations: [Int: AsyncStream<LocationEvent>.Continuation] = [:]
    }

    private let state: Mutex<State>

    init(
        authorization: LocationAuthorization = .notDetermined,
        requestAnswer: LocationAuthorization = .whenInUse,
        currentLocation: Result<CLLocation, LocationError> = .failure(.locationUnavailable)
    ) {
        state = Mutex(State(authorization: authorization, requestAnswer: requestAnswer, currentLocationResult: currentLocation))
    }

    // MARK: LocationService

    func authorization() async -> LocationAuthorization {
        state.withLock { $0.authorization }
    }

    func authorizationUpdates() -> AsyncStream<LocationAuthorization> {
        let (stream, continuation) = AsyncStream.makeStream(of: LocationAuthorization.self)
        let (id, current) = state.withLock { state in
            defer { state.nextID += 1 }
            state.authorizationContinuations[state.nextID] = continuation
            return (state.nextID, state.authorization)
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
            defer { state.nextID += 1 }
            state.eventContinuations[state.nextID] = continuation
            state.startedConfigurations.append(configuration)
            return state.nextID
        }
        continuation.onTermination = { _ in
            self.state.withLock { _ = $0.eventContinuations.removeValue(forKey: id) }
        }
        return stream
    }

    func currentLocation(timeout: Duration) async throws(LocationError) -> CLLocation {
        let result = state.withLock { state in
            state.requestedTimeouts.append(timeout)
            return state.currentLocationResult
        }
        return try result.get()
    }

    // MARK: Test controls

    var requestedLevels: [AuthorizationLevel] { state.withLock { $0.requestedLevels } }
    var requestedTimeouts: [Duration] { state.withLock { $0.requestedTimeouts } }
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

    func finishUpdates() {
        let continuations = state.withLock { Array($0.eventContinuations.values) }
        continuations.forEach { $0.finish() }
    }
}

/// Polls until `condition` is true or about 2 seconds pass. Returns whether it became true.
@MainActor
func waitUntil(_ condition: () -> Bool) async -> Bool {
    for _ in 0..<200 {
        if condition() { return true }
        try? await Task.sleep(for: .milliseconds(10))
    }
    return condition()
}

enum Fixtures {
    static let madrid = CLLocation(latitude: 40.4168, longitude: -3.7038)
    static let paris = CLLocation(latitude: 48.8566, longitude: 2.3522)
}
