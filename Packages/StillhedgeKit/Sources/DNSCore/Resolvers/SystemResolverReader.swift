import CSystemResolver

public struct SystemResolverReader: Sendable {
    public init() {}

    public func readAddresses(excluding excluded: Set<String>) -> [String] {
        let capacity = Int(STILLHEDGE_MAXIMUM_RESOLVERS)
        let length = Int(STILLHEDGE_ADDRESS_LENGTH)
        var storage = [CChar](repeating: 0, count: capacity * length)
        let count = storage.withUnsafeMutableBufferPointer { stillhedge_read_resolvers($0.baseAddress) }
        return (0..<Int(count)).map { readAddress(at: $0 * length, from: storage) }.filter { !excluded.contains($0) }
    }

    private func readAddress(at offset: Int, from storage: [CChar]) -> String {
        let bytes = storage[offset...].prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }
}
