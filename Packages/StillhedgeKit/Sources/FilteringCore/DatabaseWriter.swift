import Foundation

struct DatabaseWriter {
    private let bucketCount: Int
    private let listCount: Int
    private var bucketOffsets: [UInt32] = []
    private var entries: [UInt8] = []
    private var strings: [UInt8] = []
    private var entryCount: UInt32 = 0

    init(bucketCount: Int, listIDs: [String]) {
        self.bucketCount = bucketCount
        listCount = listIDs.count
        bucketOffsets.reserveCapacity(bucketCount + 1)
        for listID in listIDs {
            appendString(listID.utf8.prefix(Int(UInt8.max)))
        }
    }

    mutating func beginBucket() {
        bucketOffsets.append(entryCount)
    }

    mutating func writeEntry(_ record: Record, pattern: ArraySlice<UInt8>) {
        Self.appendInteger(record.fingerprint, to: &entries)
        Self.appendInteger(UInt32(strings.count), to: &entries)
        Self.appendInteger(record.listIndex, to: &entries)
        entries.append(record.flags)
        entries.append(0)
        appendString(pattern)
        entryCount += 1
    }

    consuming func finish() -> Data {
        bucketOffsets.append(entryCount)
        let layout = DatabaseLayout(
            bucketCount: bucketCount, entryCount: Int(entryCount),
            stringsLength: strings.count, listCount: listCount
        )
        return sealWithChecksum(joinSections(for: layout), layout: layout)
    }

    private func joinSections(for layout: DatabaseLayout) -> [UInt8] {
        var output = makeHeader(for: layout)
        output.reserveCapacity(layout.totalSize)
        for offset in bucketOffsets { Self.appendInteger(offset, to: &output) }
        output.append(contentsOf: entries)
        output.append(contentsOf: strings)
        return output
    }

    private func makeHeader(for layout: DatabaseLayout) -> [UInt8] {
        var header: [UInt8] = []
        let fields = [
            DatabaseLayout.magic, DatabaseLayout.version, UInt32(layout.bucketCount),
            UInt32(layout.entryCount), UInt32(layout.stringsLength), UInt32(layout.listCount)
        ]
        for field in fields { Self.appendInteger(field, to: &header) }
        header.append(contentsOf: repeatElement(0, count: DatabaseLayout.headerSize - header.count))
        return header
    }

    private func sealWithChecksum(_ output: [UInt8], layout: DatabaseLayout) -> Data {
        var sealed = output
        let checksum = output.withUnsafeBytes { layout.computeChecksum(of: $0) }
        withUnsafeBytes(of: checksum.littleEndian) { bytes in
            let range = DatabaseLayout.checksumOffset..<DatabaseLayout.checksumOffset + 8
            sealed.replaceSubrange(range, with: bytes)
        }
        return Data(sealed)
    }

    private mutating func appendString(_ bytes: some Collection<UInt8>) {
        strings.append(UInt8(bytes.count))
        strings.append(contentsOf: bytes)
    }

    private static func appendInteger(_ value: some FixedWidthInteger, to output: inout [UInt8]) {
        withUnsafeBytes(of: value.littleEndian) { output.append(contentsOf: $0) }
    }
}
