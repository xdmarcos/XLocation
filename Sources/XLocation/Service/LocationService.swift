import CoreLocation

/// Location access for view models and other app code.
///
/// Use ``CoreLocationService`` in the app, and your own fake in tests and previews.
/// Every member can be called from any isolation domain.
public protocol LocationService: Sendable {
    /// The app's current location permission.
    func authorization() async -> LocationAuthorization

    /// Sends the current permission right away, then every change, until you stop iterating.
    func authorizationUpdates() -> AsyncStream<LocationAuthorization>

    /// Asks for location permission and returns the permission once the person has answered.
    ///
    /// - Already granted at this level, or denied or restricted: returns right away, no prompt.
    /// - Not asked yet: shows the system prompt and waits for the answer.
    /// - Asking for ``AuthorizationLevel/always`` with "when in use" access: asks for the upgrade.
    ///   iOS shows that prompt only once and reports it only as it closes, so the first time this
    ///   waits for the answer, up to 60 seconds. Later requests get no prompt and return the
    ///   current permission after about a second.
    func requestAuthorization(_ level: AuthorizationLevel) async -> LocationAuthorization

    /// Live location updates for as long as you iterate the stream.
    ///
    /// Each call starts its own updates. Cancelling the task that iterates the stream, or
    /// breaking out of the loop, stops them. Problems such as missing permission arrive as
    /// events instead of ending the stream, because most of them clear up on their own.
    func locationUpdates(_ configuration: LocationUpdateConfiguration) -> AsyncStream<LocationEvent>

    /// The device's current location: the first fix from live updates, which then stop.
    ///
    /// If permission hasn't been asked yet, Core Location shows the prompt, and the time
    /// the person takes to answer counts toward `timeout`; call ``requestAuthorization(_:)`` first
    /// to avoid that.
    ///
    /// - Throws: ``LocationError/authorizationDenied``, ``LocationError/authorizationRestricted``
    ///   or ``LocationError/servicesDisabled`` when access isn't possible;
    ///   ``LocationError/timeout`` when no fix arrives in time; ``LocationError/locationUnavailable``
    ///   when updates end early, including when the calling task is cancelled.
    func currentLocation(timeout: Duration) async throws(LocationError) -> CLLocation
}

extension LocationService {
    /// Live location updates with the ``LocationUpdateConfiguration/default`` configuration.
    public func locationUpdates() -> AsyncStream<LocationEvent> {
        locationUpdates(.default)
    }

    /// The device's current location, waiting up to 10 seconds.
    public func currentLocation() async throws(LocationError) -> CLLocation {
        try await currentLocation(timeout: .seconds(10))
    }
}
