struct TCPCodec {
    private static let minimumHeaderSize = 20

    private let packetCodec = IPPacketCodec()

    func decode(_ packet: IPPacket) -> (flow: Flow, segment: TCPSegment)? {
        let bytes = packet.payload
        guard packet.transport == .tcp, bytes.count >= Self.minimumHeaderSize,
            let sourcePort = bytes.readUInt16(at: 0), let destinationPort = bytes.readUInt16(at: 2),
            let segment = decodeSegment(bytes)
        else { return nil }
        let flow = Flow(
            clientAddress: packet.source, clientPort: sourcePort,
            serverAddress: packet.destination, serverPort: destinationPort)
        return (flow, segment)
    }

    func encodeReply(_ segment: TCPSegment, in flow: Flow) -> [UInt8] {
        var bytes: [UInt8] = []
        bytes.appendBigEndian(flow.serverPort)
        bytes.appendBigEndian(flow.clientPort)
        bytes.appendBigEndian(segment.sequence)
        bytes.appendBigEndian(segment.acknowledgment)
        bytes += [UInt8((Self.minimumHeaderSize + segment.options.count) / 4) << 4, segment.flags.rawValue]
        bytes.appendBigEndian(segment.window)
        bytes += [0, 0, 0, 0] + segment.options + segment.payload
        bytes.writeBigEndian(packetCodec.computeTransportChecksum(for: makePacket(bytes, in: flow)), at: 16)
        return packetCodec.encode(makePacket(bytes, in: flow))
    }

    private func decodeSegment(_ bytes: [UInt8]) -> TCPSegment? {
        let headerSize = Int(bytes[12] >> 4) * 4
        guard headerSize >= Self.minimumHeaderSize, headerSize <= bytes.count,
            let sequence = bytes.readUInt32(at: 4), let acknowledgment = bytes.readUInt32(at: 8),
            let window = bytes.readUInt16(at: 14)
        else { return nil }
        return TCPSegment(
            sequence: sequence, acknowledgment: acknowledgment, flags: .init(rawValue: bytes[13]), window: window,
            options: Array(bytes[Self.minimumHeaderSize..<headerSize]), payload: Array(bytes[headerSize...]))
    }

    private func makePacket(_ payload: [UInt8], in flow: Flow) -> IPPacket {
        IPPacket(source: flow.serverAddress, destination: flow.clientAddress, transport: .tcp, payload: payload)
    }
}
