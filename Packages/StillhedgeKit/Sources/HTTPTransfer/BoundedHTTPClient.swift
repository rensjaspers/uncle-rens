import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

public final class BoundedHTTPClient: Sendable {
    private let delegate: TransferDelegate
    private let session: URLSession

    public init(configuration: URLSessionConfiguration, maximumByteCount: Int, redirectPolicy: RedirectPolicy) {
        delegate = TransferDelegate(maximumByteCount: maximumByteCount, redirectPolicy: redirectPolicy)
        session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)
    }

    deinit {
        session.finishTasksAndInvalidate()
    }

    public func send(_ request: URLRequest) async throws -> (data: Data, response: HTTPURLResponse) {
        let task = session.dataTask(with: request)
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                delegate.register(continuation, for: task)
                if Task.isCancelled { delegate.cancel(task) } else { delegate.start(task) }
            }
        } onCancel: {
            delegate.cancel(task)
        }
    }
}
