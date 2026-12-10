import SwiftUI
import XLocation

@main
struct XLocationDemoApp: App {
    @State private var log: EventLog
    @State private var permission: PermissionViewModel
    @State private var live: LiveUpdatesViewModel
    @State private var oneShot: OneShotViewModel
    @State private var model: LocationModel
    #if os(iOS)
    @State private var background: BackgroundViewModel
    #endif

    init() {
        LocationLogging.configure(subsystem: "dev.xdmgz.XLocationDemo")

        // One service for the whole app, shared by every screen.
        let service = CoreLocationService()
        let log = EventLog()
        let live = LiveUpdatesViewModel(service: service, log: log)

        _log = State(initialValue: log)
        _permission = State(initialValue: PermissionViewModel(service: service, log: log))
        _live = State(initialValue: live)
        _oneShot = State(initialValue: OneShotViewModel(service: service, log: log))
        _model = State(initialValue: LocationModel(service: service))

        log.add(.app, "Launched")

        #if os(iOS)
        let background = BackgroundViewModel(service: service, live: live, log: log)
        _background = State(initialValue: background)
        // If iOS relaunched the app for location, the session must be started again right away.
        Task { await background.restoreIfNeeded() }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            #if os(iOS)
            RootView(log: log, permission: permission, live: live, oneShot: oneShot, model: model, background: background)
            #else
            RootView(log: log, permission: permission, live: live, oneShot: oneShot, model: model)
            #endif
        }
    }
}
