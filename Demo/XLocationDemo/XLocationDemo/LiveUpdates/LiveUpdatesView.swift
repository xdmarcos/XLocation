import MapKit
import SwiftUI
import XLocation

struct LiveUpdatesView: View {
    @Bindable var viewModel: LiveUpdatesViewModel
    #if os(iOS)
    let background: BackgroundViewModel
    #endif

    @State private var camera: MapCameraPosition = .automatic

    var body: some View {
        Form {
            Section {
                Map(position: $camera) {
                    if let location = viewModel.lastLocation {
                        MapCircle(center: location.coordinate, radius: max(location.horizontalAccuracy, 5))
                            .foregroundStyle(.tint.opacity(0.2))
                        Marker("Last fix", coordinate: location.coordinate)
                    }
                }
                .frame(height: 240)
                .listRowInsets(EdgeInsets())
            }

            Section("Updates") {
                Picker("Configuration", selection: $viewModel.configuration) {
                    ForEach(LiveUpdatesViewModel.Configuration.allCases) { configuration in
                        Text(configuration.rawValue).tag(configuration)
                    }
                }
                Button(viewModel.isRunning ? "Stop updates" : "Start updates") {
                    if viewModel.isRunning {
                        viewModel.stop()
                    } else {
                        viewModel.start()
                    }
                }
            }

            Section("Latest") {
                LabeledContent("Last event", value: viewModel.lastEvent?.summary ?? "—")
                LabeledContent("Fixes received", value: viewModel.locationCount.formatted())
                if let location = viewModel.lastLocation {
                    LabeledContent("Location", value: location.shortDescription)
                    LabeledContent("Altitude", value: "\(location.altitude.formatted(.number.precision(.fractionLength(0)))) m")
                    LabeledContent("Speed", value: location.speed >= 0 ? "\(location.speed.formatted(.number.precision(.fractionLength(1)))) m/s" : "—")
                    LabeledContent("Time", value: location.timestamp.formatted(date: .omitted, time: .standard))
                }
            }

            #if os(iOS)
            BackgroundSection(viewModel: background)
            #endif
        }
        .formStyle(.grouped)
        .onChange(of: viewModel.lastLocation) { _, location in
            guard let location else { return }
            camera = .region(MKCoordinateRegion(center: location.coordinate, latitudinalMeters: 600, longitudinalMeters: 600))
        }
    }
}
