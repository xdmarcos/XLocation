import Testing
import XLocation
@testable import XLocationDemo

@Suite(.timeLimit(.minutes(1)))
@MainActor
struct LiveUpdatesViewModelTests {
    let service = FakeLocationService(authorization: .whenInUse)
    let log = EventLog()

    func makeViewModel() -> LiveUpdatesViewModel {
        LiveUpdatesViewModel(service: service, log: log)
    }

    @Test("start receives events; lastLocation and the fix count follow location events")
    func startReceivesEvents() async {
        let viewModel = makeViewModel()

        viewModel.start()
        #expect(viewModel.isRunning)
        #expect(service.startedConfigurations == [.default])

        service.send(.location(Fixtures.madrid))
        service.send(.paused)

        #expect(await waitUntil { viewModel.lastEvent == .paused })
        #expect(viewModel.lastLocation == Fixtures.madrid)
        #expect(viewModel.locationCount == 1)
    }

    @Test("stop ends the service's stream and keeps the last values")
    func stop() async {
        let viewModel = makeViewModel()
        viewModel.start()
        service.send(.location(Fixtures.madrid))
        #expect(await waitUntil { viewModel.lastLocation == Fixtures.madrid })

        viewModel.stop()

        #expect(viewModel.isRunning == false)
        #expect(await waitUntil { service.activeUpdateCount == 0 })
        #expect(viewModel.lastLocation == Fixtures.madrid)
    }

    @Test("Changing the configuration while running restarts with the new one")
    func configurationChangeRestarts() async throws {
        let viewModel = makeViewModel()
        viewModel.start()
        let replaced = try #require(viewModel.updatesTask)

        viewModel.configuration = .fitness
        await replaced.value

        #expect(viewModel.isRunning)
        #expect(service.startedConfigurations == [.default, .fitness])
        #expect(await waitUntil { service.activeUpdateCount == 1 })
    }

    @Test("Changing the configuration while stopped doesn't start updates")
    func configurationChangeWhileStopped() {
        let viewModel = makeViewModel()

        viewModel.configuration = .automotiveNavigation

        #expect(viewModel.isRunning == false)
        #expect(service.startedConfigurations.isEmpty)
    }

    @Test("If the service ends the stream, isRunning becomes false")
    func streamEnds() async throws {
        let viewModel = makeViewModel()
        viewModel.start()
        let task = try #require(viewModel.updatesTask)

        service.finishUpdates()
        await task.value

        #expect(viewModel.isRunning == false)
    }
}
