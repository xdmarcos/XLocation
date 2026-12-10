#if os(iOS)
import Synchronization
import Testing
@testable import XLocation

/// Counts how often the session was ended.
final class FakeBackgroundActivity: BackgroundActivityHandle {
    private let count = Mutex(0)
    var invalidateCount: Int { count.withLock { $0 } }
    func invalidate() { count.withLock { $0 += 1 } }
}

@Suite("Background location session")
@MainActor
struct BackgroundSessionTests {
    func makeService(_ activity: FakeBackgroundActivity) -> CoreLocationService {
        let service = CoreLocationService(
            authorizationProvider: FakeAuthorizationProvider(.whenInUse),
            updatesProvider: FakeLiveUpdatesProvider(),
            promptObserver: nil,
            alwaysRequests: FakeAlwaysRequestHistory()
        )
        service.makeBackgroundActivity = { activity }
        return service
    }

    @Test("invalidate() ends the Core Location session once, even if called twice")
    func invalidateOnce() async {
        let activity = FakeBackgroundActivity()
        let session = await makeService(activity).beginBackgroundActivity()

        #expect(activity.invalidateCount == 0)
        session.invalidate()
        session.invalidate()

        #expect(activity.invalidateCount == 1)
    }

    @Test("Releasing the session ends it")
    func releaseEnds() async {
        let activity = FakeBackgroundActivity()
        var session: BackgroundLocationSession? = await makeService(activity).beginBackgroundActivity()
        #expect(session != nil)

        session = nil

        #expect(activity.invalidateCount == 1)
    }

    @Test("Releasing an already invalidated session doesn't end it again")
    func releaseAfterInvalidate() async {
        let activity = FakeBackgroundActivity()
        var session: BackgroundLocationSession? = await makeService(activity).beginBackgroundActivity()
        session?.invalidate()

        session = nil

        #expect(activity.invalidateCount == 1)
    }

    @Test("Usable through the BackgroundLocationService protocol")
    func protocolConformance() async {
        let activity = FakeBackgroundActivity()
        let service: any BackgroundLocationService = makeService(activity)

        let session = await service.beginBackgroundActivity()
        session.invalidate()

        #expect(activity.invalidateCount == 1)
    }
}
#endif
