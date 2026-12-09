import CoreLocation

/// The app's permission to use location services.
///
/// On macOS, Core Location has no separate "when in use" state: an app that is
/// granted access reports ``always``, even if it asked for ``AuthorizationLevel/whenInUse``.
public enum LocationAuthorization: Sendable, Hashable, CustomStringConvertible {
    /// The person hasn't been asked yet.
    case notDetermined
    /// Access is blocked by something the person can't change, such as parental controls.
    case restricted
    /// The person denied access for this app.
    case denied
    /// Access is allowed while the app is in use (iOS only).
    case whenInUse
    /// Access is allowed at any time.
    case always

    /// `true` for ``whenInUse`` and ``always``.
    public var isAuthorized: Bool {
        switch self {
        case .whenInUse, .always: true
        case .notDetermined, .restricted, .denied: false
        }
    }

    public var description: String {
        switch self {
        case .notDetermined: "notDetermined"
        case .restricted: "restricted"
        case .denied: "denied"
        case .whenInUse: "whenInUse"
        case .always: "always"
        }
    }

    /// Whether this authorization meets the requested level. ``always`` meets both levels.
    func satisfies(_ level: AuthorizationLevel) -> Bool {
        switch (self, level) {
        case (.always, _), (.whenInUse, .whenInUse): true
        default: false
        }
    }
}

extension LocationAuthorization {
    init(_ status: CLAuthorizationStatus) {
        switch status {
        case .notDetermined: self = .notDetermined
        case .restricted: self = .restricted
        case .denied: self = .denied
        case .authorizedAlways: self = .always
        #if os(iOS)
        case .authorizedWhenInUse: self = .whenInUse
        #endif
        @unknown default:
            // A status this version doesn't know: treat it as "no access, and don't prompt".
            self = .restricted
        }
    }
}
