struct DNSRecordScanner {
    struct Record {
        let owner: String
        let type: UInt16
        let recordClass: UInt16
        let data: Range<Int>
    }

    private let nameReader = DNSNameReader()

    func scanRecords(in message: [UInt8], from offset: Int, count: Int) -> [Record]? {
        var records: [Record] = []
        var position = offset
        for _ in 0..<count {
            guard let record = readRecord(in: message, at: position) else { return nil }
            records.append(record)
            position = record.data.upperBound
        }
        return records
    }

    private func readRecord(in message: [UInt8], at offset: Int) -> Record? {
        guard let name = nameReader.readName(from: message, at: offset),
            let type = message.readUInt16(at: name.end),
            let recordClass = message.readUInt16(at: name.end + 2),
            let length = message.readUInt16(at: name.end + 8)
        else { return nil }
        let start = name.end + 10
        guard start + Int(length) <= message.count else { return nil }
        return Record(owner: name.text, type: type, recordClass: recordClass, data: start..<start + Int(length))
    }
}
