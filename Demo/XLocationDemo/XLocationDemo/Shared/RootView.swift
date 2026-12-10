import SwiftUI
import XLocation

struct RootView: View {
    let log: EventLog
    let permission: PermissionViewModel
    let live: LiveUpdatesViewModel
    let oneShot: OneShotViewModel
    let model: LocationModel
    #if os(iOS)
    let background: BackgroundViewModel
    #endif

    var body: some View {
        TabView {
            Tab("Permission", systemImage: "lock.shield") {
                NavigationStack {
                    PermissionView(viewModel: permission)
                        .navigationTitle("Permission")
                }
            }
            Tab("Live", systemImage: "location.fill") {
                NavigationStack {
                    #if os(iOS)
                    LiveUpdatesView(viewModel: live, background: background)
                        .navigationTitle("Live updates")
                    #else
                    LiveUpdatesView(viewModel: live)
                        .navigationTitle("Live updates")
                    #endif
                }
            }
            Tab("One-shot", systemImage: "scope") {
                NavigationStack {
                    OneShotView(viewModel: oneShot)
                        .navigationTitle("Current location")
                }
            }
            Tab("Model", systemImage: "square.stack.3d.up") {
                NavigationStack {
                    LocationModelView(model: model)
                        .navigationTitle("LocationModel")
                }
            }
            Tab("Log", systemImage: "list.bullet.rectangle") {
                NavigationStack {
                    EventLogView(log: log)
                        .navigationTitle("Log")
                }
            }
        }
    }
}
