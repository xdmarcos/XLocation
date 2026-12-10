import Foundation
import Testing
@testable import XLocation

@Suite("CoreLocationService – authorization", .timeLimit(.minutes(1)))
@MainActor
struct AuthorizationTests {
    /// Short timings so the tests stay fast; the real ones are 1 s, 0.5 s and 60 s.
    static let fastTiming = PromptTiming(
        appearanceTimeout: .milliseconds(100),
        dismissalGrace: .milliseconds(50),
        answerTimeout: .milliseconds(500)
    )
    /// A long answer timeout, to show that a request returned without waiting it out.
    static let longAnswerTiming = PromptTiming(
        appearanceTimeout: .milliseconds(100),
        dismissalGrace: .milliseconds(50),
        answerTimeout: .seconds(30)
    )
    /// Well under `longAnswerTiming.answerTimeout`, well over everything else.
    static let returnedEarly = Duration.seconds(5)

    let provider = FakeAuthorizationProvider(.notDetermined)
    let prompts = FakePromptObserver()
    let history = FakeAlwaysRequestHistory()

    func makeService(timing: PromptTiming = fastTiming, withPromptObserver: Bool = true) -> CoreLocationService {
        CoreLocationService(
            authorizationProvider: provider,
            updatesProvider: FakeLiveUpdatesProvider(),
            promptObserver: withPromptObserver ? prompts : nil,
            alwaysRequests: history,
            promptTiming: timing
        )
    }

