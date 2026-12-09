import Foundation
@testable import XLocation

/// Stands in for `CLLocationManager`'s permission handling.
@MainActor
final class FakeAuthorizationProvider: AuthorizationProvider {
    private(set) var authorization: LocationAuthorization
    private(set) var requests: [AuthorizationLevel] = []
    private var continuations: [UUID: AsyncStream<LocationAuthorization>.Continuation] = [:]

    /// Runs when a request is made, to act out what the system does (show a prompt, change the permission…).
    var onRequest: ((AuthorizationLevel) -> Void)?

    init(_ authorization: LocationAuthorization) {
        self.authorization = authorization
    }

    func requestWhenInUse() {
        requests.append(.whenInUse)
        onRequest?(.whenInUse)
    }

    func requestAlways() {
        requests.append(.always)
        onRequest?(.always)
    }

    func authorizationUpdates() -> AsyncStream<LocationAuthorization> {
        let (stream, continuation) = AsyncStream.makeStream(of: LocationAuthorization.self)
        let id = UUID()
        continuations[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.continuations[id] = nil }
        }
        continuation.yield(authorization)
        return stream
    }

    /// Simulates the person changing the permission.
    func change(to authorization: LocationAuthorization) {
        self.authorization = authorization
        for continuation in continuations.values {
            continuation.yield(authorization)
        }
    }

    /// Simulates a change that arrives a little later, like a real answer to a prompt.
    func change(to authorization: LocationAuthorization, after delay: Duration) {
        Task {
            try? await Task.sleep(for: delay)
            change(to: authorization)
        }
    }
}
