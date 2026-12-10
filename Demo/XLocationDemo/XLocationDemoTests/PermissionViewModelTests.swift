import Testing
import XLocation
@testable import XLocationDemo

@Suite(.timeLimit(.minutes(1)))
@MainActor
struct PermissionViewModelTests {
    let log = EventLog()

    @Test("observeAuthorization follows the service's permission")
    func observesAuthorization() async {
        let service = FakeLocationService(authorization: .whenInUse)
        let viewModel = PermissionViewModel(service: service, log: log)
        let observing = Task { await viewModel.observeAuthorization() }
        defer { observing.cancel() }

        #expect(await waitUntil { viewModel.authorization == .whenInUse })
        service.changeAuthorization(to: .denied)
        #expect(await waitUntil { viewModel.authorization == .denied })
    }

    @Test("request stores the answer, the previous permission and logs both steps", arguments: [
        (AuthorizationLevel.whenInUse, LocationAuthorization.whenInUse),
        (.always, .always),
        (.whenInUse, .denied),
    ])
    func request(level: AuthorizationLevel, answer: LocationAuthorization) async throws {
        let service = FakeLocationService(authorization: .notDetermined, requestAnswer: answer)
        let viewModel = PermissionViewModel(service: service, log: log)

        await viewModel.request(level)

        let request = try #require(viewModel.lastRequest)
        #expect(request.level == level)
        #expect(request.before == .notDetermined)
        #expect(request.result == answer)
        #expect(viewModel.authorization == answer)
        #expect(viewModel.isRequesting == false)
        #expect(service.requestedLevels == [level])
        #expect(log.entries.count == 2)
    }
}
