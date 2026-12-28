struct DNSResponseInspector {
    private static let internetClass: UInt16 = 1
    private static let maximumAliasCount = 16
    private static let responseBit: UInt8 = 0x80
    private static let operationMask: UInt8 = 0x78
    private static let truncationBit: UInt8 = 0x02
    private static let codeMask: UInt8 = 0x0F
    private static let unansweredCodes: Set<UInt8> = [2, 5]

    private let nameReader = DNSNameReader()
    private let scanner = DNSRecordScanner()

    func isTruncated(_ response: [UInt8]) -> Bool {
        response.count > 2 && response[2] & Self.truncationBit != 0
    }

    func isUnanswered(_ response: [UInt8]) -> Bool {
        response.count > 3 && Self.unansweredCodes.contains(response[3] & Self.codeMask)
    }

    func isResponse(_ response: [UInt8], to query: [UInt8]) -> Bool {
        guard response.count >= DNSQuery.headerSize, query.count >= DNSQuery.headerSize else { return false }
        guard response[2] & Self.responseBit != 0, response.prefix(2) == query.prefix(2) else { return false }
        guard response[2] & Self.operationMask == query[2] & Self.operationMask else { return false }
        if response.readUInt16(at: 4) == 0 { return isErrorWithoutRecords(response) }
        return response.readUInt16(at: 4) == 1 && hasSameQuestion(response, query)
    }

    private func isErrorWithoutRecords(_ response: [UInt8]) -> Bool {
        response.count == DNSQuery.headerSize && response[3] & Self.codeMask != 0 && response[6...].allSatisfy { $0 == 0 }
    }

    func readCanonicalNames(from response: [UInt8]) -> [String] {
        guard let count = response.readUInt16(at: 6), count > 0,
            let question = nameReader.readName(from: response, at: DNSQuery.headerSize),
            let records = scanner.scanRecords(in: response, from: question.end + 4, count: Int(count))
        else { return [] }
        return followAliases(from: question.text, targets: collectAliases(records, in: response))
    }

    private func collectAliases(_ records: [DNSRecordScanner.Record], in response: [UInt8]) -> [String: String] {
        var targets: [String: String] = [:]
        for record in records where record.type == DNSRecordType.canonicalName {
            guard record.recordClass == Self.internetClass, targets[record.owner] == nil,
                let target = nameReader.readName(from: response, at: record.data.lowerBound),
                target.end == record.data.upperBound
            else { continue }
            targets[record.owner] = target.text
        }
        return targets
    }

    private func followAliases(from hostname: String, targets: [String: String]) -> [String] {
        var names: [String] = []
        var current = hostname
        while names.count < Self.maximumAliasCount, let next = targets[current] {
            names.append(next)
            current = next
        }
        return names
    }

    private func hasSameQuestion(_ response: [UInt8], _ query: [UInt8]) -> Bool {
        guard let answered = nameReader.readName(from: response, at: DNSQuery.headerSize),
            let asked = nameReader.readName(from: query, at: DNSQuery.headerSize),
            response.count >= answered.end + 4, query.count >= asked.end + 4
        else { return false }
        return answered.text == asked.text
            && response[answered.end..<answered.end + 4] == query[asked.end..<asked.end + 4]
    }
}
