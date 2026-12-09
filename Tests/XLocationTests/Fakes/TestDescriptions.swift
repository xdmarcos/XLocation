import CoreLocation
import Testing
@testable import XLocation

// Readable names for parameterized test arguments in test results.

extension UpdateSnapshot: CustomTestStringConvertible {
    /// The flags that are set, e.g. "location + stationary", or "empty update".
    public var testDescription: String {
        let flags: [(Bool, String)] = [
            (location != nil, "location"),
            (stationary, "stationary"),
            (authorizationDenied, "denied"),
            (authorizationDeniedGlobally, "deniedGlobally"),
            (authorizationRestricted, "restricted"),
            (authorizationRequestInProgress, "requestInProgress"),
        ]
        let set = flags.filter(\.0).map(\.1)
        return set.isEmpty ? "empty update" : set.joined(separator: " + ")
    }
}

extension CLAuthorizationStatus: @retroactive CustomTestStringConvertible {
    public var testDescription: String {
        switch self {
        case .notDetermined: "CL.notDetermined"
        case .restricted: "CL.restricted"
        case .denied: "CL.denied"
        case .authorizedAlways: "CL.authorizedAlways"
        #if os(iOS)
        case .authorizedWhenInUse: "CL.authorizedWhenInUse"
        #endif
        @unknown default: "CL.rawValue(\(rawValue))"
        }
    }
}
