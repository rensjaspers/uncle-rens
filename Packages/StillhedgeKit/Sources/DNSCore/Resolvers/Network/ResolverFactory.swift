#if canImport(Network)
    import SharedModels

    public struct ResolverFactory: Sendable {
        public init() {}

        public func makeResolver(
            settings: UpstreamSettings, networkAddresses: [String], fallsBackToNetwork: Bool
        ) -> any DNSResolving {
            RoutedResolver(
                network: FailoverResolver(transports: networkAddresses.map { PlainTransport(address: $0) }),
                custom: makeCustomResolver(settings),
                bootstrapHostname: settings.bootstrapHostname,
                fallsBackToNetwork: fallsBackToNetwork)
        }

        private func makeCustomResolver(_ settings: UpstreamSettings) -> (any DNSResolving)? {
            switch settings {
            case .system: nil
            case .plain(let addresses): FailoverResolver(transports: addresses.map { PlainTransport(address: $0) })
            case .https(let url): makeEncryptedResolver(HTTPSTransport(url: url))
            case .tls(let hostname, let port): makeEncryptedResolver(SessionTransport { try await TLSSession.open(hostname: hostname, port: port) })
            case .quic(let hostname, let port): makeEncryptedResolver(QUICTransport(hostname: hostname, port: port))
            }
        }

        private func makeEncryptedResolver(_ transport: any DNSTransport) -> FailoverResolver {
            FailoverResolver(transports: [transport], attemptTimeout: .seconds(4))
        }
    }
#endif
