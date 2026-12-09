import Testing
@testable import XLocation

@Suite("CoreLocationAuthorizationProvider", .timeLimit(.minutes(1)))
@MainActor
struct CoreLocationAuthorizationProviderTests {
    @Test("authorizationUpdates sends the current permission first")
    func sendsCurrentAuthorizationFirst() async {
        let provider = CoreLocationAuthorizationProvider()

        var iterator = provider.authorizationUpdates().makeAsyncIterator()
        let first = await iterator.next()

        #expect(first == provider.authorization)
    }
}
