#if os(iOS)
import Foundation
import Observation
import XLocation

/// Keeps location updates running in the background with a `BackgroundLocationSession`.
@Observable
final class BackgroundViewModel {
    static let activeKey = "backgroundSessionActive"

    private(set) var isActive = false

    @ObservationIgnored private var session: BackgroundLocationSession?
    @ObservationIgnored private let service: any BackgroundLocationService
    @ObservationIgnored private let live: LiveUpdatesViewModel
    @ObservationIgnored private let log: EventLog
    @ObservationIgnored private let defaults: UserDefaults

    init(service: any BackgroundLocationService, live: LiveUpdatesViewModel, log: EventLog, defaults: UserDefaults = .standard) {
        self.service = service
        self.live = live
        self.log = log
        self.defaults = defaults
    }

    /// Starts a background session, and location updates if they aren't running.
    func start() async {
        guard isActive == false else { return }
        session = await service.beginBackgroundActivity()
        isActive = true
        defaults.set(true, forKey: Self.activeKey)
        log.add(.background, "Background session started")
        if live.isRunning == false { live.start() }
    }

    func stop() {
        guard isActive else { return }
        session?.invalidate()
        session = nil
        isActive = false
        defaults.set(false, forKey: Self.activeKey)
        log.add(.background, "Background session ended")
    }

    /// If the app was (re)launched while a session was on, starts it again right away,
    /// as Core Location requires after a background relaunch.
    func restoreIfNeeded() async {
        guard defaults.bool(forKey: Self.activeKey) else { return }
        log.add(.background, "Launched with a background session on; restoring it")
        await start()
    }
}
#endif
