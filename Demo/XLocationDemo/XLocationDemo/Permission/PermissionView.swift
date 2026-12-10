import SwiftUI
import XLocation

struct PermissionView: View {
    let viewModel: PermissionViewModel

    @Environment(\.openURL) private var openURL

    var body: some View {
        Form {
            Section("Current") {
                LabeledContent("Permission") {
                    Text(viewModel.authorization.description)
                        .monospaced()
                }
            }

            Section {
                Button("Request When In Use") {
                    Task { await viewModel.request(.whenInUse) }
                }
                Button("Request Always") {
                    Task { await viewModel.request(.always) }
                }
                if viewModel.isRequesting {
                    LabeledContent("Waiting for the answer…") {
                        ProgressView()
                    }
                }
            } header: {
                Text("Request")
            } footer: {
                Text("iOS shows the upgrade to Always only once. The duration below shows how long requestAuthorization waited.")
            }
            .disabled(viewModel.isRequesting)

            if let request = viewModel.lastRequest {
                Section("Last request") {
                    LabeledContent("Level", value: request.level.description)
                    LabeledContent("Before", value: request.before.description)
                    LabeledContent("Result", value: request.result.description)
                    LabeledContent("Took", value: request.duration.shortDescription)
                }
            }

            #if os(iOS)
            Section {
                Button("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        openURL(url)
                    }
                }
            } footer: {
                Text("Change the permission in Settings to check that the app follows it.")
            }
            #endif
        }
        .formStyle(.grouped)
        .task { await viewModel.observeAuthorization() }
    }
}
