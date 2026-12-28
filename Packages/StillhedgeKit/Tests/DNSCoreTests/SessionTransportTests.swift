import Synchronization
import Testing

@testable import DNSCore

final class StubSession: DNSSession {
    private let makeReply: @Sendable ([UInt8]) async throws -> [UInt8]
    private let retireCount = Mutex(0)

    init(makeReply: @escaping @Sendable ([UInt8]) async throws -> [UInt8] = { $0 }) {
        self.makeReply = makeReply
    }

    var isRetired: Bool { retireCount.withLock { $0 > 0 } }

    func exchange(_ query: [UInt8]) async throws -> [UInt8] { try await makeReply(query) }

    func retire() async { retireCount.withLock { $0 += 1 } }
}

struct SessionTransportTests {
    @Test func sharesOneSession() async throws {
        let openCount = Mutex(0)
        let transport = SessionTransport {
            openCount.withLock { $0 += 1 }
            try await Task.sleep(for: .milliseconds(20))
            return StubSession()
        }
        async let first = transport.exchange([1])
        async let second = transport.exchange([2])
        #expect(try await [first, second] == [[1], [2]])
        #expect(openCount.withLock { $0 } == 1)
    }

    @Test func replacesFailedSession() async throws {
        let failing = StubSession { _ in throw ResolverError.connectionClosed }
        let sessions = Mutex<[StubSession]>([StubSession(), failing])
        let transport = SessionTransport { try #require(sessions.withLock { $0.popLast() }) }
        await #expect(throws: ResolverError.connectionClosed) { try await transport.exchange([1]) }
        #expect(failing.isRetired)
        #expect(try await transport.exchange([1]) == [1])
    }

    @Test func closesSessionWhenRetired() async throws {
        let session = StubSession()
        let store = ResolverStore(FailoverResolver(transports: [SessionTransport { session }]))
        let query = try #require(DNSQuery(message: makeQuery("example.com")))
        _ = try? await store.resolve(query)
        store.replace(with: FailoverResolver(transports: []))
        for _ in 0..<100 where !session.isRetired { try await Task.sleep(for: .milliseconds(10)) }
        #expect(session.isRetired)
    }

    @Test func rejectsQueriesWhenRetired() async {
        let transport = SessionTransport { StubSession() }
        await transport.retire()
        await #expect(throws: CancellationError.self) { try await transport.exchange([1]) }
    }

    @Test func closesSessionThatOpensAfterDeadline() async {
        let session = StubSession()
        let transport = SessionTransport(openingTimeout: .milliseconds(20)) {
            try? await Task.sleep(for: .seconds(5))
            return session
        }
        await #expect(throws: ResolverError.timedOut) { try await transport.exchange([1]) }
        #expect(session.isRetired)
    }

    @Test func ignoresAnswerOfReplacedResolver() async throws {
        let (store, current) = (ResolverStore(), StubResolver())
        let replaced = StubTransport { query, _ in
            store.replace(with: current)
            return makeAnswer(to: try #require(DNSQuery(message: query)))
        }
        store.replace(with: FailoverResolver(transports: [replaced]))
        _ = try await store.resolve(try #require(DNSQuery(message: makeQuery("example.com"))))
        #expect(current.resolvedNames == ["example.com"])
    }

    @Test func movesPendingQueryToNewResolver() async throws {
        let store = ResolverStore()
        let failing = StubTransport { _, _ in
            store.replace(with: StubResolver())
            try await Task.sleep(for: .milliseconds(50))
            throw ResolverError.connectionClosed
        }
        store.replace(with: FailoverResolver(transports: [failing]))
        let query = try #require(DNSQuery(message: makeQuery("example.com")))
        #expect(try await store.resolve(query).prefix(2) == [0x12, 0x34])
        #expect(failing.callCount == 1)
    }

    private func makeResolver(replacing store: ResolverStore, with next: StubResolver) -> StubResolver {
        StubResolver { _ in
            store.replace(with: next)
            throw CancellationError()
        }
    }

    @Test func survivesRepeatedReplacement() async throws {
        let (store, current) = (ResolverStore(), StubResolver())
        store.replace(with: makeResolver(replacing: store, with: makeResolver(replacing: store, with: current)))
        _ = try await store.resolve(try #require(DNSQuery(message: makeQuery("example.com"))))
        #expect(current.resolvedNames == ["example.com"])
    }

    @Test func keepsQueryFromNetworkWhenReplacedDuringLookup() async throws {
        let (store, network) = (ResolverStore(), StubResolver())
        let custom = StubResolver { query in
            store.replace(with: StubResolver())
            throw ResolverError.serverFailure
        }
        store.replace(
            with: RoutedResolver(network: network, custom: custom, bootstrapHostname: nil, fallsBackToNetwork: true))
        _ = try await store.resolve(try #require(DNSQuery(message: makeQuery("example.com"))))
        #expect(network.resolvedNames.isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) func respectsDeadlineWhileOpening() async throws {
        let transport = SessionTransport {
            await withUnsafeContinuation { (_: UnsafeContinuation<Void, Never>) in }
            return StubSession()
        }
        await #expect(throws: ResolverError.timedOut) {
            try await DeadlineRunner().run(within: .milliseconds(50)) { try await transport.exchange([1]) }
        }
    }

    @Test func survivesCancelledWaiter() async throws {
        let transport = SessionTransport {
            try await Task.sleep(for: .milliseconds(100))
            return StubSession()
        }
        let impatient = Task { try await transport.exchange([1]) }
        async let patient = transport.exchange([2])
        try await Task.sleep(for: .milliseconds(20))
        impatient.cancel()
        #expect(try await patient == [2])
    }
}
