import CoreLocation

/// One item in a location updates stream.
///
/// Apart from ``location(_:)``, every case describes why no new location is arriving.
/// None of them ends the stream: most are temporary, and updates resume on their own
/// when the situation changes (for example, when the person grants access in Settings).
public enum LocationEvent: Sendable, Equatable {
    /// A new location fix. It may have reduced accuracy if the person chose "Approximate Location".
    case location(CLLocation)
    /// The device is stationary, so the system paused updates to save power.
    case paused
    /// The system is showing the permission prompt.
    case authorizationRequestInProgress
    /// The person denied location access for this app.
    case authorizationDenied
    /// Location access is restricted, for example by parental controls.
    case authorizationRestricted
    /// Location Services are turned off for the whole device.
    case servicesDisabled
    /// No location fix is available right now.
    case unavailable
}
