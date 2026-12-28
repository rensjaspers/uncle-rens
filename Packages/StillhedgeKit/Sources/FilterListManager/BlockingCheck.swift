import FilteringCore
import SharedModels
import Storage

public protocol HostResolving: Sendable {
    func resolve(_ hostname: String) async -> [String]
}

@MainActor
public protocol BlockingConfirming: Sendable {
    func confirmBlocked(_ hostname: String) async -> Bool
}

public struct BlockingCheck: Sendable {
    public enum Result: Sendable, Equatable, CaseIterable {
        case working
        case notBlocking
        case inconclusive
        case unavailable
    }

    private static let candidates = ["criteo.com", "adnxs.com", "google-analytics.com", "tiktok.com", "unibet.com", "pornhub.com"]
    private static let allowedHostname = "www.apple.com"
    private static let blockedAddresses: Set<String> = ["0.0.0.0", "::"]

    private let container: SharedContainer
    private let resolver: any HostResolving
    private let probe = BlockingProbe()

    public init(container: SharedContainer, resolver: any HostResolving) {
        self.container = container
        self.resolver = resolver
    }

    public func run(confirmingWith tunnel: any BlockingConfirming) async -> Result {
        guard let hostname = findBlockedHostname() else { return .unavailable }
        let allowed = await resolver.resolve(Self.allowedHostname)
        if allowed.isEmpty { return .inconclusive }
        guard isBlocked(await resolver.resolve(hostname)), !isBlocked(allowed) else { return .notBlocking }
        if await tunnel.confirmBlocked(hostname) { return .working }
        return .notBlocking
    }

    private func findBlockedHostname() -> String? {
        let engine = EngineLoader(container: container).load().engine
        return Self.candidates.map(probe.makeHostname).first { engine.evaluate($0).isBlocked }
    }

    private func isBlocked(_ addresses: [String]) -> Bool {
        !addresses.isEmpty && Self.blockedAddresses.isSuperset(of: addresses)
    }
}
