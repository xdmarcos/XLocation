# XLocation

Async/await location for iOS and macOS, built on Core Location's modern APIs
(`CLLocationUpdate.liveUpdates`, `CLServiceSession`, `CLBackgroundActivitySession`).

- **Async-first:** view models `await` permission requests and iterate an `AsyncStream` of location events.
- **Mockable:** everything goes through the `LocationService` protocol.
- **SwiftUI convenience:** an `@Observable` `LocationModel` for views that use location directly.
- **Swift 6 ready:** strict concurrency, no data races, no leaked updates.

## Requirements

| | Minimum |
|---|---|
| iOS | 18.6 |
| macOS | 15.6 |
| Swift | 6.0 (Xcode 16 or later) |

Other platforms aren't supported.

## Installation

Swift Package Manager:

```swift
.package(url: "https://github.com/xdmarcos/XLocation.git", from: "2.0.1")
```

Then add `XLocation` to your target's dependencies.

## App setup

Core Location only asks the person for permission if your app explains why it needs it.
If a key is missing, no prompt appears.

**iOS: Info.plist**

| Key | When |
|---|---|
| `NSLocationWhenInUseUsageDescription` | Always required |
| `NSLocationAlwaysAndWhenInUseUsageDescription` | If you request `.always` |
| `UIBackgroundModes` → `location` | If you use background updates |

**macOS**

| Setting | When |
|---|---|
| `NSLocationUsageDescription` in Info.plist | Always required |
| `NSLocationWhenInUseUsageDescription` in Info.plist | Recommended by Apple for any request |
| *Location* entitlement (`com.apple.security.personal-information.location`) | Sandboxed or hardened-runtime apps |

> On macOS, `requestAuthorization` waits until the permission changes. If the
> Info.plist key is missing, no prompt appears and the call doesn't return. Add
> the keys before you call it. On iOS, the call returns the unchanged permission after about a second.

## Usage

Create **one** `CoreLocationService` on the main actor, for example in your app's
composition root, and pass it around as `any LocationService`.

```swift
import XLocation

@main
struct MyApp: App {
    private let locationService = CoreLocationService()

    var body: some Scene {
        WindowGroup {
            MapScreen(viewModel: MapViewModel(locationService: locationService))
        }
    }
}
```

### MVVM: await the service from a view model

```swift
import CoreLocation
import Observation
import SwiftUI
import XLocation

@MainActor
@Observable
final class MapViewModel {
    private(set) var coordinate: CLLocationCoordinate2D?
    private(set) var status = "Waiting for location…"

    private let locationService: any LocationService

    init(locationService: any LocationService) {
        self.locationService = locationService
    }

    /// Runs for as long as the calling task, e.g. a view's `.task`, is alive.
    func trackLocation() async {
        let authorization = await locationService.requestAuthorization(.whenInUse)
        guard authorization.isAuthorized else {
            status = "Location access is off"
            return
        }

        for await event in locationService.locationUpdates() {
            switch event {
            case .location(let location):
                coordinate = location.coordinate
                status = "Live"
            case .paused:
                status = "Paused: not moving"
            case .authorizationDenied, .authorizationRestricted, .servicesDisabled:
                status = "Location access is off"
            case .authorizationRequestInProgress, .unavailable:
                status = "Waiting for location…"
            }
        }
    }
}

struct MapScreen: View {
    @State var viewModel: MapViewModel

    var body: some View {
        Text(viewModel.status)
            .task { await viewModel.trackLocation() }   // cancelled, and updates stopped, when the view goes away
    }
}
```

**Stopping updates:** there's no `stop()` method. Updates stop when the task iterating
the stream is cancelled or the loop ends (`break`, `return`). In SwiftUI, `.task` does this for you.

**Events, not errors:** the stream never throws. Problems arrive as events and usually clear up
on their own. For example, after the person grants access in Settings, `.location` events resume.

