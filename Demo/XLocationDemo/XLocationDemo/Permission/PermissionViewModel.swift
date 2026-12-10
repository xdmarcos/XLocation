import Foundation
import Observation
import XLocation

@Observable
final class PermissionViewModel {
    struct RequestResult: Equatable {
        let level: AuthorizationLevel
        let before: LocationAuthorization
        let result: LocationAuthorization
        /// How long `requestAuthorization` waited before returning.
        let duration: Duration
    }

    private(set) var authorization: LocationAuthorization = .notDetermined
    private(set) var lastRequest: RequestResult?
    private(set) var isRequesting = false

    @ObservationIgnored private let service: any LocationService
    @ObservationIgnored private let log: EventLog

    init(service: any LocationService, log: EventLog) {
        self.service = service
        self.log = log
    }

    /// Follows the permission for as long as the calling task runs, e.g. a view's `.task`.
    func observeAuthorization() async {
        for await authorization in service.authorizationUpdates() where authorization != self.authorization {
            self.authorization = authorization
            log.add(.permission, "Permission is now \(authorization)")
        }
    }

    func request(_ level: AuthorizationLevel) async {
        guard isRequesting == false else { return }
        isRequesting = true
        defer { isRequesting = false }

        let before = await service.authorization()
        log.add(.permission, "requestAuthorization(\(level)) from \(before)…")

        let start = ContinuousClock.now
        let result = await service.requestAuthorization(level)
        let duration = ContinuousClock.now - start

        authorization = result
        lastRequest = RequestResult(level: level, before: before, result: result, duration: duration)
        log.add(.permission, "requestAuthorization(\(level)) → \(result) after \(duration.shortDescription)")
    }
}
