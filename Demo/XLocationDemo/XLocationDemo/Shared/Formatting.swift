import CoreLocation
import XLocation

extension LocationEvent {
    /// A one-line description for the log and the UI.
    var summary: String {
        switch self {
        case .location(let location): "location \(location.shortDescription)"
        case .paused: "paused (stationary)"
        case .authorizationRequestInProgress: "authorizationRequestInProgress"
        case .authorizationDenied: "authorizationDenied"
        case .authorizationRestricted: "authorizationRestricted"
        case .servicesDisabled: "servicesDisabled"
        case .unavailable: "unavailable"
        }
    }
}

extension CLLocation {
    /// For example "40.41680, -3.70380 ±12 m".
    var shortDescription: String {
        "\(coordinate.latitude.formatted(.number.precision(.fractionLength(5)))), "
            + "\(coordinate.longitude.formatted(.number.precision(.fractionLength(5)))) "
            + "±\(horizontalAccuracy.formatted(.number.precision(.fractionLength(0)))) m"
    }
}

extension Duration {
    /// For example "1.23 s".
    var shortDescription: String {
        let seconds = Double(components.seconds) + Double(components.attoseconds) / 1e18
        return "\(seconds.formatted(.number.precision(.fractionLength(2)))) s"
    }
}
