import SwiftUI
import XLocation

/// Uses `LocationModel` directly, with no view model of its own.
struct LocationModelView: View {
    let model: LocationModel

    var body: some View {
        Form {
            Section {
                LabeledContent("Permission", value: model.authorization.description)
                LabeledContent("Updating", value: model.isUpdating ? "Yes" : "No")
                LabeledContent("Last event", value: model.lastEvent?.summary ?? "—")
                LabeledContent("Last location", value: model.lastLocation?.shortDescription ?? "—")
            } header: {
                Text("State")
            } footer: {
                Text("This screen uses LocationModel, the @Observable wrapper, with the same CoreLocationService as the other tabs.")
            }

            Section {
                Button("Request When In Use") {
                    Task { await model.requestAuthorization(.whenInUse) }
                }
                Button(model.isUpdating ? "Stop updates" : "Start updates") {
                    if model.isUpdating {
                        model.stopUpdates()
                    } else {
                        model.startUpdates()
                    }
                }
            }
        }
        .formStyle(.grouped)
    }
}
