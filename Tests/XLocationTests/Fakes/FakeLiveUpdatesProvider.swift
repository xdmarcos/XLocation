import Synchronization
@testable import XLocation

/// Stands in for `CLLocationUpdate.liveUpdates`. Each call to `updates(_:)` opens a stream
/// that stays open, like the real one, until the consumer stops.
final class FakeLiveUpdatesProvider: LiveUpdatesProvider {
    struct Failure: Error {}

    private struct State {
        var nextID = 0
        var continuations: [Int: AsyncThrowingStream<UpdateSnapshot, any Error>.Continuation] = [:]
        var startedConfigurations: [LocationUpdateConfiguration] = []
    }

    private let state = Mutex(State())
    private let initialUpdates: [UpdateSnapshot]

    /// - Parameter initialUpdates: Sent to every new stream as soon as it starts.
    init(initialUpdates: [UpdateSnapshot] = []) {
        self.initialUpdates = initialUpdates
    }

    func updates(_ configuration: LocationUpdateConfiguration) -> AsyncThrowingStream<UpdateSnapshot, any Error> {
        let (stream, continuation) = AsyncThrowingStream.makeStream(of: UpdateSnapshot.self)
        let id = state.withLock { state in
            let id = state.nextID
            state.nextID += 1
            state.continuations[id] = continuation
            state.startedConfigurations.append(configuration)
            return id
        }
        continuation.onTermination = { _ in
            self.state.withLock { _ = $0.continuations.removeValue(forKey: id) }
        }
        initialUpdates.forEach { continuation.yield($0) }
        return stream
    }

    /// How many streams are running right now.
    var activeCount: Int { state.withLock { $0.continuations.count } }

    /// The configuration of every stream started so far.
    var startedConfigurations: [LocationUpdateConfiguration] { state.withLock { $0.startedConfigurations } }

    /// Sends an update to every running stream.
    func send(_ update: UpdateSnapshot) {
        state.withLock { $0.continuations.values.forEach { $0.yield(update) } }
    }

    /// Ends every running stream with an error.
    func fail() {
        let continuations = state.withLock { $0.continuations.values }
        continuations.forEach { $0.finish(throwing: Failure()) }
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
