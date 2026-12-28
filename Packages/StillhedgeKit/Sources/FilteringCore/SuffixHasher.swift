struct SuffixHasher {
    private static let offsetBasis: UInt64 = 0xcbf2_9ce4_8422_2325
    private static let prime: UInt64 = 0x0000_0100_0000_01b3

    private(set) var state = Self.offsetBasis

    mutating func absorb(_ byte: UInt8) {
        state = (state ^ UInt64(byte)) &* Self.prime
    }

    func finish() -> UInt64 {
        var value = state
        value = (value ^ (value >> 30)) &* 0xbf58_476d_1ce4_e5b9
        value = (value ^ (value >> 27)) &* 0x94d0_49bb_1331_11eb
        return value ^ (value >> 31)
    }

    func hashSuffix(_ bytes: some BidirectionalCollection<UInt8>) -> UInt64 {
        var hasher = SuffixHasher()
        for byte in bytes.reversed() {
            hasher.absorb(byte)
        }
        return hasher.finish()
    }
}
