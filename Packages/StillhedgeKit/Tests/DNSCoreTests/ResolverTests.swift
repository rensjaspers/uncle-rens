import Foundation
import SharedModels
import Synchronization
import Testing

@testable import DNSCore

struct ResolverTests {
    private func makeParsedQuery(_ name: String = "example.com") throws -> DNSQuery {
        try #require(DNSQuery(message: makeQuery(name)))
    }

    private func answer(_ message: [UInt8]) throws -> [UInt8] {
        makeAnswer(to: try #require(DNSQuery(message: message)))
    }

    @Test func retriesSingleTransportOnceAfterTimeout() async throws {
        let transport = StubTransport { query, call in
            if call == 1 { try await Task.sleep(for: .seconds(30)) }
            return try answer(query)
        }
        let resolver = FailoverResolver(transports: [transport], attemptTimeout: .milliseconds(50))
        let response = try await resolver.resolve(makeParsedQuery())
        #expect(response.readUInt16(at: 0) == 0x1234)
        #expect(transport.callCount == 2)
    }

    @Test func remembersWorkingTransport() async throws {
        let broken = StubTransport { _, _ in throw ResolverError.connectionClosed }
        let working = StubTransport { query, _ in try answer(query) }
        let resolver = FailoverResolver(transports: [broken, working])
        for _ in 0..<3 { _ = try await resolver.resolve(makeParsedQuery()) }
        #expect(broken.callCount == 1)
        #expect(working.callCount == 3)
    }

    @Test func rejectsMismatchedResponses() async throws {
        let spoofed = StubTransport { query, _ in
            var response = try answer(query)
            response[0] ^= 0xFF
            return response
        }
        let otherQuestion = StubTransport { query, _ in
            Array(query.prefix(2)) + (try answer(makeQuery("other.com"))).dropFirst(2)
        }
        let resolver = FailoverResolver(transports: [spoofed, otherQuestion])
        await #expect(throws: ResolverError.invalidResponse) { try await resolver.resolve(makeParsedQuery()) }
    }

    @Test func reportsMissingUpstream() async throws {
        await #expect(throws: ResolverError.noUpstream) {
            try await FailoverResolver(transports: []).resolve(makeParsedQuery())
        }
    }

    @Test func routesBootstrapNamesToNetworkResolver() async throws {
        let network = StubResolver()
        let custom = StubResolver()
        let resolver = RoutedResolver(
            network: network, custom: custom, bootstrapHostname: UpstreamSettings.tls(hostname: "DNS.example.", port: 853).bootstrapHostname, fallsBackToNetwork: false)
        for name in ["dns.example", "ipv4only.arpa", "www.example"] {
            _ = try await resolver.resolve(makeParsedQuery(name))
        }
        #expect(network.resolvedNames == ["dns.example", "ipv4only.arpa"])
        #expect(custom.resolvedNames == ["www.example"])
    }

    @Test(arguments: [true, false])
    func fallsBackOnlyWhenAllowed(isAllowed: Bool) async throws {
        let network = StubResolver()
        let resolver = RoutedResolver(
            network: network, custom: StubResolver { _ in throw ResolverError.timedOut },
            bootstrapHostname: nil, fallsBackToNetwork: isAllowed)
        _ = try? await resolver.resolve(makeParsedQuery())
        #expect(network.resolvedNames.isEmpty != isAllowed)
    }

    @Test func triesNextServerAfterServerFailure() async throws {
        let failing = StubTransport { query, _ in Array(try answer(query).prefix(3)) + [0x82] + (try answer(query)).dropFirst(4) }
        let working = StubTransport { query, _ in try answer(query) }
        let response = try await FailoverResolver(transports: [failing, working]).resolve(makeParsedQuery())
        #expect(response[3] == 0x80)
        await #expect(throws: ResolverError.serverFailure) {
            try await FailoverResolver(transports: [failing]).resolve(makeParsedQuery())
        }
    }

    @Test func reportsLostAndRestoredResolver() async throws {
        let failures = Mutex(7)
        let monitor = HealthMonitoringResolver(resolver: StubResolver { query in
            if failures.withLock({ $0 -= 1; return $0 >= 0 }) { throw ResolverError.timedOut }
            return makeAnswer(to: query)
        })
        for _ in 0..<8 { _ = try? await monitor.resolve(makeParsedQuery()) }
        var changes = monitor.healthChanges.makeAsyncIterator()
        #expect(await changes.next() == false)
        #expect(await changes.next() == true)
    }
}
