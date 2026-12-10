import CoreLocation
import Observation
import XLocation

/// Runs location updates independently of any view, so they keep going across tabs
/// and in the background (with a background session).
@Observable
final class LiveUpdatesViewModel {
    enum Configuration: String, CaseIterable, Identifiable {
        case standard = "Default"
        case automotiveNavigation = "Automotive"
        case otherNavigation = "Other navigation"
        case fitness = "Fitness"
        case airborne = "Airborne"

        var id: Self { self }

        var value: LocationUpdateConfiguration {
            switch self {
            case .standard: .default
            case .automotiveNavigation: .automotiveNavigation
            case .otherNavigation: .otherNavigation
            case .fitness: .fitness
            case .airborne: .airborne
            }
        }
    }

    /// Changing it while updates run restarts them with the new configuration.
    var configuration: Configuration = .standard {
        didSet {
            if isRunning, configuration != oldValue { start() }
        }
    }

    private(set) var isRunning = false
    private(set) var lastLocation: CLLocation?
    private(set) var lastEvent: LocationEvent?
    private(set) var locationCount = 0

    /// The task consuming the current stream; internal so tests can wait for it.
    @ObservationIgnored private(set) var updatesTask: Task<Void, Never>?
    @ObservationIgnored private var run: UUID?
    @ObservationIgnored private let service: any LocationService
    @ObservationIgnored private let log: EventLog

    init(service: any LocationService, log: EventLog) {
        self.service = service
        self.log = log
    }

    deinit {
        updatesTask?.cancel()
    }

    /// Starts updates, or restarts them if they're running.
    func start() {
        updatesTask?.cancel()

        let run = UUID()
        self.run = run
        isRunning = true
        log.add(.live, "Started updates (\(configuration.rawValue))")

        let events = service.locationUpdates(configuration.value)
        updatesTask = Task { [weak self] in
            for await event in events {
                guard let self else { return }
                self.handle(event)
            }
            // Only a stream that ends by itself (not one that was replaced or stopped) ends the run.
            guard let self, self.run == run else { return }
            self.isRunning = false
            self.run = nil
            self.log.add(.live, "Updates stream ended")
        }
    }

    func stop() {
        guard isRunning else { return }
        updatesTask?.cancel()
        updatesTask = nil
        run = nil
        isRunning = false
        log.add(.live, "Stopped updates")
    }

    private func handle(_ event: LocationEvent) {
        lastEvent = event
        if case .location(let location) = event {
            lastLocation = location
            locationCount += 1
        }
        log.add(.live, event.summary)
    }
}
