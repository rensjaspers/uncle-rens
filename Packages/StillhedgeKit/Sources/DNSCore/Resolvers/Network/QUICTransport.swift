#if canImport(Network)
    import Foundation
    import Network

    struct QUICTransport: DNSTransport {
        private static let applicationProtocol = "doq"

        private let endpoint: NWEndpoint
        private let queue = DispatchQueue(label: "stillhedge.dns.quic")

        init(hostname: String, port: UInt16) {
            endpoint = .hostPort(host: NWEndpoint.Host(hostname), port: NWEndpoint.Port(rawValue: port) ?? 853)
        }

        func exchange(_ query: [UInt8]) async throws -> [UInt8] {
            let client = ConnectionClient(connection: NWConnection(to: endpoint, using: makeParameters()), queue: queue)
            defer { client.close() }
            var message = query
            message.writeBigEndian(0, at: 0)
            try await client.open()
            try await client.send([UInt8(message.count >> 8), UInt8(message.count & 0xFF)] + message, isFinal: true)
            let response = try await client.receiveLengthPrefixedMessage()
            guard response.readUInt16(at: 0) == 0 else { throw ResolverError.invalidResponse }
            return Array(query.prefix(2)) + response.dropFirst(2)
        }

        private func makeParameters() -> NWParameters {
            let options = NWProtocolQUIC.Options(alpn: [Self.applicationProtocol])
            options.direction = .bidirectional
            return NWParameters(quic: options)
        }
    }
#endif
