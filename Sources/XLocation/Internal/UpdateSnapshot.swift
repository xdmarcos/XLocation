import CoreLocation

/// A plain copy of the parts of a `CLLocationUpdate` that XLocation uses.
///
/// `CLLocationUpdate` can't be created outside Core Location, so the package's
/// logic works on this struct instead, which tests can build freely.
struct UpdateSnapshot: Sendable, Equatable {
    var location: CLLocation?
    var stationary = false
    var authorizationDenied = false
    var authorizationDeniedGlobally = false
    var authorizationRestricted = false
    var authorizationRequestInProgress = false
}

extension UpdateSnapshot {
    init(_ update: CLLocationUpdate) {
        self.init(
            location: update.location,
            stationary: update.stationary,
            authorizationDenied: update.authorizationDenied,
            authorizationDeniedGlobally: update.authorizationDeniedGlobally,
            authorizationRestricted: update.authorizationRestricted,
            authorizationRequestInProgress: update.authorizationRequestInProgress
        )
    }
}
