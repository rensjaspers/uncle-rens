public protocol DNSResolving: Sendable {
    func resolve(_ query: DNSQuery) async throws -> [UInt8]
    func retire()
}

extension DNSResolving {
    public func retire() {}
}
