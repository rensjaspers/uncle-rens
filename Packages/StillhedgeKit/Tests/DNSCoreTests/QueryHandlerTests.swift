import Foundation
import SharedModels
import Testing

@testable import DNSCore

struct QueryHandlerTests {
    private let recorder = EventRecorder()
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeHandler(_ policy: FilterPolicy, resolver: any DNSResolving) -> QueryHandler {
        QueryHandler(policyStore: FilterPolicyStore(policy), resolver: resolver, recorder: recorder, readDate: { [now] in now })
    }

    @Test func blocksWithoutContactingResolver() async throws {
        let resolver = StubResolver()
        let handler = makeHandler(FilterPolicy(engine: try makeEngine([makeBlockRule("ads.example.com")])), resolver: resolver)
        let response = try #require(await handler.answer(makeQuery("x.ads.example.com")))
        #expect(response.suffix(4) == [0, 0, 0, 0])
        #expect(resolver.resolvedNames.isEmpty)
        #expect(await recorder.events.map(\.outcome) == [.blocked])
        #expect(await recorder.events.first?.rule == "||ads.example.com^")
    }

    @Test func forwardsUnmatchedNamesUnchanged() async throws {
        let handler = makeHandler(FilterPolicy(engine: try makeEngine([makeBlockRule("ads.com")])), resolver: StubResolver())
        let message = makeQuery("www.example.com")
        #expect(await handler.answer(message) == makeAnswer(to: try #require(DNSQuery(message: message))))
        #expect(await recorder.events.map(\.outcome) == [.allowed])
    }

    @Test func blocksTrackersHiddenBehindAliases() async throws {
        let resolver = StubResolver { makeAnswer(to: $0, aliases: ["collect.tracker.net"]) }
        let policy = FilterPolicy(engine: try makeEngine([makeBlockRule("tracker.net")]))
        let response = await makeHandler(policy, resolver: resolver).answer(makeQuery("metrics.shop.com"))
        #expect(response?.suffix(4) == [0, 0, 0, 0])
        #expect(await recorder.events.first?.canonicalName == "collect.tracker.net")
    }

    @Test func respectsExplicitExceptionForAliasedName() async throws {
        let resolver = StubResolver { makeAnswer(to: $0, aliases: ["collect.tracker.net"]) }
        let exception = FilterRule(pattern: "metrics.shop.com", scope: .subtree, action: .allow)
        let policy = FilterPolicy(engine: try makeEngine([makeBlockRule("tracker.net"), exception]))
        _ = await makeHandler(policy, resolver: resolver).answer(makeQuery("metrics.shop.com"))
        #expect(await recorder.events.map(\.outcome) == [.allowed])
    }

    @Test(arguments: [(-60.0, 60.0, false), (-60, 0, true), (-120, -60, true), (60, 120, true)])
    func pausesOnlyInsideWindow(start: Double, end: Double, isFiltered: Bool) async throws {
        var policy = FilterPolicy(engine: try makeEngine([makeBlockRule("ads.com")]))
        policy.pause = PauseWindow(start: now.addingTimeInterval(start), end: now.addingTimeInterval(end))
        let resolver = StubResolver()
        _ = await makeHandler(policy, resolver: resolver).answer(makeQuery("ads.com"))
        #expect(resolver.resolvedNames.isEmpty == isFiltered)
    }

    @Test func keepsPrivateRelayOffDuringPause() async throws {
        let policy = FilterPolicy(pause: PauseWindow(start: now, end: nil))
        let resolver = StubResolver()
        let response = await makeHandler(policy, resolver: resolver).answer(makeQuery("mask.icloud.com"))
        #expect(response?[3] == 0x83)
        #expect(resolver.resolvedNames.isEmpty)
    }

    @Test func neverBlocksTheHostnameOfTheResolver() async throws {
        let policy = FilterPolicy(
            engine: try makeEngine([makeBlockRule("dns.example")]), requiredHostnames: ["dns.example"])
        let resolver = StubResolver()
        _ = await makeHandler(policy, resolver: resolver).answer(makeQuery("dns.example"))
        #expect(resolver.resolvedNames == ["dns.example"])
    }

    @Test func returnsServerFailureWhenResolverFails() async throws {
        let resolver = StubResolver { _ in throw ResolverError.timedOut }
        let response = await makeHandler(FilterPolicy(), resolver: resolver).answer(makeQuery("example.com"))
        #expect(response?[3] == 0x82)
        #expect(await recorder.events.map(\.outcome) == [.failed])
    }

    @Test func answersSignalingNamesLocally() async throws {
        let resolver = StubResolver()
        let handler = makeHandler(FilterPolicy(), resolver: resolver)
        #expect(await handler.answer(makeQuery("use-application-dns.net"))?[3] == 0x83)
        #expect(await handler.answer(makeQuery("mask.icloud.com"))?[3] == 0x83)
        #expect(await handler.answer(makeQuery("_dns.resolver.arpa", type: 64))?[3] == 0x80)
        #expect(resolver.resolvedNames.isEmpty)
        _ = await makeHandler(FilterPolicy(allowsPrivateRelay: true), resolver: resolver).answer(makeQuery("mask.icloud.com"))
        #expect(resolver.resolvedNames == ["mask.icloud.com"])
    }

    @Test func recordsNothingForCancelledQuery() async throws {
        let recorder = EventRecorder()
        let handler = QueryHandler(
            policyStore: FilterPolicyStore(), resolver: StubResolver { _ in throw CancellationError() }, recorder: recorder)
        let response = try #require(await handler.answer(makeQuery("example.com")))
        #expect(response[3] & 0x0F == 2)
        #expect(await recorder.events.isEmpty)
    }
}
