extension Collection where Element == UInt8, Index == Int {
    func readUInt16(at offset: Int) -> UInt16? {
        let index = startIndex + offset
        guard offset >= 0, index + 1 < endIndex else { return nil }
        return UInt16(self[index]) << 8 | UInt16(self[index + 1])
    }

    func readUInt32(at offset: Int) -> UInt32? {
        guard let high = readUInt16(at: offset), let low = readUInt16(at: offset + 2) else { return nil }
        return UInt32(high) << 16 | UInt32(low)
    }
}

extension [UInt8] {
    mutating func appendBigEndian(_ value: some FixedWidthInteger) {
        Swift.withUnsafeBytes(of: value.bigEndian) { append(contentsOf: $0) }
    }

    mutating func writeBigEndian(_ value: UInt16, at offset: Int) {
        self[offset] = UInt8(value >> 8)
        self[offset + 1] = UInt8(value & 0xFF)
    }
}