| Event | Meaning |
|---|---|
| `.location(CLLocation)` | A new fix (may have reduced accuracy if the person chose "Approximate Location") |
| `.paused` | The device is stationary and the system paused updates; sent right after that update's `.location` |
| `.authorizationRequestInProgress` | The permission prompt is showing |
| `.authorizationDenied` | The person denied access for this app |
| `.authorizationRestricted` | Access is restricted (e.g. parental controls) |
| `.servicesDisabled` | Location Services are off for the whole device |
| `.unavailable` | No fix right now |

### One-shot location

```swift
do {
    let location = try await locationService.currentLocation()   // waits up to 10 s
    // or: try await locationService.currentLocation(timeout: .seconds(5))
} catch {
    // error is a LocationError: .authorizationDenied, .authorizationRestricted,
    // .servicesDisabled, .locationUnavailable or .timeout
}
```

Call `requestAuthorization` first. Otherwise, the time the person spends on the prompt counts toward the timeout.

### Permissions

```swift
let current = await locationService.authorization()            // .notDetermined, .restricted, .denied, .whenInUse, .always
let granted = await locationService.requestAuthorization(.always)

for await authorization in locationService.authorizationUpdates() {
    // the current value first, then every change (e.g. the person changes it in Settings)
}
```

`requestAuthorization` returns the person's answer:
- **Already granted** at that level, or **denied or restricted:** returns at once, with no prompt.
- **Not asked yet:** shows the prompt and waits for the answer. If no prompt appears (for example,
  the Info.plist usage key is missing), it returns `.notDetermined` after about a second.
- **`.always` while the app has `.whenInUse`:** asks for the upgrade. iOS shows this prompt only once,
  and reports it only when it closes, so the first time the call waits for the answer, up to 60 seconds.
  It returns `.always`, or `.whenInUse` if the person keeps "While Using". The package remembers
  (in `UserDefaults`) that it asked, so later calls return `.whenInUse` after about a second.
  If the person doesn't answer within 60 seconds, the call returns `.whenInUse`, and the answer
  still arrives through `authorizationUpdates()`.

On macOS, a granted permission is always reported as `.always`.

### SwiftUI without a view model: `LocationModel`

```swift
struct WhereAmIView: View {
    @State private var location = LocationModel()

    var body: some View {
        VStack {
            Text("Permission: \(location.authorization.description)")
            if let coordinate = location.lastLocation?.coordinate {
                Text("\(coordinate.latitude), \(coordinate.longitude)")
            }
            Button(location.isUpdating ? "Stop" : "Start") {
                location.isUpdating ? location.stopUpdates() : location.startUpdates()
            }
        }
        .task { await location.requestAuthorization(.whenInUse) }
    }
}
```

`LocationModel(service:)` accepts any `LocationService`, so previews can use a fake.

### Background updates (iOS)

`CoreLocationService` also conforms to `BackgroundLocationService`:

```swift
let session = await locationService.beginBackgroundActivity()   // keep a reference
// … updates from locationUpdates() keep arriving in the background …
session.invalidate()                                            // or release it
```

