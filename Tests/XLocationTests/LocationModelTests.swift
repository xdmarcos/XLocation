import CoreLocation
import Testing
@testable import XLocation

@Suite("LocationModel")
@MainActor
struct LocationModelTests {
    static let madrid = CLLocation(latitude: 40.4168, longitude: -3.7038)
    static let paris = CLLocation(latitude: 48.8566, longitude: 2.3522)

    @Test("authorization follows the service")
    func authorizationFollowsService() async {
        let service = FakeLocationService(authorization: .whenInUse)
        let model = LocationModel(service: service)

        #expect(await waitUntil { model.authorization == .whenInUse })

        service.changeAuthorization(to: .denied)
        #expect(await waitUntil { model.authorization == .denied })
    }

    @Test("requestAuthorization stores the answer")
    func requestAuthorization() async {
        let service = FakeLocationService(authorization: .notDetermined, requestAnswer: .always)
        let model = LocationModel(service: service)

        await model.requestAuthorization(.always)

        #expect(model.authorization == .always)
        #expect(service.requestedLevels == [.always])
    }

    @Test("startUpdates publishes events; lastLocation keeps the latest fix")
    func startUpdates() async {
        let service = FakeLocationService(authorization: .whenInUse)
        let model = LocationModel(service: service)

        model.startUpdates(.otherNavigation)
        #expect(model.isUpdating)
        #expect(await waitUntil { service.activeUpdateCount == 1 })
        #expect(service.startedConfigurations == [.otherNavigation])

        service.send(.location(Self.madrid))
        #expect(await waitUntil { model.lastLocation == Self.madrid })
        #expect(model.lastEvent == .location(Self.madrid))

        service.send(.paused)
        #expect(await waitUntil { model.lastEvent == .paused })
        #expect(model.lastLocation == Self.madrid)
    }

    @Test("stopUpdates stops the service's stream and keeps the last values")
    func stopUpdates() async {
        let service = FakeLocationService(authorization: .whenInUse)
        let model = LocationModel(service: service)
        model.startUpdates()
        #expect(await waitUntil { service.activeUpdateCount == 1 })
        service.send(.location(Self.madrid))
        #expect(await waitUntil { model.lastLocation == Self.madrid })

        model.stopUpdates()

        #expect(!model.isUpdating)
        #expect(await waitUntil { service.activeUpdateCount == 0 })
        #expect(model.lastLocation == Self.madrid)
    }

    @Test("Calling startUpdates again restarts with the new configuration")
    func restart() async {
        let service = FakeLocationService(authorization: .whenInUse)
        let model = LocationModel(service: service)
        model.startUpdates()
        #expect(await waitUntil { service.activeUpdateCount == 1 })

        model.startUpdates(.fitness)

        #expect(await waitUntil { service.startedConfigurations == [.default, .fitness] })
        #expect(await waitUntil { service.activeUpdateCount == 1 })
        // The replaced run ending must not mark the new one as stopped.
        try? await Task.sleep(for: .milliseconds(50))
        #expect(model.isUpdating)

        service.send(.location(Self.paris))
        #expect(await waitUntil { model.lastLocation == Self.paris })
    }

    @Test("If the service ends the stream, isUpdating becomes false")
    func streamEnds() async {
        let service = FakeLocationService(authorization: .whenInUse)
        let model = LocationModel(service: service)
        model.startUpdates()
        #expect(await waitUntil { service.activeUpdateCount == 1 })

        service.finishUpdates()

        #expect(await waitUntil { !model.isUpdating })
    }

    @Test("Releasing the model stops its updates")
    func releaseStopsUpdates() async {
        let service = FakeLocationService(authorization: .whenInUse)
        var model: LocationModel? = LocationModel(service: service)
        model?.startUpdates()
        #expect(await waitUntil { service.activeUpdateCount == 1 })

        model = nil

        #expect(await waitUntil { service.activeUpdateCount == 0 })
    }
}
