import CoreLocation
#if os(iOS)
import UIKit
#endif

/// Something the app goes through while a system permission prompt is on screen.
enum PromptEvent: Sendable, Equatable {
    /// A prompt is on screen (or, on some iOS versions, was just on screen and is closing).
    case appeared
    /// The prompt closed.
    case dismissed
}

/// Reports when a system permission prompt appears and closes, so a permission request can
/// tell "the person is still answering" apart from "no prompt was shown".
@MainActor
protocol PromptObserver: AnyObject, Sendable {
    /// Starts observing right away, for a request at `level`; events are buffered until the
    /// stream is read. Stop reading the stream to stop observing.
    func promptEvents(for level: AuthorizationLevel) -> AsyncStream<PromptEvent>
}

/// How long a permission request waits for each step.
struct PromptTiming: Sendable {
    /// When a prompt is reported as it appears: how long to wait for that report before
    /// concluding that the system showed no prompt.
    var appearanceTimeout: Duration
    /// After the prompt closes: how long to wait for the permission change.
    var dismissalGrace: Duration
    /// When nothing reports the prompt until it closes (the upgrade to Always): how long to
    /// wait for the answer. Past it the request returns the current permission; a later
    /// answer still arrives through `authorizationUpdates()`.
    var answerTimeout: Duration

    static let standard = PromptTiming(
        appearanceTimeout: .seconds(1),
        dismissalGrace: .milliseconds(500),
        answerTimeout: .seconds(60)
    )
}

/// Remembers whether the app has asked for Always access, because iOS shows that prompt only
/// once; after that, a request for Always gets no prompt and nothing to wait for.
@MainActor
protocol AlwaysRequestHistory: AnyObject, Sendable {
    var hasAskedForAlways: Bool { get set }
}

/// The real history, kept in the app's `UserDefaults`, which a reinstall clears along with
/// the permission itself.
@MainActor
final class DefaultsAlwaysRequestHistory: AlwaysRequestHistory {
    static let key = "XLocation.hasAskedForAlwaysAuthorization"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var hasAskedForAlways: Bool {
        get { defaults.bool(forKey: Self.key) }
        set { defaults.set(newValue, forKey: Self.key) }
    }
}

#if os(iOS)
/// The real observer on iOS. It combines two sources, because neither covers every prompt:
///
/// - **"When in use" requests** open a `CLServiceSession` that requires that access. Its
///   diagnostics report `authorizationRequestInProgress` while the prompt is on screen, from
///   the moment it appears.
/// - **The app's active state.** On iOS 18 a prompt makes the app resign active as it appears;
///   on iOS 26 and later the app stays active and goes through resign/become active only as
///   the prompt closes. That pair is the only signal for the upgrade to Always, which
///   `CLServiceSession` doesn't report.
@MainActor
final class SystemPromptObserver: PromptObserver {
    /// Reports `authorizationRequestInProgress` for a "when in use" request; tests replace it.
    let requestProgress: @MainActor () -> AsyncStream<Bool>

    init(requestProgress: @escaping @MainActor () -> AsyncStream<Bool> = SystemPromptObserver.serviceSessionProgress) {
        self.requestProgress = requestProgress
    }

    func promptEvents(for level: AuthorizationLevel) -> AsyncStream<PromptEvent> {
        let (stream, continuation) = AsyncStream.makeStream(of: PromptEvent.self)
        let center = NotificationCenter.default

        // NotificationCenter tokens aren't Sendable, but they're immutable and removeObserver
        // is thread-safe, so sharing them with onTermination is safe. Observers are added
        // here, synchronously, so no notification after this call is missed; an async
        // `notifications(named:)` loop would start later. Once the minimum is iOS 26, switch to
        // `addObserver(of:for:)` with `UIApplication.WillResignActiveMessage` /
        // `DidBecomeActiveMessage`: its `ObservationToken` is Sendable, so this goes away.
        nonisolated(unsafe) let resignToken = center.addObserver(
            forName: UIApplication.willResignActiveNotification, object: nil, queue: .main
        ) { _ in continuation.yield(.appeared) }
        nonisolated(unsafe) let activeToken = center.addObserver(
            forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main
        ) { _ in continuation.yield(.dismissed) }

        var progressTask: Task<Void, Never>?
        if level == .whenInUse {
            let events = Self.promptEvents(from: requestProgress())
            progressTask = Task {
                for await event in events {
                    continuation.yield(event)
                }
            }
        }

        continuation.onTermination = { [progressTask] _ in
            center.removeObserver(resignToken)
            center.removeObserver(activeToken)
            progressTask?.cancel()
        }
        return stream
    }

    /// Turns `authorizationRequestInProgress` values into prompt events: `true` means the
    /// prompt is up; `false` after `true` means it closed. Repeats are ignored.
    nonisolated static func promptEvents(from progress: AsyncStream<Bool>) -> AsyncStream<PromptEvent> {
        AsyncStream { continuation in
            let task = Task {
                var showing = false
                for await inProgress in progress where inProgress != showing {
                    showing = inProgress
                    continuation.yield(inProgress ? .appeared : .dismissed)
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    /// Opens a `CLServiceSession` that requires "when in use" access and reports its
    /// `authorizationRequestInProgress` diagnostic. If the permission isn't decided yet, the
    /// session itself asks for it, so its prompt is the one being reported. The session is
    /// invalidated when the stream ends; that doesn't change a permission already given.
    static func serviceSessionProgress() -> AsyncStream<Bool> {
        AsyncStream { continuation in
            let session = CLServiceSession(authorization: .whenInUse)
            let task = Task {
                do {
                    for try await diagnostic in session.diagnostics {
                        continuation.yield(diagnostic.authorizationRequestInProgress)
                    }
                } catch {
                    Log.logger.error("CLServiceSession diagnostics failed: \(error, privacy: .public)")
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in
                task.cancel()
                session.invalidate()
            }
        }
    }
}
#endif
