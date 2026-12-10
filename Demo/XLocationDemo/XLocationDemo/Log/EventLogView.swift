import SwiftUI

struct EventLogView: View {
    let log: EventLog

    var body: some View {
        List(log.entries.reversed()) { entry in
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(entry.date.formatted(.dateTime.hour().minute().second()))
                        .monospacedDigit()
                    Text(entry.source.rawValue)
                        .foregroundStyle(.secondary)
                }
                .font(.caption)
                Text(entry.message)
                    .font(.callout)
                    .textSelection(.enabled)
            }
        }
        .overlay {
            if log.entries.isEmpty {
                ContentUnavailableView("No events yet", systemImage: "list.bullet.rectangle")
            }
        }
        .toolbar {
            ToolbarItemGroup {
                ShareLink(item: log.exportText)
                    .disabled(log.entries.isEmpty)
                Button("Clear", systemImage: "trash") {
                    log.clear()
                }
                .disabled(log.entries.isEmpty)
            }
        }
    }
}
