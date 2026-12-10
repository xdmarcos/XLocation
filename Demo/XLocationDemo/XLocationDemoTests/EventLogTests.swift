import Foundation
import Testing
@testable import XLocationDemo

@MainActor
struct EventLogTests {
    @Test("add appends entries oldest first, with source and time")
    func addAppends() {
        let date = Date(timeIntervalSince1970: 1_000)
        let log = EventLog(now: { date })

        log.add(.live, "first")
        log.add(.oneShot, "second")

        #expect(log.entries.map(\.message) == ["first", "second"])
        #expect(log.entries.map(\.source) == [.live, .oneShot])
        #expect(log.entries.allSatisfy { $0.date == date })
    }

    @Test("Keeps only the newest entries once over the limit")
    func dropsOldest() {
        let log = EventLog(limit: 3)

        for index in 1...5 { log.add(.app, "\(index)") }

        #expect(log.entries.map(\.message) == ["3", "4", "5"])
    }

    @Test("clear removes everything")
    func clear() {
        let log = EventLog()
        log.add(.app, "entry")

        log.clear()

        #expect(log.entries.isEmpty)
    }

    @Test("exportText has one line per entry")
    func exportText() {
        let log = EventLog()
        log.add(.permission, "a")
        log.add(.live, "b")

        let lines = log.exportText.split(separator: "\n")

        #expect(lines.count == 2)
        #expect(lines[0].hasSuffix("[Permission] a"))
        #expect(lines[1].hasSuffix("[Live] b"))
    }
}
