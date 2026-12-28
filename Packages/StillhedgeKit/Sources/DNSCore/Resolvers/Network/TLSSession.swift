#if canImport(Network)
    import Foundation
    import Network

    actor TLSSession: DNSSession {
        private let client: ConnectionClient
        private var pending: [UInt16: PendingValue<[UInt8]>] = [:]
        private var lastID: UInt16 = 0
        private var isRetired = false
        private var isClosed = false

        private init(client: ConnectionClient) {
            self.client = client
        }

        static func open(hostname: String, port: UInt16) async throws -> TLSSession {
            let client = makeClient(hostname: hostname, port: port)
            do {
                try await client.open()
                try Task.checkCancellation()
            } catch {
                client.close()
                throw error
            }
            return makeSession(client)
        }

        private static func makeClient(hostname: String, port: UInt16) -> ConnectionClient {
            let connection = NWConnection(
                host: NWEndpoint.Host(hostname), port: NWEndpoint.Port(rawValue: port) ?? 853, using: .tls)
            return ConnectionClient(connection: connection, queue: DispatchQueue(label: "stillhedge.dns.tls"))
        }

        private static func makeSession(_ client: ConnectionClient) -> TLSSession {
            let session = TLSSession(client: client)
            Task { await session.receiveResponses() }
            return session
        }

        func exchange(_ query: [UInt8]) async throws -> [UInt8] {
            let (id, answer) = (try reserveID(), PendingValue<[UInt8]>())
            pending[id] = answer
            defer { forget(id) }
            var message = query
            message.writeBigEndian(id, at: 0)
            try await client.send([UInt8(message.count >> 8), UInt8(message.count & 0xFF)] + message)
            return try await Array(query.prefix(2)) + answer.wait().dropFirst(2)
        }

        func retire() {
            isRetired = true
            closeIfIdle()
        }

        private func reserveID() throws -> UInt16 {
            guard !isClosed, pending.count < Int(UInt16.max) else { throw ResolverError.connectionClosed }
            repeat { lastID &+= 1 } while pending[lastID] != nil
            return lastID
        }

        private func receiveResponses() async {
            while let response = try? await client.receiveLengthPrefixedMessage() {
                pending[response.readUInt16(at: 0) ?? 0]?.resume(with: .success(response))
            }
            close()
        }

        private func forget(_ id: UInt16) {
            pending[id] = nil
            closeIfIdle()
        }

        private func closeIfIdle() {
            if isRetired && pending.isEmpty { close() }
        }

        private func close() {
            isClosed = true
            client.close()
            pending.values.forEach { $0.resume(with: .failure(ResolverError.connectionClosed)) }
        }
    }
#endif
