# XLocation refactor plan

Status: **implemented** (2026-12-09). All steps done; see the git history for one commit per step.

## Goals and decisions

| Topic | Decision |
|---|---|
| Platforms | iOS 18.6 and macOS 15.6 only (tvOS and watchOS dropped) |
| Language | Swift 6 language mode, swift-tools 6.0 |
| Existing callers | Breaking changes are fine; the migration list below is used to update dependent apps |
| API layers | A `Sendable` `LocationService` protocol with an async implementation (awaited from MVVM view models, mockable), plus a separate `@Observable` wrapper for SwiftUI-heavy apps |
| Updates stream | A non-throwing stream of a `LocationEvent` enum that ends only when the consumer is cancelled |
| Features | Continuous updates, one-shot current location, "Always" authorization (upgrade from "When In Use"), background updates |
| Location type | `CLLocation`, used directly |
| Tests | Swift Testing, with fakes in place of Core Location |
| macOS limits | Background updates are iOS-only; on macOS, permission handling works without `CLServiceSession` |
| Stopping updates | No `stop()` on the service: cancel the consuming task. `LocationModel` keeps start/stop for SwiftUI |
| `currentLocation` timeout | 10 seconds by default |

## 0. SDK facts that shaped the plan

| API | iOS 18.6 | macOS 15.6 | Effect on the plan |
|---|---|---|---|
| `CLLocationUpdate.liveUpdates()` and its diagnostics (`stationary`, `authorizationDenied`, `locationUnavailable`, `accuracyLimited`, …) | ✅ | ✅ | The core of the updates stream on both platforms |
| `CLServiceSession` | ✅ | ❌ not available | Permission requests go through `CLLocationManager` and its delegate on both platforms; `CLServiceSession` is used on iOS only, while updates are running |
| `CLBackgroundActivitySession` | ✅ | ❌ not available | The background-updates API is iOS-only (`@available(macOS, unavailable)`) |
| `requestAlwaysAuthorization()` | ✅ | ✅ | "Always" permission works on both platforms |

`CLLocation` is `Sendable`: confirmed in step 1 by a compile-time check in `SmokeTests` (Swift 6 mode, iOS 18.6 simulator and macOS).

Note: SwiftPM's `platforms` only sets *minimum* versions; it can't forbid other platforms. Listing only iOS and macOS means those are the supported platforms, and building for tvOS, watchOS or visionOS isn't supported or tested.

## 1. Target architecture

```
App ViewModel (MVVM) ──await──▶ LocationService (public protocol, Sendable)   ◀── mock in your app
SwiftUI-heavy app ──────────▶ LocationModel (@Observable, @MainActor) ─uses─▶ LocationService
                                         │
                         CoreLocationService (public, @MainActor final class)
                           │                          │
           AuthorizationProvider (internal)   LiveUpdatesProvider (internal)     ◀── faked in tests
           CLLocationManager + delegate        CLLocationUpdate.liveUpdates
           → async results                     → UpdateSnapshot → LocationEvent (EventMapper)
```

