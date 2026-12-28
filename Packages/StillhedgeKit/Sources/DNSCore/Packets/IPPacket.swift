struct IPPacket: Equatable {
    enum TransportProtocol: UInt8 {
        case tcp = 6
        case udp = 17
    }

    let source: [UInt8]
    let destination: [UInt8]
    let transport: TransportProtocol
    let payload: [UInt8]

    var isIPv6: Bool { source.count == 16 }
}
