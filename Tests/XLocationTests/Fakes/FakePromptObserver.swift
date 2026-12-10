@testable import XLocation

/// Stands in for the signals a system prompt causes.
@MainActor
final class FakePromptObserver: PromptObserver {
    private var continuations: [AsyncStream<PromptEvent>.Continuation] = []
    private(set) var observedLevels: [AuthorizationLevel] = []

    func promptEvents(for level: AuthorizationLevel) -> AsyncStream<PromptEvent> {
        observedLevels.append(level)
        let (stream, continuation) = AsyncStream.makeStream(of: PromptEvent.self)
        continuations.append(continuation)
        return stream
    }

    func show() {
        continuations.forEach { $0.yield(.appeared) }
    }

    func dismiss() {
        continuations.forEach { $0.yield(.dismissed) }
    }

    /// What iOS 26 and later do for the upgrade to Always: nothing while the prompt is up,
    /// then resign and become active together as it closes.
    func showAndDismiss(after delay: Duration) {
        Task {
            try? await Task.sleep(for: delay)
            show()
            dismiss()
        }
    }

    func dismiss(after delay: Duration) {
        Task {
            try? await Task.sleep(for: delay)
            dismiss()
        }
    }
}
