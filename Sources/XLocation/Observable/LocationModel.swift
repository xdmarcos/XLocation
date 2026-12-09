import CoreLocation
import Observation

/// Observable location state for SwiftUI views that work with location directly.
///
/// For MVVM, prefer injecting a ``LocationService`` into your view model and awaiting it;
/// this model is a convenience on top of the same service.
///
/// ```swift
/// @State private var location = LocationModel()
///
/// var body: some View {
///     Text(location.lastLocation.map { "\($0.coordinate)" } ?? "Unknown")
///         .task { await location.requestAuthorization(.whenInUse); location.startUpdates() }
/// }
/// ```
@MainActor
@Observable
public final class LocationModel {
    /// The app's location permission. Starts as ``LocationAuthorization/notDetermined``
    /// and is updated from the service right after the model is created.
    public private(set) var authorization: LocationAuthorization = .notDetermined
    /// The most recent location from ``startUpdates(_:)``.
    public private(set) var lastLocation: CLLocation?
    /// The most recent event from ``startUpdates(_:)``, including non-location events such as ``LocationEvent/paused``.
    public private(set) var lastEvent: LocationEvent?
    /// Whether location updates are running.
    public private(set) var isUpdating = false

    @ObservationIgnored private let service: any LocationService
    @ObservationIgnored private var authorizationTask: Task<Void, Never>?
    /// Internal (not private) so tests can wait for a replaced run to finish.
    @ObservationIgnored private(set) var updatesTask: Task<Void, Never>?
    @ObservationIgnored private var updatesRun: UUID?

    public init(service: any LocationService = CoreLocationService()) {
        self.service = service
        let updates = service.authorizationUpdates()
        authorizationTask = Task { [weak self] in
            for await authorization in updates {
                guard let self else { return }
                self.authorization = authorization
            }
        }
    }

    deinit {
        authorizationTask?.cancel()
        updatesTask?.cancel()
    }

    /// Asks for location permission and updates ``authorization`` with the answer.
    public func requestAuthorization(_ level: AuthorizationLevel) async {
        authorization = await service.requestAuthorization(level)
    }

    /// Starts location updates. If they're already running, restarts them with this configuration.
    public func startUpdates(_ configuration: LocationUpdateConfiguration = .default) {
        updatesTask?.cancel()

        let run = UUID()
        updatesRun = run
        isUpdating = true

        let events = service.locationUpdates(configuration)
        updatesTask = Task { [weak self] in
            for await event in events {
                guard let self else { return }
                self.lastEvent = event
                if case .location(let location) = event {
                    self.lastLocation = location
                }
            }
            // The stream ended on its own (or this run was replaced or stopped).
            guard let self, self.updatesRun == run else { return }
            self.isUpdating = false
            self.updatesRun = nil
        }
    }

    /// Stops location updates. ``lastLocation`` and ``lastEvent`` keep their values.
    public func stopUpdates() {
        updatesTask?.cancel()
        updatesTask = nil
        updatesRun = nil
        isUpdating = false
    }
}
