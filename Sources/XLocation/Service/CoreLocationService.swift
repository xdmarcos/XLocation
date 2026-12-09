import CoreLocation

/// The ``LocationService`` backed by Core Location.
///
/// Create it on the main actor (for example in your app's composition root or a
/// `@MainActor` view model) and share one instance; its methods can then be called from anywhere.
@MainActor
public final class CoreLocationService: LocationService {
    private let authorizationProvider: any AuthorizationProvider
    private let updatesProvider: any LiveUpdatesProvider
    private let promptObserver: (any PromptObserver)?
    private let promptTiming: PromptTiming

    #if os(iOS)
    /// Creates the Core Location background session; tests replace it with a fake.
    var makeBackgroundActivity: () -> any BackgroundActivityHandle = { CLBackgroundActivitySession() }
    #endif

    public convenience init() {
        #if os(iOS)
        let promptObserver: (any PromptObserver)? = ApplicationPromptObserver()
        #else
        let promptObserver: (any PromptObserver)? = nil
        #endif
        self.init(
            authorizationProvider: CoreLocationAuthorizationProvider(),
            updatesProvider: CoreLocationLiveUpdatesProvider(),
            promptObserver: promptObserver
        )
    }

    init(
        authorizationProvider: any AuthorizationProvider,
        updatesProvider: any LiveUpdatesProvider,
        promptObserver: (any PromptObserver)?,
        promptTiming: PromptTiming = .standard
    ) {
        self.authorizationProvider = authorizationProvider
        self.updatesProvider = updatesProvider
        self.promptObserver = promptObserver
        self.promptTiming = promptTiming
    }

    // MARK: Authorization

    public func authorization() async -> LocationAuthorization {
        authorizationProvider.authorization
    }

    public nonisolated func authorizationUpdates() -> AsyncStream<LocationAuthorization> {
        let provider = authorizationProvider
        return AsyncStream { continuation in
            let task = Task { @MainActor in
                for await authorization in provider.authorizationUpdates() {
                    continuation.yield(authorization)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public func requestAuthorization(_ level: AuthorizationLevel) async -> LocationAuthorization {
        let current = authorizationProvider.authorization

        if current.satisfies(level) { return current }
        switch current {
        case .denied, .restricted:
            Log.logger.info("Not requesting \(level, privacy: .public) authorization: \(current, privacy: .public)")
            return current
        case .notDetermined, .whenInUse, .always:
            break
        }

        // Subscribe before asking, so no change or prompt event can be missed.
        let changes = authorizationProvider.authorizationUpdates()
        let prompts = promptObserver?.promptEvents()

        switch level {
        case .whenInUse: authorizationProvider.requestWhenInUse()
        case .always: authorizationProvider.requestAlways()
        }

        let result = await answer(after: current, changes: changes, prompts: prompts)
        Log.logger.info("Authorization request for \(level, privacy: .public) finished: \(result, privacy: .public)")
        return result
    }

    private enum RequestSignal: Sendable {
        case changed(LocationAuthorization)
        case prompt(PromptEvent)
        case appearanceTimeout
        case dismissalGraceEnded
    }

    /// Waits for the outcome of a permission request.
    ///
    /// - A change arrives: that's the answer.
    /// - No prompt observer (macOS): only a change ends the wait.
    /// - No prompt appears in time: the system didn't ask, so the permission stays as it is.
    /// - A prompt appears and closes: wait briefly for the change, then return what's current.
    /// - The calling task is cancelled: return what's current.
    private func answer(
        after current: LocationAuthorization,
        changes: AsyncStream<LocationAuthorization>,
        prompts: AsyncStream<PromptEvent>?
    ) async -> LocationAuthorization {
        let (signals, signal) = AsyncStream.makeStream(of: RequestSignal.self)
        var tasks: [Task<Void, Never>] = []
        defer {
            tasks.forEach { $0.cancel() }
            signal.finish()
        }

        tasks.append(Task {
            for await authorization in changes where authorization != current {
                signal.yield(.changed(authorization))
                return
            }
        })

        if let prompts {
            let timing = promptTiming
            tasks.append(Task {
                for await event in prompts { signal.yield(.prompt(event)) }
            })
            tasks.append(Task {
                guard (try? await Task.sleep(for: timing.appearanceTimeout)) != nil else { return }
                signal.yield(.appearanceTimeout)
            })
        }

        var promptShown = false
        for await next in signals {
            switch next {
            case .changed(let authorization):
                return authorization
            case .prompt(.appeared):
                promptShown = true
            case .prompt(.dismissed):
                guard promptShown else { continue }
                let grace = promptTiming.dismissalGrace
                tasks.append(Task {
                    guard (try? await Task.sleep(for: grace)) != nil else { return }
                    signal.yield(.dismissalGraceEnded)
                })
            case .appearanceTimeout:
                if !promptShown {
                    Log.logger.info("No permission prompt appeared")
                    return authorizationProvider.authorization
                }
            case .dismissalGraceEnded:
                return authorizationProvider.authorization
            }
        }
        // The calling task was cancelled.
        return authorizationProvider.authorization
    }

    // MARK: Location

    public nonisolated func locationUpdates(_ configuration: LocationUpdateConfiguration) -> AsyncStream<LocationEvent> {
        let provider = updatesProvider
        return AsyncStream { continuation in
            let task = Task {
                do {
                    for try await update in provider.updates(configuration) {
                        for event in EventMapper.events(for: update) {
                            continuation.yield(event)
                        }
                    }
                } catch {
                    // Core Location ended the updates on its own, which is rare.
                    continuation.yield(.unavailable)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public nonisolated func currentLocation(timeout: Duration) async throws(LocationError) -> CLLocation {
        let provider = updatesProvider

        let result = await withTaskGroup(of: Result<CLLocation, LocationError>?.self) { group in
            group.addTask {
                do {
                    for try await update in provider.updates(.default) {
                        for event in EventMapper.events(for: update) {
                            switch event {
                            case .location(let location): return .success(location)
                            case .authorizationDenied: return .failure(.authorizationDenied)
                            case .authorizationRestricted: return .failure(.authorizationRestricted)
                            case .servicesDisabled: return .failure(.servicesDisabled)
                            case .authorizationRequestInProgress, .paused, .unavailable: continue
                            }
                        }
                    }
                } catch {}
                return .failure(.locationUnavailable)
            }
            group.addTask {
                guard (try? await Task.sleep(for: timeout)) != nil else { return nil }
                return .failure(.timeout)
            }

            let first = await group.next() ?? nil
            group.cancelAll()
            return first ?? .failure(.locationUnavailable)
        }

        switch result {
        case .success(let location):
            Log.logger.info("Current location: \(location.coordinate.latitude, privacy: .private), \(location.coordinate.longitude, privacy: .private)")
        case .failure(let error):
            Log.logger.error("Current location failed: \(error, privacy: .public)")
        }
        return try result.get()
    }
}