- **`LocationService`**: the API view models await, and the type an app's tests mock.
- **`CoreLocationService`**: the real implementation. Main-actor-bound, because `CLLocationManager` must live on a thread with a run loop.
- **Internal providers**: a thin layer over Core Location so tests can use fakes (`CLLocationUpdate` can't be created in tests). `UpdateSnapshot` is a plain struct holding a copy of an update's location and diagnostic flags; all decision logic works on it, so it can be tested.

## 2. Public API (draft signatures)

```swift
// Models
public enum LocationAuthorization: Sendable, Equatable {
    case notDetermined, restricted, denied, whenInUse, always
}
public enum AuthorizationLevel: Sendable { case whenInUse, always }

public enum LocationEvent: Sendable {
    case location(CLLocation)
    case paused                       // device stationary, updates paused by the system
    case authorizationRequestInProgress
    case authorizationDenied          // app-level denial (recoverable)
    case authorizationRestricted
    case servicesDisabled             // denied globally (Location Services off)
    case unavailable                  // no fix right now (recoverable)
}

public enum LocationError: Error, Sendable, Equatable {
    case authorizationDenied, authorizationRestricted, servicesDisabled,
         locationUnavailable, timeout
}

public struct LocationUpdateConfiguration: Sendable {  // maps to CLLocationUpdate.LiveConfiguration
    public static let `default`, automotiveNavigation, otherNavigation, fitness, airborne
}

// Service
public protocol LocationService: Sendable {
    func authorization() async -> LocationAuthorization
    func authorizationUpdates() -> AsyncStream<LocationAuthorization>
    func requestAuthorization(_ level: AuthorizationLevel) async -> LocationAuthorization
    func locationUpdates(_ configuration: LocationUpdateConfiguration) -> AsyncStream<LocationEvent>
    func currentLocation(timeout: Duration) async throws(LocationError) -> CLLocation
}

#if os(iOS)
public protocol BackgroundLocationService: LocationService {
    func beginBackgroundActivity() async -> BackgroundLocationSession  // invalidate() or deinit ends it
}
#endif

// SwiftUI convenience
@MainActor @Observable
public final class LocationModel {
    public private(set) var authorization: LocationAuthorization
    public private(set) var lastLocation: CLLocation?
    public private(set) var lastEvent: LocationEvent?
    public private(set) var isUpdating: Bool
    public init(service: any LocationService = CoreLocationService())
    public func requestAuthorization(_ level: AuthorizationLevel) async
    public func startUpdates(_ configuration: LocationUpdateConfiguration = .default)
    public func stopUpdates()
}
```

### Behaviour

- **`requestAuthorization`**
  - Not asked yet: shows the prompt and suspends until the user answers.
  - Already denied or restricted: returns right away.
  - `.always` requested while the app has `whenInUse`: requests the upgrade. iOS may answer later; the method returns the resulting state.
  - Knowing when it's done (decided in step 4). iOS doesn't always show a prompt or report a change: the upgrade prompt may already have been used, the user may tap "Keep Only While Using", or an Info.plist key may be missing. So on iOS the service watches the prompt, since a system prompt makes the app resign active:
    - If no prompt appears within ~1 s, it returns the current permission.
    - If a prompt appears, it waits until the prompt closes (plus a short grace period for the change to arrive) and returns the resulting permission.
    - macOS has no upgrade case, so it waits for the change. A missing Info.plist key there is a setup error, documented in the README.
- **`locationUpdates`**
  - Each call returns its own stream; streams share no state.
  - A stream stops when its consuming task is cancelled, which also stops the underlying Core Location work (no leaks).
  - On iOS, a `CLServiceSession` stays alive while at least one stream is running.
- **`currentLocation`**: takes the first valid fix from the live updates, then stops. Throws on denial, when location services are off, or on timeout (default 10 s).
- **Event precedence for each update** (first match wins):
  1. Location services disabled globally → `.servicesDisabled`
  2. Restricted → `.authorizationRestricted`
  3. Denied → `.authorizationDenied`
  4. Permission prompt in progress → `.authorizationRequestInProgress`
  5. A location fix is present → `.location`, followed by `.paused` if the update is also stationary
  6. Stationary without a location → `.paused`
  7. Anything else → `.unavailable`

  Core Location's "stationary" update usually also carries a location, so one update can produce two events (`.location` then `.paused`). Decided during step 3 so that `.paused` is actually delivered.

  `accuracyLimited` has no event of its own; the reduced-accuracy location is delivered as `.location`.

## 3. File layout

```
Package.swift                       iOS 18.6 + macOS 15.6 only; test target renamed XLocationTests
Sources/XLocation/
  Models/      LocationAuthorization.swift, AuthorizationLevel.swift, LocationEvent.swift,
               LocationError.swift, LocationUpdateConfiguration.swift
  Service/     LocationService.swift, CoreLocationService.swift
  Background/  BackgroundLocationSession.swift            (#if os(iOS))
  Observable/  LocationModel.swift
  Internal/    AuthorizationProvider.swift, LiveUpdatesProvider.swift,
               UpdateSnapshot.swift, EventMapper.swift, Log.swift
Tests/XLocationTests/
  EventMapperTests.swift, AuthorizationTests.swift, LocationUpdatesTests.swift,
  CurrentLocationTests.swift, LocationModelTests.swift, Fakes/
```

**Logging:** one internal `Log` helper built on `os.Logger`.
- Subsystem defaults to the host app's bundle identifier, category `XLocation`; both configurable.
- Coordinates logged with `privacy: .private`.
- No `Self.self:#line` prefix or emoji.

## 4. Tests (Swift Testing)

| Area | What the tests cover |
|---|---|
| `EventMapper` | Parameterised test per diagnostic flag and combination, checking the precedence in section 2 |
| Authorization | Prompt waits for the answer; denied/restricted returns immediately; whenInUse → always upgrade; `authorizationUpdates` emits each change |
| Updates | Events arrive in order; cancelling the consumer stops the provider; two streams don't affect each other |
| `currentLocation` | Returns the first fix; ignores `.paused`/`.unavailable` until timeout; throws the right `LocationError` |
| `LocationModel` | State follows the service; `stopUpdates()` cancels the stream |

Not covered by unit tests (manual checklist instead): real Core Location behaviour, the actual permission prompt, background mode.

## 5. Steps

After each step: build for the iOS simulator and macOS (Xcode plugin), run the tests, review, then commit on approval (no co-author line, never pushed).

1. **Package cleanup**: platforms limited to iOS and macOS; test target renamed `XLocationTests`; XCTest placeholder replaced by a Swift Testing smoke test; check `CLLocation` is `Sendable`.
2. **Models and logging**: new types only; the old `LocationManager` stays so everything keeps compiling.
3. **Internal providers and `EventMapper`**, with tests.
4. **`CoreLocationService`**: permissions, updates, `currentLocation`, with tests.
5. **Background session (iOS).**
6. **`LocationModel`**, with tests.
7. **Remove the old `LocationManager`**, `UserAuthorizationType` and `LocationManagerError`.
8. **README**: usage (MVVM and SwiftUI); Info.plist keys `NSLocationWhenInUseUsageDescription` and `NSLocationAlwaysAndWhenInUseUsageDescription`; the `location` background mode; recreating the background session on relaunch; the migration guide (section 6).

## 6. Migration list

| Old | New |
|---|---|
| `LocationManager()` | `CoreLocationService()`, typed as `any LocationService` in view models |
| `requestPermissions(type:) async throws` | `requestAuthorization(_:) async -> LocationAuthorization` (returns a status instead of throwing) |
| `UserAuthorizationType.default` | Removed: it never asked for permission |
| `authorizationStatus() -> CLAuthorizationStatus` | `authorization() async -> LocationAuthorization` |
| `locationServicesEnabled()` | `.servicesDisabled` in events, or `LocationError.servicesDisabled` |
| `startLocationUpdates() -> AsyncStream<Result<CLLocation?, …>>` | `locationUpdates(_:) -> AsyncStream<LocationEvent>` |
| `stopLocationUpdates()` | Cancel the consuming task, or `LocationModel.stopUpdates()` |
| `location` property | `LocationModel.lastLocation`, or the view model's own copy |
| `LocationManagerError` | `LocationError` |
| *(none)* | `currentLocation(timeout:)`, `beginBackgroundActivity()` (iOS), `LocationModel` |

## 7. Out of scope

Region monitoring (`CLMonitor`), heading, geocoding, requesting temporary full accuracy.
