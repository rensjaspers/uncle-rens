#if canImport(Network)
    import Foundation
    import Network
    import SharedModels
    import Testing

    @testable import DNSCore

    struct NetworkTransportTests {
        private static let isLive = ProcessInfo.processInfo.environment["STILLHEDGE_LIVE_TESTS"] != nil

        private func startServer(_ handler: @escaping @Sendable ([UInt8]) -> [UInt8]) async throws -> (NWListener, UInt16) {
            let listener = try NWListener(using: .udp, on: .any)
            listener.newConnectionHandler = { connection in
                connection.start(queue: .global())
                connection.receiveMessage { data, _, _, _ in
                    guard let data else { return }
                    connection.send(content: Data(handler([UInt8](data))), completion: .idempotent)
                }
            }
            return (listener, await waitForPort(of: listener))
        }

        private func waitForPort(of listener: NWListener) async -> UInt16 {
            await withCheckedContinuation { continuation in
                listener.stateUpdateHandler = { state in
                    if case .ready = state { continuation.resume(returning: listener.port?.rawValue ?? 0) }
                }
                listener.start(queue: .global())
            }
        }

        @Test func exchangesPlainDatagrams() async throws {
            let (listener, port) = try await startServer { message in
                DNSQuery(message: message).map { makeAnswer(to: $0) } ?? []
            }
            defer { listener.cancel() }
            let query = makeQuery("example.com")
            let response = try await PlainTransport(address: "127.0.0.1", port: port).exchange(query)
            #expect(DNSResponseInspector().isResponse(response, to: query))
        }

        @Test func timesOutWhenServerIsSilent() async throws {
            let (listener, port) = try await startServer { _ in [0] }
            defer { listener.cancel() }
            let resolver = FailoverResolver(
                transports: [PlainTransport(address: "127.0.0.1", port: port)], attemptTimeout: .milliseconds(200))
            let query = try #require(DNSQuery(message: makeQuery("example.com")))
            await #expect(throws: (any Error).self) { try await resolver.resolve(query) }
        }

        @Test(.enabled(if: isLive), arguments: [
            "https://dns.quad9.net/dns-query", "tls://dns.quad9.net", "quic://dns.adguard-dns.com",
            "quic://dns.nextdns.io", "9.9.9.9"
        ])
        func resolvesThroughLiveUpstream(address: String) async throws {
            let settings = try #require(UpstreamAddressParser().parse(address))
            let resolver = ResolverFactory().makeResolver(
                settings: settings, networkAddresses: [], fallsBackToNetwork: false)
            for _ in 0..<3 {
                let query = try #require(DNSQuery(message: makeQuery("example.com", responseSize: 1232)))
                let response = try await resolver.resolve(query)
                #expect((response.readUInt16(at: 6) ?? 0) > 0)
            }
        }

        @Test func readsSystemResolvers() {
            #expect(!SystemResolverReader().readAddresses(excluding: []).isEmpty)
        }
    }
#endif