    /// Requests `level` and measures how long the request took.
    func timedRequest(_ level: AuthorizationLevel, timing: PromptTiming) async -> (LocationAuthorization, Duration) {
        let service = makeService(timing: timing)
        var result = LocationAuthorization.notDetermined
        let elapsed = await ContinuousClock().measure {
            result = await service.requestAuthorization(level)
        }
        return (result, elapsed)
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

    @Test("Not asked yet: waits for the person's answer, even past the appearance timeout")
    func waitsForAnswer() async {
        provider.onRequest = { [provider, prompts] _ in
            prompts.show()
            provider.change(to: .whenInUse, after: .milliseconds(300))
        }

        #expect(await makeService().requestAuthorization(.whenInUse) == .whenInUse)
        #expect(provider.requests == [.whenInUse])
        #expect(prompts.observedLevels == [.whenInUse])
    }

    @Test("Not asked yet but no prompt appears (e.g. missing Info.plist key): returns notDetermined")
    func noPromptWhenNotDetermined() async {
        #expect(await makeService().requestAuthorization(.whenInUse) == .notDetermined)
        #expect(provider.requests == [.whenInUse])
    }

    @Test("Not asked yet, for always: waits for the answer although nothing reports the prompt")
    func firstRequestForAlways() async {
        provider.onRequest = { [provider] _ in
            provider.change(to: .always, after: .milliseconds(300))
        }

        #expect(await makeService().requestAuthorization(.always) == .always)
        #expect(provider.requests == [.always])
        #expect(prompts.observedLevels == [.always])
        #expect(history.hasAskedForAlways)
    }

    @Test("Not determined means nothing was asked, so an old 'asked for always' record is cleared")
    func notDeterminedClearsHistory() async {
        history.hasAskedForAlways = true
        provider.onRequest = { [provider] _ in
            provider.change(to: .always, after: .milliseconds(300))
        }

        // With the record kept, the request would give up after the 100 ms appearance timeout.
        #expect(await makeService().requestAuthorization(.always) == .always)
    }

    @Test("A when-in-use request doesn't count as asking for always")
    func whenInUseKeepsHistory() async {
        provider.onRequest = { [provider, prompts] _ in
            prompts.show()
            provider.change(to: .whenInUse, after: .milliseconds(20))
        }

        _ = await makeService().requestAuthorization(.whenInUse)

        #expect(history.hasAskedForAlways == false)
    }

    // MARK: Upgrade to always

    @Test("First upgrade, accepted: waits for the change and returns always")
    func upgradeAccepted() async {
        provider.change(to: .whenInUse)
        provider.onRequest = { [provider] _ in
            provider.change(to: .always, after: .milliseconds(300))
        }

        #expect(await makeService().requestAuthorization(.always) == .always)
        #expect(provider.requests == [.always])
        #expect(history.hasAskedForAlways)
    }

    @Test("First upgrade, 'Keep Only While Using' (iOS 26+: signals only on close): returns whenInUse at once")
    func upgradeKeptWhileUsing() async {
        provider.change(to: .whenInUse)
        provider.onRequest = { [prompts] _ in
            prompts.showAndDismiss(after: .milliseconds(200))
        }

        let (result, elapsed) = await timedRequest(.always, timing: Self.longAnswerTiming)

        #expect(result == .whenInUse)
        #expect(elapsed < Self.returnedEarly)
    }

    @Test("First upgrade, 'Keep Only While Using' (iOS 18: signals on appearance and close): returns whenInUse")
    func upgradeKeptWhileUsingReportedOnAppearance() async {
        provider.change(to: .whenInUse)
        provider.onRequest = { [prompts] _ in
            prompts.show()
            prompts.dismiss(after: .milliseconds(700))
        }

        // The dismissal comes after the 500 ms answer timeout; the prompt was seen, so it waits.
        #expect(await makeService().requestAuthorization(.always) == .whenInUse)
    }

    @Test("First upgrade, not answered within the answer timeout: returns whenInUse")
    func upgradeUnanswered() async {
        provider.change(to: .whenInUse)

        #expect(await makeService().requestAuthorization(.always) == .whenInUse)
        #expect(history.hasAskedForAlways)
    }

    @Test("Upgrade already asked once: iOS shows no prompt, so it returns whenInUse without the long wait")
    func upgradeAlreadyAsked() async {
        provider.change(to: .whenInUse)
        history.hasAskedForAlways = true

        let (result, elapsed) = await timedRequest(.always, timing: Self.longAnswerTiming)

        #expect(result == .whenInUse)
        #expect(elapsed < Self.returnedEarly)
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

@Suite("DefaultsAlwaysRequestHistory")
@MainActor
struct DefaultsAlwaysRequestHistoryTests {
    let suiteName = "XLocationTests.\(UUID().uuidString)"

    @Test("Starts false and keeps what's set, in the given defaults")
    func storesFlag() throws {
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let history = DefaultsAlwaysRequestHistory(defaults: defaults)
        #expect(history.hasAskedForAlways == false)

        history.hasAskedForAlways = true
        #expect(DefaultsAlwaysRequestHistory(defaults: defaults).hasAskedForAlways)
        #expect(defaults.bool(forKey: DefaultsAlwaysRequestHistory.key))
    }
}

#if os(iOS)
import UIKit

/// Serialized: these tests post app-wide lifecycle notifications that every observer receives.
@Suite("SystemPromptObserver", .serialized, .timeLimit(.minutes(1)))
@MainActor
struct SystemPromptObserverTests {
    @MainActor final class Box<Value> {
        var value: Value
        init(_ value: Value) { self.value = value }
    }

    @Test("Resign active means a prompt appeared; become active means it closed")
    func mapsLifecycleNotifications() async {
        let observer = SystemPromptObserver(requestProgress: { AsyncStream { _ in } })
        var events = observer.promptEvents(for: .always).makeAsyncIterator()

        NotificationCenter.default.post(name: UIApplication.willResignActiveNotification, object: nil)
        #expect(await events.next() == .appeared)

        NotificationCenter.default.post(name: UIApplication.didBecomeActiveNotification, object: nil)
        #expect(await events.next() == .dismissed)
    }

    @Test("A when-in-use request reports the service session's request-in-progress diagnostic")
    func whenInUseUsesRequestProgress() async {
        let (progress, input) = AsyncStream.makeStream(of: Bool.self)
        let observer = SystemPromptObserver(requestProgress: { progress })
        var events = observer.promptEvents(for: .whenInUse).makeAsyncIterator()

        input.yield(true)
        #expect(await events.next() == .appeared)
        input.yield(false)
        #expect(await events.next() == .dismissed)
    }

    @Test("An always request doesn't open a service session")
    func alwaysSkipsRequestProgress() {
        let calls = Box(0)
        let observer = SystemPromptObserver(requestProgress: {
            calls.value += 1
            return AsyncStream { _ in }
        })

        _ = observer.promptEvents(for: .always)

        #expect(calls.value == 0)
    }

    @Test("Ending the observation ends the service session's stream")
    func endingObservationEndsSession() async {
        let ended = Box(false)
        let (progress, input) = AsyncStream.makeStream(of: Bool.self)
        input.onTermination = { _ in Task { @MainActor in ended.value = true } }
        let observer = SystemPromptObserver(requestProgress: { progress })

        let reader = Task {
            for await _ in observer.promptEvents(for: .whenInUse) {}
        }
        input.yield(true)
        reader.cancel()

        #expect(await waitUntil { ended.value })
    }

    @Test("Request-in-progress values become appeared/dismissed events, ignoring repeats")
    func mapsRequestProgress() async {
        let progress = AsyncStream<Bool> { continuation in
            for value in [false, true, true, false, false, true] { continuation.yield(value) }
            continuation.finish()
        }

        var events: [PromptEvent] = []
        for await event in SystemPromptObserver.promptEvents(from: progress) {
            events.append(event)
        }

        #expect(events == [.appeared, .dismissed, .appeared])
    }
}
#endif
