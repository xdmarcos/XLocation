import Testing
@testable import XLocation

@Suite("CoreLocationService – authorization", .timeLimit(.minutes(1)))
@MainActor
struct AuthorizationTests {
    /// Short timings so the tests stay fast; the real ones are 1 s and 0.5 s.
    static let fastTiming = PromptTiming(appearanceTimeout: .milliseconds(100), dismissalGrace: .milliseconds(50))

    let provider: FakeAuthorizationProvider
    let prompts = FakePromptObserver()

    init() {
        provider = FakeAuthorizationProvider(.notDetermined)
    }

    func makeService(withPromptObserver: Bool = true) -> CoreLocationService {
        CoreLocationService(
            authorizationProvider: provider,
            updatesProvider: FakeLiveUpdatesProvider(),
            promptObserver: withPromptObserver ? prompts : nil,
            promptTiming: Self.fastTiming
        )
    }

    // MARK: No request needed

    @Test("authorization() returns the provider's current permission")
    func currentAuthorization() async {
        provider.change(to: .whenInUse)
        #expect(await makeService().authorization() == .whenInUse)
    }

    @Test("Returns at once when the permission already meets the level", arguments: [
        (LocationAuthorization.whenInUse, AuthorizationLevel.whenInUse),
        (.always, .whenInUse),
        (.always, .always),
    ])
    func alreadyAuthorized(current: LocationAuthorization, level: AuthorizationLevel) async {
        provider.change(to: current)

        #expect(await makeService().requestAuthorization(level) == current)
        #expect(provider.requests.isEmpty)
    }

    @Test("Returns at once, without asking, when denied or restricted", arguments: [
        LocationAuthorization.denied, .restricted,
    ])
    func deniedOrRestricted(current: LocationAuthorization) async {
        provider.change(to: current)

        #expect(await makeService().requestAuthorization(.whenInUse) == current)
        #expect(provider.requests.isEmpty)
    }

    // MARK: First request

    @Test("Not asked yet: waits for the person's answer, even past the prompt timeout")
    func waitsForAnswer() async {
        provider.onRequest = { [provider, prompts] _ in
            prompts.show()
            provider.change(to: .whenInUse, after: .milliseconds(300))
        }

        #expect(await makeService().requestAuthorization(.whenInUse) == .whenInUse)
        #expect(provider.requests == [.whenInUse])
    }

    @Test("Not asked yet: asking for always calls requestAlways")
    func firstRequestForAlways() async {
        provider.onRequest = { [provider, prompts] _ in
            prompts.show()
            provider.change(to: .always, after: .milliseconds(20))
        }

        #expect(await makeService().requestAuthorization(.always) == .always)
        #expect(provider.requests == [.always])
    }

    @Test("Not asked yet but no prompt appears (e.g. missing Info.plist key): returns notDetermined")
    func noPromptWhenNotDetermined() async {
        #expect(await makeService().requestAuthorization(.whenInUse) == .notDetermined)
        #expect(provider.requests == [.whenInUse])
    }

    // MARK: Upgrade to always

    @Test("Upgrade accepted: returns always")
    func upgradeAccepted() async {
        provider.change(to: .whenInUse)
        provider.onRequest = { [provider, prompts] _ in
            prompts.show()
            provider.change(to: .always, after: .milliseconds(20))
        }

        #expect(await makeService().requestAuthorization(.always) == .always)
        #expect(provider.requests == [.always])
    }

    @Test("Upgrade prompt closed without a change ('Keep Only While Using'): returns whenInUse")
    func upgradeKeptWhileUsing() async {
        provider.change(to: .whenInUse)
        provider.onRequest = { [prompts] _ in
            prompts.show()
            prompts.dismiss(after: .milliseconds(200))
        }

        #expect(await makeService().requestAuthorization(.always) == .whenInUse)
    }

    @Test("Upgrade with no prompt (already asked once): returns whenInUse")
    func upgradeWithoutPrompt() async {
        provider.change(to: .whenInUse)

        #expect(await makeService().requestAuthorization(.always) == .whenInUse)
        #expect(provider.requests == [.always])
    }

    // MARK: Without a prompt observer (macOS)

    @Test("Without a prompt observer, waits for the change")
    func withoutObserverWaitsForChange() async {
        provider.onRequest = { [provider] _ in
            provider.change(to: .always, after: .milliseconds(300))
        }

        #expect(await makeService(withPromptObserver: false).requestAuthorization(.whenInUse) == .always)
    }

    @Test("Cancelling the caller ends the wait and returns the current permission")
    func cancellationEndsWait() async {
        let service = makeService(withPromptObserver: false)
        let request = Task { await service.requestAuthorization(.whenInUse) }

        #expect(await waitUntil { provider.requests.count == 1 })
        request.cancel()

        #expect(await request.value == .notDetermined)
    }

    // MARK: Updates

    @Test("authorizationUpdates sends the current permission, then each change")
    func authorizationUpdates() async {
        var updates = makeService().authorizationUpdates().makeAsyncIterator()

        #expect(await updates.next() == .notDetermined)
        provider.change(to: .denied)
        #expect(await updates.next() == .denied)
        provider.change(to: .whenInUse)
        #expect(await updates.next() == .whenInUse)
    }
}

#if os(iOS)
import UIKit

@Suite("ApplicationPromptObserver", .timeLimit(.minutes(1)))
@MainActor
struct ApplicationPromptObserverTests {
    @Test("Resign active means a prompt appeared; become active means it closed")
    func mapsLifecycleNotifications() async {
        var events = ApplicationPromptObserver().promptEvents().makeAsyncIterator()

        NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
        #expect(await events.next() == .appeared)

        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        #expect(await events.next() == .dismissed)
    }
}
#endif
