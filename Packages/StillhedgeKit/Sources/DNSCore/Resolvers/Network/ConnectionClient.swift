#if canImport(Network)
    import Foundation
    import Network
    import Synchronization

    final class ConnectionClient: Sendable {
        private static let maximumMessageSize = 65_535

        private let connection: NWConnection
        private let queue: DispatchQueue

        init(connection: NWConnection, queue: DispatchQueue) {
            self.connection = connection
            self.queue = queue
        }

        func open() async throws {
            let pending = PendingValue<Void>()
            try await withTaskCancellationHandler {
                observeState(pending)
                try await pending.wait()
            } onCancel: {
                connection.cancel()
            }
        }

        func close() {
            connection.cancel()
        }

        func send(_ bytes: [UInt8], isFinal: Bool = false) async throws {
            let pending = PendingValue<Void>()
            let isCancelled = Mutex(false)
            try await withTaskCancellationHandler {
                try isCancelled.withLock { isCancelled in
                    guard !isCancelled else { throw CancellationError() }
                    submit(bytes, isFinal: isFinal, completion: pending)
                }
                try await pending.wait()
            } onCancel: { isCancelled.withLock { $0 = true } }
        }

        private func submit(_ bytes: [UInt8], isFinal: Bool, completion: PendingValue<Void>) {
            connection.send(
                content: Data(bytes), contentContext: selectContext(isFinal: isFinal), isComplete: true,
                completion: .contentProcessed { completion.resume(with: Result(error: $0)) })
        }

        func receiveDatagram() async throws -> [UInt8] {
            try await receive { connection, completion in
                connection.receiveMessage { data, _, _, error in completion(data, error) }
            }
        }

        func receiveLengthPrefixedMessage() async throws -> [UInt8] {
            let prefix = try await receiveExactly(2)
            return try await receiveExactly(Int(prefix[0]) << 8 | Int(prefix[1]))
        }

        private func receiveExactly(_ count: Int) async throws -> [UInt8] {
            guard count > 0 else { throw ResolverError.invalidResponse }
            let bytes = try await receive { connection, completion in
                connection.receive(minimumIncompleteLength: count, maximumLength: count) { data, _, _, error in
                    completion(data, error)
                }
            }
            guard bytes.count == count else { throw ResolverError.connectionClosed }
            return bytes
        }

        private func receive(
            using start: @escaping @Sendable (NWConnection, @escaping @Sendable (Data?, NWError?) -> Void) -> Void
        ) async throws -> [UInt8] {
            try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    start(connection) { data, error in
                        continuation.resume(with: self.makeResult(data: data, error: error))
                    }
                }
            } onCancel: {
                connection.cancel()
            }
        }

        private func makeResult(data: Data?, error: NWError?) -> Result<[UInt8], any Error> {
            if let data, !data.isEmpty { return .success([UInt8](data)) }
            return .failure(error ?? ResolverError.connectionClosed)
        }

        private func observeState(_ pending: PendingValue<Void>) {
            connection.stateUpdateHandler = { state in
                switch state {
                case .ready: pending.resume(with: .success(()))
                case .failed(let error), .waiting(let error): pending.resume(with: .failure(error))
                case .cancelled: pending.resume(with: .failure(CancellationError()))
                default: break
                }
            }
            connection.start(queue: queue)
        }

        private func selectContext(isFinal: Bool) -> NWConnection.ContentContext {
            if isFinal { return .finalMessage }
            return .defaultMessage
        }
    }

    extension Result where Success == Void, Failure == any Error {
        init(error: NWError?) {
            guard let error else {
                self = .success(())
                return
            }
            self = .failure(error)
        }
    }
#endif
