import CoreLocation
import Testing
@testable import XLocation

@Suite("Package smoke tests")
struct SmokeTests {
    /// The public API passes `CLLocation` across concurrency domains
    /// (e.g. `LocationEvent.location(CLLocation)`), so it must be `Sendable`.
    /// This is a compile-time check: the test target won't build if it isn't.
    @Test func clLocationIsSendable() {
        func requireSendable<T: Sendable>(_ value: T) -> T { value }

        let location = requireSendable(CLLocation(latitude: 40.4168, longitude: -3.7038))

        #expect(location.coordinate.latitude == 40.4168)
    }
}
