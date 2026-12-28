struct TCPSegment: Equatable {
    struct Flags: OptionSet {
        let rawValue: UInt8
        static let finish = Flags(rawValue: 0x01)
        static let synchronize = Flags(rawValue: 0x02)
        static let reset = Flags(rawValue: 0x04)
        static let push = Flags(rawValue: 0x08)
        static let acknowledge = Flags(rawValue: 0x10)
    }

    var sequence: UInt32
    var acknowledgment: UInt32
    var flags: Flags
    var window: UInt16
    var options: [UInt8] = []
    var payload: [UInt8] = []

    var sequenceLength: UInt32 {
        var length = UInt32(payload.count)
        if flags.contains(.synchronize) { length += 1 }
        if flags.contains(.finish) { length += 1 }
        return length
    }
}
