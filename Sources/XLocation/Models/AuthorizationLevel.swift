/// The level of location access to request.
public enum AuthorizationLevel: Sendable, Hashable, CustomStringConvertible {
    /// Access while the app is in use. Requires `NSLocationWhenInUseUsageDescription` in Info.plist.
    case whenInUse
    /// Access at any time, including in the background. Requires
    /// `NSLocationAlwaysAndWhenInUseUsageDescription` in Info.plist.
    case always

    public var description: String {
        switch self {
        case .whenInUse: "whenInUse"
        case .always: "always"
        }
    }
}
