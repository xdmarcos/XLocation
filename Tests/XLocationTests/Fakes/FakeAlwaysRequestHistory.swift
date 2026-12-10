@testable import XLocation

/// Keeps the "already asked for Always" flag in memory instead of `UserDefaults`.
@MainActor
final class FakeAlwaysRequestHistory: AlwaysRequestHistory {
    var hasAskedForAlways: Bool

    init(hasAskedForAlways: Bool = false) {
        self.hasAskedForAlways = hasAskedForAlways
    }
}
