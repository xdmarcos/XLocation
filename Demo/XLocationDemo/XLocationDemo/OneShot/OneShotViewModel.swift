import CoreLocation
import Observation
import XLocation

@Observable
final class OneShotViewModel {
    enum Timeout: Int, CaseIterable, Identifiable {
        case five = 5, ten = 10, thirty = 30

        var id: Self { self }
        var duration: Duration { .seconds(rawValue) }
        var label: String { "\(rawValue) s" }
    }

    enum Outcome: Equatable {
        case success(CLLocation, took: Duration)
        case failure(LocationError, took: Duration)
    }

    var timeout: Timeout = .ten
    private(set) var isLoading = false
    private(set) var outcome: Outcome?

    @ObservationIgnored private let service: any LocationService
    @ObservationIgnored private let log: EventLog

    init(service: any LocationService, log: EventLog) {
        self.service = service
        self.log = log
    }

    func fetch() async {
        guard isLoading == false else { return }
        isLoading = true
        defer { isLoading = false }

        log.add(.oneShot, "currentLocation(timeout: \(timeout.label))…")
        let start = ContinuousClock.now
        do {
            let location = try await service.currentLocation(timeout: timeout.duration)
            let took = ContinuousClock.now - start
            outcome = .success(location, took: took)
            log.add(.oneShot, "→ \(location.shortDescription) after \(took.shortDescription)")
        } catch {
            let took = ContinuousClock.now - start
            outcome = .failure(error, took: took)
            log.add(.oneShot, "→ \(error) after \(took.shortDescription)")
        }
    }
}
