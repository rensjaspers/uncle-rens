struct UDPCodec {
    private static let headerSize = 8

    private let packetCodec = IPPacketCodec()

    func decode(_ packet: IPPacket) -> (flow: Flow, payload: [UInt8])? {
        guard packet.transport == .udp, let sourcePort = packet.payload.readUInt16(at: 0),
            let destinationPort = packet.payload.readUInt16(at: 2),
            let length = packet.payload.readUInt16(at: 4).map(Int.init),
            length >= Self.headerSize, length <= packet.payload.count
        else { return nil }
        let flow = Flow(
            clientAddress: packet.source, clientPort: sourcePort,
            serverAddress: packet.destination, serverPort: destinationPort)
        return (flow, Array(packet.payload[Self.headerSize..<length]))
    }

    func encodeReply(_ payload: [UInt8], in flow: Flow) -> [UInt8] {
        var datagram: [UInt8] = []
        datagram.appendBigEndian(flow.serverPort)
        datagram.appendBigEndian(flow.clientPort)
        datagram.appendBigEndian(UInt16(Self.headerSize + payload.count))
        datagram.appendBigEndian(UInt16(0))
        datagram += payload
        datagram.writeBigEndian(computeChecksum(of: datagram, in: flow), at: 6)
        return packetCodec.encode(makePacket(datagram, in: flow))
    }

    private func computeChecksum(of datagram: [UInt8], in flow: Flow) -> UInt16 {
        let checksum = packetCodec.computeTransportChecksum(for: makePacket(datagram, in: flow))
        if checksum == 0 { return 0xFFFF }
        return checksum
    }

    private func makePacket(_ payload: [UInt8], in flow: Flow) -> IPPacket {
        IPPacket(source: flow.serverAddress, destination: flow.clientAddress, transport: .udp, payload: payload)
    }
}
