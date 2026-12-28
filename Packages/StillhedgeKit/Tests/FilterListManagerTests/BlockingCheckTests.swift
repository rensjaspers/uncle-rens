import FilteringCore
import SharedModels
import Storage
import Testing

@testable import FilterListManager

struct BlockingCheckTests {
    private struct StubResolver: HostResolving {
        let blocked: [String]
        let allowed: [String]

        func resolve(_ hostname: String) async -> [String] {
            if BlockingProbe().recognizes(hostname) { return blocked }
            return allowed
        }
    }

    private struct StubConfirmation: BlockingConfirming {
        let isConfirmed: Bool

        func confirmBlocked(_ hostname: String) async -> Bool { isConfirmed && BlockingProbe().recognizes(hostname) }
    }

    private func check(rules: String, blocked: [String], allowed: [String], isConfirmed: Bool = true) async throws -> BlockingCheck.Result {
        let container = try makeContainer()
        let service = FilterUpdateService(container: container, fetcher: StubFetcher { _ in makeDownload(rules) })
        _ = try await service.update(isUserInitiated: true)
        return await BlockingCheck(container: container, resolver: StubResolver(blocked: blocked, allowed: allowed))
            .run(confirmingWith: StubConfirmation(isConfirmed: isConfirmed))
    }

    @Test(arguments: [
        (["0.0.0.0", "::"], ["192.0.2.1"], BlockingCheck.Result.working), ([], ["192.0.2.1"], .notBlocking),
        (["192.0.2.9"], ["192.0.2.1"], .notBlocking), ([], [], .inconclusive), (["0.0.0.0"], ["0.0.0.0"], .notBlocking)
    ])
    func comparesBlockedAndAllowedAddress(blocked: [String], allowed: [String], expected: BlockingCheck.Result) async throws {
        #expect(try await check(rules: "||criteo.com^", blocked: blocked, allowed: allowed) == expected)
    }

    @Test func requiresConfirmationByTunnel() async throws {
        let result = try await check(
            rules: "||criteo.com^", blocked: ["0.0.0.0"], allowed: ["192.0.2.1"], isConfirmed: false)
        #expect(result == .notBlocking)
    }

    @Test func isUnavailableWithoutKnownBlockedAddress() async throws {
        #expect(try await check(rules: "||other.example^", blocked: ["0.0.0.0"], allowed: ["192.0.2.1"]) == .unavailable)
    }
}
