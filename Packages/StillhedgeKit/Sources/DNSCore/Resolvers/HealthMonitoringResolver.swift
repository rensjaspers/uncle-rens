import Synchronization

public final class HealthMonitoringResolver: DNSResolving {
    private static let failureThreshold = 5

    private struct Health {
        var failureCount = 0
        var isHealthy: Bool { failureCount < HealthMonitoringResolver.failureThreshold }
    }

    public let healthChanges: AsyncStream<Bool>

    private let resolver: any DNSResolving
    private let continuation: AsyncStream<Bool>.Continuation
    private let health = Mutex(Health())

    public init(resolver: any DNSResolving) {
        self.resolver = resolver
        (healthChanges, continuation) = AsyncStream<Bool>.makeStream()
    }

    public func resolve(_ query: DNSQuery) async throws -> [UInt8] {
        do {
            let response = try await resolver.resolve(query)
            update { $0.failureCount = 0 }
            return response
        } catch let error as CancellationError {
            throw error
        } catch {
            update { $0.failureCount += 1 }
            throw error
        }
    }

    private func update(_ change: (inout Health) -> Void) {
        health.withLock { health in
            let previous = health.isHealthy
            change(&health)
            if health.isHealthy != previous { continuation.yield(health.isHealthy) }
        }
    }
}
