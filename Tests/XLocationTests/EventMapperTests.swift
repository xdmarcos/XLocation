import CoreLocation
import Testing
@testable import XLocation

@Suite("EventMapper")
struct EventMapperTests {
    static let madrid = CLLocation(latitude: 40.4168, longitude: -3.7038)

    struct Case: Sendable, CustomTestStringConvertible {
        let name: String
        let update: UpdateSnapshot
        let expected: [LocationEvent]
        var testDescription: String { name }
    }

    static let cases: [Case] = [
        Case(name: "Empty update → unavailable",
             update: UpdateSnapshot(),
             expected: [.unavailable]),
        Case(name: "Location → location",
             update: UpdateSnapshot(location: madrid),
             expected: [.location(madrid)]),
        Case(name: "Stationary with location → location, then paused",
             update: UpdateSnapshot(location: madrid, stationary: true),
             expected: [.location(madrid), .paused]),
        Case(name: "Stationary without location → paused",
             update: UpdateSnapshot(stationary: true),
             expected: [.paused]),
        Case(name: "Request in progress → authorizationRequestInProgress",
             update: UpdateSnapshot(authorizationRequestInProgress: true),
             expected: [.authorizationRequestInProgress]),
        Case(name: "Denied → authorizationDenied",
             update: UpdateSnapshot(authorizationDenied: true),
             expected: [.authorizationDenied]),
        Case(name: "Restricted → authorizationRestricted",
             update: UpdateSnapshot(authorizationRestricted: true),
             expected: [.authorizationRestricted]),
        Case(name: "Denied globally → servicesDisabled",
             update: UpdateSnapshot(authorizationDeniedGlobally: true),
             expected: [.servicesDisabled]),

        // Precedence between flags
        Case(name: "Denied globally beats every other flag",
             update: UpdateSnapshot(location: madrid, stationary: true, authorizationDenied: true,
                                    authorizationDeniedGlobally: true, authorizationRestricted: true,
                                    authorizationRequestInProgress: true),
             expected: [.servicesDisabled]),
        Case(name: "Restricted beats denied",
             update: UpdateSnapshot(authorizationDenied: true, authorizationRestricted: true),
             expected: [.authorizationRestricted]),
        Case(name: "Denied beats request in progress",
             update: UpdateSnapshot(authorizationDenied: true, authorizationRequestInProgress: true),
             expected: [.authorizationDenied]),
        Case(name: "Request in progress beats a location",
             update: UpdateSnapshot(location: madrid, authorizationRequestInProgress: true),
             expected: [.authorizationRequestInProgress]),
        Case(name: "Denied beats a location",
             update: UpdateSnapshot(location: madrid, authorizationDenied: true),
             expected: [.authorizationDenied]),
    ]

    @Test(arguments: cases)
    func mapsUpdateToEvents(_ testCase: Case) {
        #expect(EventMapper.events(for: testCase.update) == testCase.expected)
    }
}

@Suite("CoreLocationAuthorizationProvider")
@MainActor
struct CoreLocationAuthorizationProviderTests {
    @Test("authorizationUpdates sends the current permission first")
    func sendsCurrentAuthorizationFirst() async {
        let provider = CoreLocationAuthorizationProvider()

        var iterator = provider.authorizationUpdates().makeAsyncIterator()
        let first = await iterator.next()

        #expect(first == provider.authorization)
    }
}
