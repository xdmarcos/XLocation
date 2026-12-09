#if os(iOS)
import CoreLocation
import Synchronization

/// A ``LocationService`` that can keep receiving location updates in the background.
///
/// Requirements in the host app:
/// - The `location` background mode (`UIBackgroundModes` in Info.plist).
/// - Start the session while the app is in the foreground.
/// - If the system relaunches the app in the background, start the session again right
///   away, for example in `application(_:didFinishLaunchingWithOptions:)`.
public protocol BackgroundLocationService: LocationService {
    /// Starts a background activity session. While it's active, location updates keep
    /// arriving in the background and iOS shows the location indicator.
    /// Keep the returned session; call ``BackgroundLocationSession/invalidate()`` (or release it) to end it.
    func beginBackgroundActivity() async -> BackgroundLocationSession
}

/// An active background location session. It ends when you call ``invalidate()``
/// or when the last reference to it goes away.
public final class BackgroundLocationSession: Sendable {
    private let handle: any BackgroundActivityHandle
    private let isActive = Mutex(true)

    init(handle: any BackgroundActivityHandle) {
        self.handle = handle
    }

    /// Ends the session. Calling it again does nothing.
    public func invalidate() {
        let wasActive = isActive.withLock { active in
            defer { active = false }
            return active
        }
        guard wasActive else { return }
        handle.invalidate()
        Log.logger.info("Background activity session ended")
    }

    deinit {
        invalidate()
    }
}

/// The Core Location object behind a ``BackgroundLocationSession``; tests use a fake.
protocol BackgroundActivityHandle: Sendable {
    func invalidate()
}

extension CLBackgroundActivitySession: BackgroundActivityHandle {}

extension CoreLocationService: BackgroundLocationService {
    public func beginBackgroundActivity() async -> BackgroundLocationSession {
        Log.logger.info("Background activity session started")
        return BackgroundLocationSession(handle: makeBackgroundActivity())
    }
}
#endif
