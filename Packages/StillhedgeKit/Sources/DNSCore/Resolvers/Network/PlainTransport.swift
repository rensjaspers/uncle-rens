#if canImport(Network)
    import Foundation
    import Network

    public struct PlainTransport: DNSTransport {
        private let host: NWEndpoint.Host
        private let port: NWEndpoint.Port
        private let queue = DispatchQueue(label: "stillhedge.dns.plain")
        private let inspector = DNSResponseInspector()

        public init(address: String, port: UInt16 = 53) {
            host = NWEndpoint.Host(address)
            self.port = NWEndpoint.Port(rawValue: port) ?? 53
        }

        public func exchange(_ query: [UInt8]) async throws -> [UInt8] {
            let response = try await exchangeDatagram(query)
            guard inspector.isTruncated(response) else { return response }
            return try await exchangeStream(query)
        }

        private func exchangeDatagram(_ query: [UInt8]) async throws -> [UInt8] {
            let client = makeClient(using: .udp)
            defer { client.close() }
            try await client.open()
            try await client.send(query)
            var response = try await client.receiveDatagram()
            while !inspector.isResponse(response, to: query) {
                response = try await client.receiveDatagram()
            }
            return response
        }

        private func exchangeStream(_ query: [UInt8]) async throws -> [UInt8] {
            let client = makeClient(using: .tcp)
            defer { client.close() }
            try await client.open()
            try await client.send([UInt8(query.count >> 8), UInt8(query.count & 0xFF)] + query)
            return try await client.receiveLengthPrefixedMessage()
        }

        private func makeClient(using parameters: NWParameters) -> ConnectionClient {
            ConnectionClient(connection: NWConnection(host: host, port: port, using: parameters), queue: queue)
        }
    }
#endif
