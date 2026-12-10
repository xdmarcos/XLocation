import CoreLocation
import Testing
@testable import XLocation

@Suite("CoreLocationService – location updates", .timeLimit(.minutes(1)))
@MainActor
struct LocationUpdatesTests {
    static let madrid = CLLocation(latitude: 40.4168, longitude: -3.7038)
    static let paris = CLLocation(latitude: 48.8566, longitude: 2.3522)

    let provider = FakeLiveUpdatesProvider()

    func makeService() -> CoreLocationService {
        CoreLocationService(
            authorizationProvider: FakeAuthorizationProvider(.whenInUse),
            updatesProvider: provider,
            promptObserver: nil,
            alwaysRequests: FakeAlwaysRequestHistory()
        )
    }

    @Test("Sends mapped events in order, using the requested configuration")
    func eventsInOrder() async {
        let service = makeService()
        let consumer = Task {
            var received: [LocationEvent] = []
            for await event in service.locationUpdates(.fitness) {
                received.append(event)
                if received.count == 4 { break }
            }
            return received
        }
        #expect(await waitUntil { provider.activeCount == 1 })

        provider.send(UpdateSnapshot(location: Self.madrid))
        provider.send(UpdateSnapshot(authorizationDenied: true))
        provider.send(UpdateSnapshot(location: Self.paris, stationary: true))

        #expect(await consumer.value == [
            .location(Self.madrid), .authorizationDenied, .location(Self.paris), .paused,
        ])
        #expect(provider.startedConfigurations == [.fitness])
    }

    @Test("Cancelling the consuming task stops the provider")
    func cancellationStopsProvider() async {
        let service = makeService()
        let consumer = Task {
            for await _ in service.locationUpdates() {}
        }
        #expect(await waitUntil { provider.activeCount == 1 })

        consumer.cancel()

        #expect(await waitUntil { provider.activeCount == 0 })
    }

    @Test("Breaking out of the loop stops the provider")
    func breakStopsProvider() async {
        let service = makeService()
        let consumer = Task {
            for await event in service.locationUpdates() {
                if case .location = event { break }
            }
        }
        #expect(await waitUntil { provider.activeCount == 1 })

        provider.send(UpdateSnapshot(location: Self.madrid))
        await consumer.value

        #expect(await waitUntil { provider.activeCount == 0 })
    }

    @Test("Two streams run independently")
    func independentStreams() async {
        let service = makeService()
        let first = Task {
            for await _ in service.locationUpdates() {}
        }
        let second = Task { () -> CLLocation? in
            for await event in service.locationUpdates() {
                if case .location(let location) = event { return location }
            }
            return nil
        }
        #expect(await waitUntil { provider.activeCount == 2 })

        first.cancel()
        #expect(await waitUntil { provider.activeCount == 1 })

        provider.send(UpdateSnapshot(location: Self.madrid))
        #expect(await second.value == Self.madrid)
    }

    @Test("If Core Location ends the updates with an error, sends unavailable and finishes")
    func providerFailure() async {
        let service = makeService()
        let consumer = Task {
            var received: [LocationEvent] = []
            for await event in service.locationUpdates() { received.append(event) }
            return received
        }
        #expect(await waitUntil { provider.activeCount == 1 })

        provider.send(UpdateSnapshot(location: Self.madrid))
        provider.fail()

        #expect(await consumer.value == [.location(Self.madrid), .unavailable])
    }
}
