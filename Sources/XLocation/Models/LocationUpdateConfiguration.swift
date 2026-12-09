import CoreLocation

/// The kind of activity location updates are for. Core Location uses it to tune
/// accuracy, power use and when to pause updates.
public struct LocationUpdateConfiguration: Sendable, Hashable, CustomStringConvertible {
    enum Kind: Sendable, Hashable {
        case `default`, automotiveNavigation, otherNavigation, fitness, airborne
    }

    let kind: Kind

    /// General-purpose updates.
    public static let `default` = Self(kind: .default)
    /// Turn-by-turn navigation in a vehicle.
    public static let automotiveNavigation = Self(kind: .automotiveNavigation)
    /// Navigation that isn't in a vehicle, such as walking or cycling directions.
    public static let otherNavigation = Self(kind: .otherNavigation)
    /// Fitness activities such as runs and walks.
    public static let fitness = Self(kind: .fitness)
    /// Flight, where altitude changes quickly.
    public static let airborne = Self(kind: .airborne)

    public var description: String { "\(kind)" }

    /// The matching Core Location configuration.
    var liveConfiguration: CLLocationUpdate.LiveConfiguration {
        switch kind {
        case .default: .default
        case .automotiveNavigation: .automotiveNavigation
        case .otherNavigation: .otherNavigation
        case .fitness: .fitness
        case .airborne: .airborne
        }
    }
}
