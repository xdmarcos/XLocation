@testable import XLocation

/// Stands in for the app-lifecycle signals a system prompt causes.
@MainActor
final class FakePromptObserver: PromptObserver {
    private var continuations: [AsyncStream<PromptEvent>.Continuation] = []

    func promptEvents() -> AsyncStream<PromptEvent> {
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

    func dismiss(after delay: Duration) {
        Task {
            try? await Task.sleep(for: delay)
            dismiss()
        }
    }
}
