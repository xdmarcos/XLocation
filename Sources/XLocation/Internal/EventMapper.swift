/// Turns one Core Location update into the events the public stream sends.
enum EventMapper {
    /// The events for one update, in the order to send them.
    ///
    /// Rules, first match wins:
    /// 1. Location Services off for the device → `.servicesDisabled`
    /// 2. Restricted → `.authorizationRestricted`
    /// 3. Denied → `.authorizationDenied`
    /// 4. Permission prompt showing → `.authorizationRequestInProgress`
    /// 5. A location is present → `.location`, then `.paused` if the update is also stationary
    /// 6. Stationary without a location → `.paused`
    /// 7. Anything else → `.unavailable`
    static func events(for update: UpdateSnapshot) -> [LocationEvent] {
        if update.authorizationDeniedGlobally { return [.servicesDisabled] }
        if update.authorizationRestricted { return [.authorizationRestricted] }
        if update.authorizationDenied { return [.authorizationDenied] }
        if update.authorizationRequestInProgress { return [.authorizationRequestInProgress] }

        if let location = update.location {
            return update.stationary ? [.location(location), .paused] : [.location(location)]
        }
        return update.stationary ? [.paused] : [.unavailable]
    }
}
