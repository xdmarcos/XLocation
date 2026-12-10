#if os(iOS)
import SwiftUI

struct BackgroundSection: View {
    let viewModel: BackgroundViewModel

    var body: some View {
        Section {
            LabeledContent("Session", value: viewModel.isActive ? "On" : "Off")
            Button(viewModel.isActive ? "End background session" : "Start background session") {
                if viewModel.isActive {
                    viewModel.stop()
                } else {
                    Task { await viewModel.start() }
                }
            }
        } header: {
            Text("Background")
        } footer: {
            Text("While the session is on, updates keep arriving with the app in the background, and iOS shows the location indicator. Starting it also starts updates. If iOS relaunches the app, the session is restored.")
        }
    }
}
#endif
