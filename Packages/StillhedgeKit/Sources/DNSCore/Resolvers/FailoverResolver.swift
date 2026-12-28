import Synchronization

public final class FailoverResolver: DNSResolving {
    private let transports: [any DNSTransport]
    private let attemptTimeout: Duration
    private let deadlineRunner = DeadlineRunner()
    private let inspector = DNSResponseInspector()
    private let preferredIndex = Mutex(0)
    private let gate = ExchangeGate()

    public init(transports: [any DNSTransport], attemptTimeout: Duration = .seconds(2)) {
        self.transports = transports
        self.attemptTimeout = attemptTimeout
    }

    public func resolve(_ query: DNSQuery) async throws -> [UInt8] {
        var lastError: any Error = ResolverError.noUpstream
        for index in makeAttemptOrder() {
            try requireActive()
            do { return try await attempt(query, transportIndex: index) } catch { lastError = error }
        }
        try requireActive()
        throw lastError
    }

    public func retire() {
        gate.close()
        Task { for transport in transports { await transport.retire() } }
    }

    private func requireActive() throws {
        try Task.checkCancellation()
        if gate.isClosed { throw CancellationError() }
    }

    private func makeAttemptOrder() -> [Int] {
        if transports.count == 1 { return [0, 0] }
        let first = preferredIndex.withLock { $0 }
        return transports.indices.map { (first + $0) % transports.count }
    }

    private func attempt(_ query: DNSQuery, transportIndex: Int) async throws -> [UInt8] {
        let transport = transports[transportIndex]
        var outgoing = query.message
        outgoing.writeBigEndian(UInt16.random(in: .min ... .max), at: 0)
        let request = outgoing
        var response = try await exchange(request, through: transport)
        try validate(response, to: request)
        preferredIndex.withLock { $0 = transportIndex }
        response.writeBigEndian(query.id, at: 0)
        return response
    }

    private func exchange(_ request: [UInt8], through transport: any DNSTransport) async throws -> [UInt8] {
        try await deadlineRunner.run(within: attemptTimeout) { [gate] in
            try await gate.run { try await transport.exchange(request) }
        }
    }

    private func validate(_ response: [UInt8], to request: [UInt8]) throws {
        try requireActive()
        guard inspector.isResponse(response, to: request) else { throw ResolverError.invalidResponse }
        guard !inspector.isUnanswered(response) else { throw ResolverError.serverFailure }
    }
}
