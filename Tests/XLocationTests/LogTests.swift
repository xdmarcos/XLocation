import Testing
@testable import XLocation

// Serialized: these tests change the package-wide logging configuration.
@Suite("Logging", .serialized)
struct LogTests {
    @Test("Default category is XLocation")
    func defaultCategory() {
        #expect(Log.Configuration.default.category == "XLocation")
    }

    @Test("configure changes the subsystem and category")
    func configureChangesConfiguration() {
        let original = Log.configuration
        defer { Log.configure(original) }

        LocationLogging.configure(subsystem: "com.example.app", category: "Location")

        #expect(Log.configuration == .init(subsystem: "com.example.app", category: "Location"))
    }

    @Test("configure uses the default category when none is given")
    func configureDefaultCategory() {
        let original = Log.configuration
        defer { Log.configure(original) }

        LocationLogging.configure(subsystem: "com.example.app")

        #expect(Log.configuration.category == LocationLogging.defaultCategory)
    }
}
