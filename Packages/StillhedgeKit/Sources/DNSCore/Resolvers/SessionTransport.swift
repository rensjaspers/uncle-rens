actor SessionTransport: DNSTransport {
    typealias OpenSession = @Sendable () async throws -> any DNSSession

    private let openSession: OpenSession
    private let openingTimeout: Duration
    private let deadlineRunner = DeadlineRunner()
    private var current: (any DNSSession)?
    private var opening: Task<any DNSSession, any Error>?
    private var isRetired = false

    init(openingTimeout: Duration = .seconds(10), openSession: @escaping OpenSession) {
        self.openingTimeout = openingTimeout
        self.openSession = openSession
    }

    func exchange(_ query: [UInt8]) async throws -> [UInt8] {
        let session = try await findOrOpenSession()
        do {
            let response = try await session.exchange(query)
            if isRetired { await retire(session) }
            return response
        } catch {
            await retire(session)
            throw error
        }
    }

    func retire() async {
        isRetired = true
        opening?.cancel()
        if let current { await retire(current) }
    }

    private func findOrOpenSession() async throws -> any DNSSession {
        guard !isRetired else { throw CancellationError() }
        if let current { return current }
        let task = opening ?? startOpening()
        let pending = PendingValue<any DNSSession>()
        Task { pending.resume(with: await task.result) }
        return try await pending.wait()
    }

    private func startOpening() -> Task<any DNSSession, any Error> {
        let task = Task {
            defer { opening = nil }
            return try await keep(openBeforeDeadline())
        }
        opening = task
        return task
    }

    private func keep(_ session: any DNSSession) async throws -> any DNSSession {
        guard !isRetired else {
            await session.retire()
            throw CancellationError()
        }
        current = session
        return session
    }

    private func openBeforeDeadline() async throws -> any DNSSession {
        try await deadlineRunner.run(within: openingTimeout, operation: openSession) { await $0.retire() }
    }

    private func retire(_ session: any DNSSession) async {
        if current === session { current = nil }
        await session.retire()
    }
}
