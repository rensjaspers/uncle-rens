struct InternetChecksum {
    private var sum: UInt32 = 0

    mutating func add(_ bytes: some Collection<UInt8>) {
        var isHighByte = true
        for byte in bytes {
            if isHighByte { sum &+= UInt32(byte) << 8 } else { sum &+= UInt32(byte) }
            isHighByte.toggle()
            sum = (sum & 0xFFFF) + (sum >> 16)
        }
    }

    func finish() -> UInt16 {
        let folded = (sum & 0xFFFF) + (sum >> 16)
        return ~UInt16(truncatingIfNeeded: folded)
    }
}
