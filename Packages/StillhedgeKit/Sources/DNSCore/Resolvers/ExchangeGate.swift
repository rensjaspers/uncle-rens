import Synchronization

final class ExchangeGate: Sendable {
    typealias Exchange = Task<[UInt8], any Error>

    private struct State {
        var isClosed = false
        var lastID = 0
        var running: [Int: Exchange] = [:]
    }

    private let state = Mutex(State())

    var isClosed: Bool { state.withLock { $0.isClosed } }

    func run(_ operation: @escaping @Sendable () async throws -> [UInt8]) async throws -> [UInt8] {
        let permit = PendingValue<Void>()
        let (id, exchange) = try admit(operation, after: permit)
        defer { state.withLock { $0.running[id] = nil } }
        return try await withTaskCancellationHandler {
            permit.resume(with: .success(()))
            return try await exchange.value
        } onCancel: {
            permit.resume(with: .failure(CancellationError()))
            exchange.cancel()
        }
    }

    func close() {
        let running = state.withLock { state in
            state.isClosed = true
            return Array(state.running.values)
        }
        for exchange in running { exchange.cancel() }
    }

    private func admit(
        _ operation: @escaping @Sendable () async throws -> [UInt8], after permit: PendingValue<Void>
    ) throws -> (Int, Exchange) {
        try state.withLock { state in
            guard !state.isClosed else { throw CancellationError() }
            let exchange = makeExchange(operation, after: permit)
            state.lastID += 1
            state.running[state.lastID] = exchange
            return (state.lastID, exchange)
        }
    }

    private func makeExchange(
        _ operation: @escaping @Sendable () async throws -> [UInt8], after permit: PendingValue<Void>
    ) -> Exchange {
        Task {
            try await permit.wait()
            try Task.checkCancellation()
            return try await operation()
        }
    }
}
