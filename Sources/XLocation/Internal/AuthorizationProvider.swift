import CoreLocation

/// The source of the app's location permission. The real one wraps `CLLocationManager`;
/// tests use a fake.
@MainActor
protocol AuthorizationProvider: AnyObject, Sendable {
    /// The current permission.
    var authorization: LocationAuthorization { get }
    /// Asks for "when in use" access. Does nothing if the system won't show a prompt.
    func requestWhenInUse()
    /// Asks for "always" access. Does nothing if the system won't show a prompt.
    func requestAlways()
    /// Sends the current permission right away, then every change, until the consumer stops.
    func authorizationUpdates() -> AsyncStream<LocationAuthorization>
}

/// The real provider, backed by `CLLocationManager` and its delegate.
///
/// It lives on the main actor: `CLLocationManager` sends delegate callbacks on the run loop
/// of the thread that created it, which is then always the main thread.
@MainActor
final class CoreLocationAuthorizationProvider: NSObject, AuthorizationProvider {
    private let manager: CLLocationManager
    private var lastKnown: LocationAuthorization
    private var continuations: [UUID: AsyncStream<LocationAuthorization>.Continuation] = [:]

    override init() {
        manager = CLLocationManager()
        lastKnown = LocationAuthorization(manager.authorizationStatus)
        super.init()
        manager.delegate = self
    }

    var authorization: LocationAuthorization {
        LocationAuthorization(manager.authorizationStatus)
    }

    func requestWhenInUse() {
        Log.logger.info("Requesting when-in-use authorization (current: \(self.authorization, privacy: .public))")
        manager.requestWhenInUseAuthorization()
    }

    func requestAlways() {
        Log.logger.info("Requesting always authorization (current: \(self.authorization, privacy: .public))")
        manager.requestAlwaysAuthorization()
    }

    func authorizationUpdates() -> AsyncStream<LocationAuthorization> {
        let (stream, continuation) = AsyncStream.makeStream(
            of: LocationAuthorization.self,
            bufferingPolicy: .bufferingNewest(1)
        )
        let id = UUID()
        continuations[id] = continuation
        continuation.onTermination = { [weak self] _ in
            Task { @MainActor in self?.continuations[id] = nil }
        }
        continuation.yield(authorization)
        return stream
    }

    fileprivate func authorizationDidChange(to authorization: LocationAuthorization) {
        // The delegate also fires once with the initial state; only real changes are sent.
        guard authorization != lastKnown else { return }
        lastKnown = authorization
        Log.logger.info("Authorization changed to \(authorization, privacy: .public)")
        for continuation in continuations.values {
            continuation.yield(authorization)
        }
    }
}

extension CoreLocationAuthorizationProvider: CLLocationManagerDelegate {
    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let authorization = LocationAuthorization(manager.authorizationStatus)
        // The manager was created on the main actor, so its callbacks arrive on the main thread.
        MainActor.assumeIsolated {
            authorizationDidChange(to: authorization)
        }
    }
}
