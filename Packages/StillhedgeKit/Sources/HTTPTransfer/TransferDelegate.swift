import Foundation
import Synchronization

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

final class TransferDelegate: NSObject, URLSessionDataDelegate, Sendable {
    typealias Output = (data: Data, response: HTTPURLResponse)

    private struct Transfer {
        let continuation: CheckedContinuation<Output, any Error>
        var data = Data()
        var response: HTTPURLResponse?
        var failure: HTTPTransferError?
    }

    private let maximumByteCount: Int
    private let redirectPolicy: RedirectPolicy
    private let transfers = Mutex<[Int: Transfer]>([:])

    init(maximumByteCount: Int, redirectPolicy: RedirectPolicy) {
        self.maximumByteCount = maximumByteCount
        self.redirectPolicy = redirectPolicy
    }

    func register(_ continuation: CheckedContinuation<Output, any Error>, for task: URLSessionTask) {
        transfers.withLock { $0[task.taskIdentifier] = Transfer(continuation: continuation) }
    }

    func urlSession(
        _ session: URLSession, dataTask: URLSessionDataTask, didReceive response: URLResponse,
        completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void
    ) {
        guard let response = response as? HTTPURLResponse, response.expectedContentLength <= maximumByteCount else {
            fail(dataTask, with: .tooLarge)
            return completionHandler(.cancel)
        }
        transfers.withLock { $0[dataTask.taskIdentifier]?.response = response }
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        if store(data, of: dataTask) { return }
        fail(dataTask, with: .tooLarge)
        dataTask.cancel()
    }

    private func store(_ data: Data, of task: URLSessionTask) -> Bool {
        transfers.withLock { transfers in
            let count = transfers[task.taskIdentifier]?.data.count ?? 0
            guard count + data.count <= maximumByteCount else { return false }
            transfers[task.taskIdentifier]?.data.append(data)
            return true
        }
    }

    func start(_ task: URLSessionTask) {
        transfers.withLock { if $0[task.taskIdentifier] != nil { task.resume() } }
    }

    func cancel(_ task: URLSessionTask) {
        guard let transfer = transfers.withLock({ $0.removeValue(forKey: task.taskIdentifier) }) else { return }
        task.cancel()
        transfer.continuation.resume(throwing: CancellationError())
    }

    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void
    ) {
        if redirectPolicy == .never { return completionHandler(nil) }
        guard request.url?.scheme?.lowercased() == "https" else {
            fail(task, with: .insecureRedirect)
            return completionHandler(nil)
        }
        completionHandler(request)
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        guard let transfer = transfers.withLock({ $0.removeValue(forKey: task.taskIdentifier) }) else { return }
        transfer.continuation.resume(with: makeResult(from: transfer, error: error))
    }

    private func fail(_ task: URLSessionTask, with failure: HTTPTransferError) {
        transfers.withLock { $0[task.taskIdentifier]?.failure = failure }
    }

    private func makeResult(from transfer: Transfer, error: (any Error)?) -> Result<Output, any Error> {
        if let failure = transfer.failure { return .failure(failure) }
        if let error { return .failure(error) }
        guard let response = transfer.response else { return .failure(HTTPTransferError.invalidResponse) }
        return .success((transfer.data, response))
    }
}
