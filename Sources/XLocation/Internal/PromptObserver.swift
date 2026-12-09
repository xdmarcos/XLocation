#if os(iOS)
import UIKit
#endif

/// Something the app goes through while a system permission prompt is on screen.
enum PromptEvent: Sendable, Equatable {
    /// A prompt (or another system overlay) took focus from the app.
    case appeared
    /// The app has focus again, so the prompt was closed.
    case dismissed
}

/// Reports when a system prompt appears and closes, so a permission request can tell
/// "the person is still answering" apart from "no prompt was shown".
@MainActor
protocol PromptObserver: AnyObject, Sendable {
    /// Starts observing right away; events are buffered until the stream is read.
    func promptEvents() -> AsyncStream<PromptEvent>
}

/// How long to wait for a prompt to appear, and for the permission change after it closes.
struct PromptTiming: Sendable {
    var appearanceTimeout: Duration
    var dismissalGrace: Duration

    static let standard = PromptTiming(appearanceTimeout: .seconds(1), dismissalGrace: .milliseconds(500))
}

#if os(iOS)
/// The real observer: a system permission prompt makes the app resign active, and the app
/// becomes active again when the prompt closes.
@MainActor
final class ApplicationPromptObserver: PromptObserver {
    func promptEvents() -> AsyncStream<PromptEvent> {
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

        continuation.onTermination = { _ in
            center.removeObserver(resignToken)
            center.removeObserver(activeToken)
        }
        return stream
    }
}
#endif
