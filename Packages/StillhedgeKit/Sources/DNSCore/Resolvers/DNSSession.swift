protocol DNSSession: AnyObject, Sendable {
    func exchange(_ query: [UInt8]) async throws -> [UInt8]
    func retire() async
}
