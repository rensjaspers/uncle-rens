public struct DNSQuery: Sendable {
    static let headerSize = 12
    private static let defaultResponseSize = 512

    public let message: [UInt8]
    public let hostname: String
    public let type: UInt16
    public var id: UInt16 { UInt16(message[0]) << 8 | UInt16(message[1]) }
    let questionEnd: Int
    let maximumResponseSize: Int

    public init?(message: [UInt8]) {
        guard message.count > Self.headerSize, message[2] & 0xF8 == 0, message.readUInt16(at: 4) == 1,
            let name = DNSNameReader().readName(from: message, at: Self.headerSize),
            let type = message.readUInt16(at: name.end), message.readUInt16(at: name.end + 2) != nil
        else { return nil }
        self.message = message
        self.type = type
        hostname = name.text
        questionEnd = name.end + 4
        maximumResponseSize = Self.readResponseSize(from: message, questionEnd: questionEnd)
    }

    private static func readResponseSize(from message: [UInt8], questionEnd: Int) -> Int {
        let count = [6, 8, 10].reduce(0) { $0 + Int(message.readUInt16(at: $1) ?? 0) }
        let records = DNSRecordScanner().scanRecords(in: message, from: questionEnd, count: count) ?? []
        let options = records.first { $0.type == DNSRecordType.extensionOptions }
        return max(defaultResponseSize, Int(options?.recordClass ?? 0))
    }
}
