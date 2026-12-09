/// Why a one-shot location request failed.
public enum LocationError: Error, Sendable, Hashable, CustomStringConvertible {
    /// The person denied location access for this app.
    case authorizationDenied
    /// Location access is restricted, for example by parental controls.
    case authorizationRestricted
    /// Location Services are turned off for the whole device.
    case servicesDisabled
    /// Core Location couldn't determine a location.
    case locationUnavailable
    /// No location arrived before the timeout.
    case timeout

    public var description: String {
        switch self {
        case .authorizationDenied: "authorizationDenied"
        case .authorizationRestricted: "authorizationRestricted"
        case .servicesDisabled: "servicesDisabled"
        case .locationUnavailable: "locationUnavailable"
        case .timeout: "timeout"
        }
    }
}
