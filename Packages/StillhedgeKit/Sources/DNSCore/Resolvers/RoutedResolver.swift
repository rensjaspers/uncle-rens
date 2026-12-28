import Synchronization

public final class RoutedResolver: DNSResolving {
    private static let networkOnlyHostnames: Set<String> = ["ipv4only.arpa", "captive.apple.com"]

    private let network: any DNSResolving
    private let custom: (any DNSResolving)?
    private let networkHostnames: Set<String>
    private let fallsBackToNetwork: Bool
    private let isRetired = Atomic(false)

    public init(
        network: any DNSResolving, custom: (any DNSResolving)?, bootstrapHostname: String?, fallsBackToNetwork: Bool
    ) {
        self.network = network
        self.custom = custom
        self.fallsBackToNetwork = fallsBackToNetwork
        networkHostnames = Self.networkOnlyHostnames.union([bootstrapHostname].compactMap { $0 })
    }

    public func resolve(_ query: DNSQuery) async throws -> [UInt8] {
        guard let custom, !networkHostnames.contains(query.hostname) else { return try await network.resolve(query) }
        do {
            return try await custom.resolve(query)
        } catch where fallsBackToNetwork && !(error is CancellationError) {
            if isRetired.load(ordering: .sequentiallyConsistent) { throw CancellationError() }
            return try await network.resolve(query)
        }
    }

    public func retire() {
        isRetired.store(true, ordering: .sequentiallyConsistent)
        custom?.retire()
        network.retire()
    }
}
