struct DeadlineRunner {
    func run<Value: Sendable>(
        within duration: Duration, operation: @escaping @Sendable () async throws -> Value,
        discard: (Value) async -> Void = { _ in }
    ) async throws -> Value {
        try await withThrowingTaskGroup(of: Value.self) { group in
            group.addTask(operation: operation)
            group.addTask {
                try await Task.sleep(for: duration)
                throw ResolverError.timedOut
            }
            return try await takeFirst(from: &group, discard: discard)
        }
    }

    private func takeFirst<Value: Sendable>(
        from group: inout ThrowingTaskGroup<Value, any Error>, discard: (Value) async -> Void
    ) async throws -> Value {
        let first = await group.nextResult()
        group.cancelAll()
        while let late = await group.nextResult() {
            if case .success(let value) = late { await discard(value) }
        }
        guard let first else { throw ResolverError.timedOut }
        return try first.get()
    }
}
