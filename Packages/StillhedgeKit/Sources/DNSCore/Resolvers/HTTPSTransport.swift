import Foundation
import HTTPTransfer

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

public final class HTTPSTransport: DNSTransport {
    private static let contentType = "application/dns-message"
    private static let maximumResponseSize = 65_535

    private let url: URL
    private let client: BoundedHTTPClient

    public init(url: URL) {
        self.url = url
        client = BoundedHTTPClient(
            configuration: Self.makeConfiguration(), maximumByteCount: Self.maximumResponseSize, redirectPolicy: .never)
    }

    public func exchange(_ query: [UInt8]) async throws -> [UInt8] {
        var message = query
        message.writeBigEndian(0, at: 0)
        let (data, response) = try await client.send(makeRequest(body: Data(message)))
        guard response.statusCode == 200, data.count >= DNSQuery.headerSize else { throw ResolverError.invalidResponse }
        return Array(query.prefix(2)) + data.dropFirst(2)
    }

    private static func makeConfiguration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.httpMaximumConnectionsPerHost = 2
        return configuration
    }

    private func makeRequest(body: Data) -> URLRequest {
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue(Self.contentType, forHTTPHeaderField: "Content-Type")
        request.setValue(Self.contentType, forHTTPHeaderField: "Accept")
        return request
    }
}
