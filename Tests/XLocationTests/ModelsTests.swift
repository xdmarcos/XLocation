import CoreLocation
import Testing
@testable import XLocation

@Suite("LocationAuthorization")
struct LocationAuthorizationTests {
    #if os(iOS)
    static let statusMappings: [(CLAuthorizationStatus, LocationAuthorization)] = [
        (.notDetermined, .notDetermined),
        (.restricted, .restricted),
        (.denied, .denied),
        (.authorizedWhenInUse, .whenInUse),
        (.authorizedAlways, .always),
    ]
    #else
    static let statusMappings: [(CLAuthorizationStatus, LocationAuthorization)] = [
        (.notDetermined, .notDetermined),
        (.restricted, .restricted),
        (.denied, .denied),
        (.authorizedAlways, .always),
    ]
    #endif

    @Test("Maps each Core Location status", arguments: statusMappings)
    func mapsCoreLocationStatus(status: CLAuthorizationStatus, expected: LocationAuthorization) {
        #expect(LocationAuthorization(status) == expected)
    }

    @Test("Treats an unknown future status as restricted")
    func unknownStatusIsRestricted() throws {
        let unknown = try #require(CLAuthorizationStatus(rawValue: 99))
        #expect(LocationAuthorization(unknown) == .restricted)
    }

    @Test(arguments: [
        (LocationAuthorization.notDetermined, false),
        (.restricted, false),
        (.denied, false),
        (.whenInUse, true),
        (.always, true),
    ])
    func isAuthorized(authorization: LocationAuthorization, expected: Bool) {
        #expect(authorization.isAuthorized == expected)
    }

    @Test("always meets both levels; whenInUse only meets whenInUse")
    func satisfiesLevel() {
        #expect(LocationAuthorization.always.satisfies(.always))
        #expect(LocationAuthorization.always.satisfies(.whenInUse))
        #expect(LocationAuthorization.whenInUse.satisfies(.whenInUse))
        #expect(LocationAuthorization.whenInUse.satisfies(.always) == false)
        for unauthorized in [LocationAuthorization.notDetermined, .restricted, .denied] {
            #expect(unauthorized.satisfies(.whenInUse) == false)
            #expect(unauthorized.satisfies(.always) == false)
        }
    }
}

@Suite("LocationUpdateConfiguration")
struct LocationUpdateConfigurationTests {
    // `CLLocationUpdate.LiveConfiguration` isn't Sendable, so it can't be a test
    // argument; the expected Core Location case is passed by name instead.
    @Test("Maps to the matching Core Location live configuration", arguments: [
        (LocationUpdateConfiguration.default, "default"),
        (.automotiveNavigation, "automotiveNavigation"),
        (.otherNavigation, "otherNavigation"),
        (.fitness, "fitness"),
        (.airborne, "airborne"),
    ])
    func mapsToLiveConfiguration(configuration: LocationUpdateConfiguration, expectedCase: String) {
        #expect(String(describing: configuration.liveConfiguration) == expectedCase)
    }
}

@Suite("LocationEvent")
struct LocationEventTests {
    @Test("Location events compare by the location they carry")
    func equality() {
        let madrid = CLLocation(latitude: 40.4168, longitude: -3.7038)
        let paris = CLLocation(latitude: 48.8566, longitude: 2.3522)

        #expect(LocationEvent.location(madrid) == .location(madrid))
        #expect(LocationEvent.location(madrid) != .location(paris))
        #expect(LocationEvent.paused != .unavailable)
    }
}
