import Testing
import XLocation
@testable import XLocationDemo

@Suite(.timeLimit(.minutes(1)))
@MainActor
struct OneShotViewModelTests {
    @Test("A fix becomes a success outcome, using the chosen timeout")
    func success() async {
        let service = FakeLocationService(currentLocation: .success(Fixtures.paris))
        let viewModel = OneShotViewModel(service: service, log: EventLog())
        viewModel.timeout = .five

        await viewModel.fetch()

        guard case .success(let location, _) = viewModel.outcome else {
            Issue.record("Expected a success, got \(String(describing: viewModel.outcome))")
            return
        }
        #expect(location == Fixtures.paris)
        #expect(service.requestedTimeouts == [.seconds(5)])
        #expect(viewModel.isLoading == false)
    }

    @Test("An error becomes a failure outcome", arguments: [
        LocationError.authorizationDenied, .authorizationRestricted, .servicesDisabled, .locationUnavailable, .timeout,
    ])
    func failure(error: LocationError) async {
        let service = FakeLocationService(currentLocation: .failure(error))
        let viewModel = OneShotViewModel(service: service, log: EventLog())

        await viewModel.fetch()

        guard case .failure(let received, _) = viewModel.outcome else {
            Issue.record("Expected a failure, got \(String(describing: viewModel.outcome))")
            return
        }
        #expect(received == error)
    }
}
