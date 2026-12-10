import CoreLocation
import Testing
@testable import XLocation

@Suite("CoreLocationService – currentLocation", .timeLimit(.minutes(1)))
@MainActor
struct CurrentLocationTests {
    static let madrid = CLLocation(latitude: 40.4168, longitude: -3.7038)

    func makeService(_ provider: FakeLiveUpdatesProvider) -> CoreLocationService {
        CoreLocationService(
            authorizationProvider: FakeAuthorizationProvider(.whenInUse),
            updatesProvider: provider,
            promptObserver: nil,
            alwaysRequests: FakeAlwaysRequestHistory()
        )
    }

    @Test("Skips non-location events, returns the first fix, then stops updates")
    func returnsFirstFix() async throws {
        let provider = FakeLiveUpdatesProvider(initialUpdates: [
            UpdateSnapshot(authorizationRequestInProgress: true),
            UpdateSnapshot(),                   // unavailable
            UpdateSnapshot(stationary: true),   // paused
            UpdateSnapshot(location: Self.madrid),
        ])

        let location = try await makeService(provider).currentLocation(timeout: .seconds(2))

        #expect(location == Self.madrid)
        #expect(await waitUntil { provider.activeCount == 0 })
    }

    @Test("Throws when access isn't possible", arguments: [
        (UpdateSnapshot(authorizationDenied: true), LocationError.authorizationDenied),
        (UpdateSnapshot(authorizationRestricted: true), .authorizationRestricted),
        (UpdateSnapshot(authorizationDeniedGlobally: true), .servicesDisabled),
    ])
    func throwsWhenNoAccess(update: UpdateSnapshot, expected: LocationError) async {
        let provider = FakeLiveUpdatesProvider(initialUpdates: [update])

        await #expect(throws: expected) {
            try await makeService(provider).currentLocation(timeout: .seconds(2))
        }
    }

    @Test("Throws timeout when no fix arrives in time, and stops updates")
    func timeout() async {
        let provider = FakeLiveUpdatesProvider(initialUpdates: [UpdateSnapshot(stationary: true)])

        await #expect(throws: LocationError.timeout) {
            try await makeService(provider).currentLocation(timeout: .milliseconds(100))
        }
        #expect(await waitUntil { provider.activeCount == 0 })
    }

    @Test("Throws locationUnavailable when updates end early")
    func updatesEndEarly() async {
        let provider = FakeLiveUpdatesProvider()
        let service = makeService(provider)
        let request = Task { try await service.currentLocation(timeout: .seconds(2)) }

        #expect(await waitUntil { provider.activeCount == 1 })
        provider.fail()

        await #expect(throws: LocationError.locationUnavailable) {
            try await request.value
        }
    }

    @Test("Default timeout overload uses the live updates too")
    func defaultOverload() async throws {
        let provider = FakeLiveUpdatesProvider(initialUpdates: [UpdateSnapshot(location: Self.madrid)])

        #expect(try await makeService(provider).currentLocation() == Self.madrid)
        #expect(provider.startedConfigurations == [.default])
    }
}
