import Foundation
import HTTPTransfer
import Testing

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

final class ChunkedProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url, let count = Int(url.lastPathComponent),
            let response = HTTPURLResponse(url: url, statusCode: 200, httpVersion: nil, headerFields: nil)
        else { return }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        for _ in 0..<count { client?.urlProtocol(self, didLoad: Data(repeating: 1, count: 100)) }
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

struct BoundedHTTPClientTests {
    private func send(chunkCount: Int) async throws -> Int { try await send(path: "\(chunkCount)") }

    private func send(path: String) async throws -> Int {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [ChunkedProtocol.self]
        let client = BoundedHTTPClient(configuration: configuration, maximumByteCount: 1000, redirectPolicy: .never)
        let url = try #require(URL(string: "https://example.com/\(path)"))
        return try await client.send(URLRequest(url: url)).data.count
    }

    @Test func acceptsBodyWithinLimit() async throws {
        #expect(try await send(chunkCount: 10) == 1000)
    }

    #if canImport(Darwin)
        @Test(.timeLimit(.minutes(1))) func finishesWhenCancelledAtAnyMoment() async {
            for delay in 0..<200 {
                let task = Task { try await send(chunkCount: 10) }
                try? await Task.sleep(for: .microseconds(delay * 5))
                task.cancel()
                _ = await task.result
            }
        }
    #endif

    @Test(.timeLimit(.minutes(1))) func finishesWhenCancelledWithoutResponse() async throws {
        let task = Task { try await send(path: "silent") }
        try await Task.sleep(for: .milliseconds(50))
        task.cancel()
        await #expect(throws: CancellationError.self) { try await task.value }
    }

    @Test func rejectsBodyWithoutDeclaredLength() async {
        await #expect(throws: HTTPTransferError.tooLarge) { try await send(chunkCount: 11) }
    }
}
