import Foundation
import os
import Synchronization

/// Configures how XLocation writes to the unified logging system.
///
/// By default, logs use the host app's bundle identifier as the subsystem and
/// `XLocation` as the category. Coordinates are always logged as private.
public enum LocationLogging {
    /// The category used unless you configure another one.
    public static let defaultCategory = "XLocation"

    /// Sets the subsystem and category for all XLocation logs written from now on.
    public static func configure(subsystem: String, category: String = defaultCategory) {
        Log.configure(.init(subsystem: subsystem, category: category))
    }
}

/// The package's internal logger.
enum Log {
    struct Configuration: Sendable, Equatable {
        var subsystem: String
        var category: String

        static var `default`: Self {
            .init(subsystem: Bundle.main.bundleIdentifier ?? "XLocation",
                  category: LocationLogging.defaultCategory)
        }
    }

    private struct State {
        var configuration: Configuration
        var logger: Logger

        init(_ configuration: Configuration) {
            self.configuration = configuration
            self.logger = Logger(subsystem: configuration.subsystem, category: configuration.category)
        }
    }

    private static let state = Mutex(State(.default))

    /// The logger to write to. Read it for each message, so configuration changes apply.
    static var logger: Logger {
        state.withLock { $0.logger }
    }

    static var configuration: Configuration {
        state.withLock { $0.configuration }
    }

    static func configure(_ configuration: Configuration) {
        state.withLock { $0 = State(configuration) }
    }
}
