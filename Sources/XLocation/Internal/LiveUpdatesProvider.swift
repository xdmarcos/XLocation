import CoreLocation

/// The source of raw location updates. The real one wraps `CLLocationUpdate.liveUpdates`;
/// tests use a fake.
protocol LiveUpdatesProvider: Sendable {
    /// Starts updates for this configuration. Updates stop when the consumer stops iterating
    /// or its task is cancelled.
    func updates(_ configuration: LocationUpdateConfiguration) -> AsyncThrowingStream<UpdateSnapshot, any Error>
}

/// The real provider, backed by `CLLocationUpdate.liveUpdates`.
struct CoreLocationLiveUpdatesProvider: LiveUpdatesProvider {
    func updates(_ configuration: LocationUpdateConfiguration) -> AsyncThrowingStream<UpdateSnapshot, any Error> {
        AsyncThrowingStream { continuation in
            #if os(iOS)
            // States the "when in use" goal while this stream runs, so updates also work in
            // apps that set NSLocationRequireExplicitServiceSession in their Info.plist.
            let session = CLServiceSession(authorization: .whenInUse)
            #endif

            let task = Task {
                Log.logger.info("Live updates started (\(configuration, privacy: .public))")
                do {
                    for try await update in CLLocationUpdate.liveUpdates(configuration.liveConfiguration) {
                        continuation.yield(UpdateSnapshot(update))
                    }
                    continuation.finish()
                } catch {
                    Log.logger.error("Live updates failed: \(error, privacy: .public)")
                    continuation.finish(throwing: error)
                }
            }

            continuation.onTermination = { _ in
                task.cancel()
                #if os(iOS)
                session.invalidate()
                #endif
                Log.logger.info("Live updates stopped")
            }
        }
    }
}