- Add the `location` background mode (see [App setup](#app-setup)).
- Start the session while the app is in the foreground.
- If iOS relaunches your app in the background, start the session and your updates again right away,
  for example in `application(_:didFinishLaunchingWithOptions:)`.

### Logging

XLocation logs to the unified logging system with your app's bundle identifier as the subsystem and
`XLocation` as the category. Coordinates are logged as private. To change the subsystem or category:

```swift
LocationLogging.configure(subsystem: "com.example.myapp", category: "Location")
```

### Testing your code

Conform a fake to `LocationService` and inject it instead of `CoreLocationService`:

```swift
struct PreviewLocationService: LocationService {
    func authorization() async -> LocationAuthorization { .whenInUse }
    func authorizationUpdates() -> AsyncStream<LocationAuthorization> { AsyncStream { $0.yield(.whenInUse) } }
    func requestAuthorization(_ level: AuthorizationLevel) async -> LocationAuthorization { .whenInUse }
    func locationUpdates(_ configuration: LocationUpdateConfiguration) -> AsyncStream<LocationEvent> {
        AsyncStream { $0.yield(.location(CLLocation(latitude: 40.4168, longitude: -3.7038))) }
    }
    func currentLocation(timeout: Duration) async throws(LocationError) -> CLLocation {
        CLLocation(latitude: 40.4168, longitude: -3.7038)
    }
}
```

## Migrating from the old `LocationManager`

| Old | New |
|---|---|
| `LocationManager()` | `CoreLocationService()`, typed as `any LocationService` in view models |
| `requestPermissions(type:) async throws` | `requestAuthorization(_:) async -> LocationAuthorization` (returns a status instead of throwing) |
| `UserAuthorizationType.whenInUse` / `.always` | `AuthorizationLevel.whenInUse` / `.always` |
| `UserAuthorizationType.default` | Removed: it never asked for permission. Use `.whenInUse` |
| `authorizationStatus() -> CLAuthorizationStatus` | `authorization() async -> LocationAuthorization` |
| `locationServicesEnabled()` | `.servicesDisabled` event, or `LocationError.servicesDisabled` |
| `startLocationUpdates() -> AsyncStream<Result<CLLocation?, …>>` | `locationUpdates(_:) -> AsyncStream<LocationEvent>` |
| `stopLocationUpdates()` | Cancel the consuming task, or `LocationModel.stopUpdates()` |
| `location` property | `LocationModel.lastLocation`, or keep your own copy in the view model |
| `LocationManagerError` | `LocationError` (for `currentLocation`) and `LocationEvent` cases (for updates) |

## Development

Open `Package.swift` in Xcode and run the tests (Swift Testing) on an iOS 18.6 simulator and on My Mac.
The design and the decisions behind it are in [`docs/REFACTOR_PLAN.md`](docs/REFACTOR_PLAN.md).

### Demo app

`Demo/XLocationDemo/XLocationDemo.xcodeproj` is an iOS and macOS test bench that uses the package
from this repository, not a released version, so it always runs the current code. Open the project,
choose your team under *Signing & Capabilities* to run it on a device, and use the tabs:

| Tab | What it exercises |
|---|---|
| Permission | `authorizationUpdates`, `requestAuthorization(.whenInUse / .always)`, with the answer and how long the call waited |
| Live | `locationUpdates` with each configuration, a map and the last fix; on iOS, a background session that's restored after a relaunch |
| One-shot | `currentLocation(timeout:)` with 5, 10 or 30 s |
| Model | `LocationModel` used directly from a view |
| Log | Everything above, timestamped; share it from a device with the share button |

Each screen has a view model that receives `any LocationService`, as in an MVVM app; the demo's
tests (`XLocationDemoTests`) run those view models against a fake service. In the simulator, set a
location with *Features ▸ Location* or `xcrun simctl location booted set 40.4168,-3.7038`.

### Manual checks

Unit tests use fakes in place of Core Location. Check these in the demo app on a device:

- [ ] First launch: `requestAuthorization(.whenInUse)` shows the prompt and waits while it's open, however long; "Allow While Using" returns `.whenInUse`, "Don't Allow" returns `.denied`.
- [ ] Missing Info.plist key (iOS): `requestAuthorization` returns `.notDetermined` after about a second, with no prompt.
- [ ] Upgrade: with `.whenInUse`, `requestAuthorization(.always)` shows the upgrade prompt once and waits while it's open; "Keep Only While Using" returns `.whenInUse` as the prompt closes; a second call returns `.whenInUse` after about a second.
- [ ] Updates: walking produces `.location` events; staying still produces `.paused`; turning Location Services off produces `.servicesDisabled`, and turning it back on resumes `.location`.
- [ ] Leaving a screen whose `.task` iterates `locationUpdates()` removes the location indicator.
- [ ] Background (iOS): with a `BackgroundLocationSession`, updates keep arriving with the app in the background; `invalidate()` stops them.
- [ ] macOS: the prompt appears and the result is `.always` or `.denied`.

## License

See [LICENSE](LICENSE).
