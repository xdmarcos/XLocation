import Foundation
import Observation

/// A timestamped record of everything the demo does, shown in the Log tab and shareable as text.
@Observable
final class EventLog {
    enum Source: String, CaseIterable {
        case app = "App"
        case permission = "Permission"
        case live = "Live"
        case oneShot = "One-shot"
        case background = "Background"
    }

    struct Entry: Identifiable, Equatable {
        let id = UUID()
        let date: Date
        let source: Source
        let message: String
    }

    /// Oldest first.
    private(set) var entries: [Entry] = []

    @ObservationIgnored private let limit: Int
    @ObservationIgnored private let now: () -> Date

    init(limit: Int = 1_000, now: @escaping () -> Date = Date.init) {
        self.limit = limit
        self.now = now
    }

    func add(_ source: Source, _ message: String) {
        entries.append(Entry(date: now(), source: source, message: message))
        if entries.count > limit {
            entries.removeFirst(entries.count - limit)
        }
    }

    func clear() {
        entries.removeAll()
    }

    /// One line per entry, for sharing from a device.
    var exportText: String {
        entries
            .map { "\($0.date.formatted(.iso8601.time(includingFractionalSeconds: true))) [\($0.source.rawValue)] \($0.message)" }
            .joined(separator: "\n")
    }
}
