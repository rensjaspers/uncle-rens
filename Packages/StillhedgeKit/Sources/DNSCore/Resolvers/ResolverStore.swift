import Synchronization

public final class ResolverStore: DNSResolving {
    private static let maximumAttemptCount = 5

    private let current: Mutex<any DNSResolving>

    public init(_ resolver: any DNSResolving = FailoverResolver(transports: [])) {
        current = Mutex(resolver)
    }

    public func replace(with resolver: any DNSResolving) {
        current.withLock { current in
            current.retire()
            current = resolver
        }
    }

    public func resolve(_ query: DNSQuery) async throws -> [UInt8] {
        for _ in 1..<Self.maximumAttemptCount {
            do {
                return try await resolveOnce(query)
            } catch is CancellationError {
                try Task.checkCancellation()
            }
        }
        return try await resolveOnce(query)
    }

    private func resolveOnce(_ query: DNSQuery) async throws -> [UInt8] {
        let resolver = current.withLock { $0 }
        return try await resolver.resolve(query)
    }
}
