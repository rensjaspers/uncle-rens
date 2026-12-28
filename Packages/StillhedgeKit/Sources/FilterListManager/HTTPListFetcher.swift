import Foundation
import HTTPTransfer
import SharedModels

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

public struct HTTPListFetcher: ListFetching {
    private static let requestTimeout = 30.0
    private static let resourceTimeout = 300.0

    public init() {}

    public func fetch(_ request: FetchRequest) async throws -> FetchResult {
        guard request.url.scheme?.lowercased() == "https" else { throw FilterListFailure.insecureAddress }
        let (data, response) = try await send(request)
        switch response.statusCode {
        case 304: return .notModified
        case 200: return makeResult(data: data, response: response)
        default: throw FilterListFailure.serverRejected
        }
    }

    private func send(_ request: FetchRequest) async throws -> (data: Data, response: HTTPURLResponse) {
        let client = BoundedHTTPClient(
            configuration: makeConfiguration(), maximumByteCount: request.maximumByteCount, redirectPolicy: .secureOnly)
        do {
            return try await client.send(makeURLRequest(for: request))
        } catch let error as HTTPTransferError {
            throw makeFailure(from: error)
        }
    }

    private func makeFailure(from error: HTTPTransferError) -> FilterListFailure {
        switch error {
        case .tooLarge: .tooLarge
        case .insecureRedirect: .insecureAddress
        case .invalidResponse: .unreachable
        }
    }

    private func makeResult(data: Data, response: HTTPURLResponse) -> FetchResult {
        .downloaded(
            data: data, entityTag: response.value(forHTTPHeaderField: "ETag"),
            lastModified: response.value(forHTTPHeaderField: "Last-Modified"))
    }

    private func makeConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = Self.requestTimeout
        configuration.timeoutIntervalForResource = Self.resourceTimeout
        configuration.httpAdditionalHeaders = ["User-Agent": "FilterListClient", "Accept-Language": "en"]
        return configuration
    }

    private func makeURLRequest(for request: FetchRequest) -> URLRequest {
        var urlRequest = URLRequest(url: request.url)
        urlRequest.cachePolicy = .reloadIgnoringLocalCacheData
        urlRequest.setValue(request.entityTag, forHTTPHeaderField: "If-None-Match")
        urlRequest.setValue(request.lastModified, forHTTPHeaderField: "If-Modified-Since")
        return urlRequest
    }
}
