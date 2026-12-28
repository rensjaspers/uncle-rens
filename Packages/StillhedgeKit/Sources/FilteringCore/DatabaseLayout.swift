struct DatabaseLayout {
    static let magic: UInt32 = 0x4244_5753
    static let version: UInt32 = 1
    static let headerSize = 64
    static let checksumOffset = 32
    static let entrySize = 12

    let bucketCount: Int
    let entryCount: Int
    let stringsLength: Int
    let listCount: Int

    var entriesOffset: Int { Self.headerSize + (bucketCount + 1) * 4 }
    var stringsOffset: Int { entriesOffset + entryCount * Self.entrySize }
    var totalSize: Int { stringsOffset + stringsLength }

    init(bucketCount: Int, entryCount: Int, stringsLength: Int, listCount: Int) {
        self.bucketCount = bucketCount
        self.entryCount = entryCount
        self.stringsLength = stringsLength
        self.listCount = listCount
    }

    init(validating bytes: UnsafeRawBufferPointer) throws(FilterDatabaseError) {
        guard bytes.count >= Self.headerSize else { throw .truncated }
        guard bytes.readUInt32(at: 0) == Self.magic else { throw .invalidMagic }
        guard bytes.readUInt32(at: 4) == Self.version else { throw .unsupportedVersion }
        self.init(
            bucketCount: Int(bytes.readUInt32(at: 8)), entryCount: Int(bytes.readUInt32(at: 12)),
            stringsLength: Int(bytes.readUInt32(at: 16)), listCount: Int(bytes.readUInt32(at: 20))
        )
        guard totalSize == bytes.count else { throw .truncated }
        guard bucketCount.nonzeroBitCount == 1 else { throw .corrupted }
    }

    func computeChecksum(of bytes: UnsafeRawBufferPointer) -> UInt64 {
        var checksum: UInt64 = 0x9e37_79b9_7f4a_7c15
        for offset in stride(from: 0, to: Self.checksumOffset, by: 8) {
            checksum = mix(checksum, bytes.readUInt64(at: offset))
        }
        for offset in stride(from: Self.headerSize, to: bytes.count, by: 8) {
            checksum = mix(checksum, readPaddedWord(from: bytes, at: offset))
        }
        return checksum
    }

    private func mix(_ checksum: UInt64, _ word: UInt64) -> UInt64 {
        let value = (checksum ^ word) &* 0x0000_0100_0000_01b3
        return value ^ (value >> 29)
    }

    private func readPaddedWord(from bytes: UnsafeRawBufferPointer, at offset: Int) -> UInt64 {
        if offset + 8 <= bytes.count { return bytes.readUInt64(at: offset) }
        return bytes[offset...].reduce(0) { ($0 << 8) | UInt64($1) }
    }
}

extension UnsafeRawBufferPointer {
    func readUInt32(at offset: Int) -> UInt32 {
        UInt32(littleEndian: loadUnaligned(fromByteOffset: offset, as: UInt32.self))
    }

    func readUInt64(at offset: Int) -> UInt64 {
        UInt64(littleEndian: loadUnaligned(fromByteOffset: offset, as: UInt64.self))
    }

    func readUInt16(at offset: Int) -> UInt16 {
        UInt16(littleEndian: loadUnaligned(fromByteOffset: offset, as: UInt16.self))
    }
}
