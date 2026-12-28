public protocol DNSTransport: Sendable {
    func exchange(_ query: [UInt8]) async throws -> [UInt8]
    func retire() async
}

extension DNSTransport {
    public func retire() async {}
}
