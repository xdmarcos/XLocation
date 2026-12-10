import SwiftUI
import XLocation

struct OneShotView: View {
    @Bindable var viewModel: OneShotViewModel

    var body: some View {
        Form {
            Section {
                Picker("Timeout", selection: $viewModel.timeout) {
                    ForEach(OneShotViewModel.Timeout.allCases) { timeout in
                        Text(timeout.label).tag(timeout)
                    }
                }
                .pickerStyle(.segmented)

                Button("Get current location") {
                    Task { await viewModel.fetch() }
                }
                .disabled(viewModel.isLoading)

                if viewModel.isLoading {
                    LabeledContent("Waiting for a fix…") {
                        ProgressView()
                    }
                }
            } footer: {
                Text("Calls currentLocation(timeout:): the first fix from live updates, which then stop.")
            }

            switch viewModel.outcome {
            case .success(let location, let took):
                Section("Result") {
                    LabeledContent("Location", value: location.shortDescription)
                    LabeledContent("Took", value: took.shortDescription)
                }
            case .failure(let error, let took):
                Section("Result") {
                    LabeledContent("Error", value: error.description)
                    LabeledContent("Took", value: took.shortDescription)
                }
            case nil:
                EmptyView()
            }
        }
        .formStyle(.grouped)
    }
}
