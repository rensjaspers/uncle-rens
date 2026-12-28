struct IPPacketCodec {
    private static let timeToLive: UInt8 = 64
    private static let ipv4HeaderSize = 20
    private static let ipv6HeaderSize = 40

    func decode(_ bytes: [UInt8]) -> IPPacket? {
        guard let first = bytes.first else { return nil }
        switch first >> 4 {
        case 4: return decodeIPv4(bytes)
        case 6: return decodeIPv6(bytes)
        default: return nil
        }
    }

    func encode(_ packet: IPPacket) -> [UInt8] {
        if packet.isIPv6 { return encodeIPv6(packet) }
        return encodeIPv4(packet)
    }

    func computeTransportChecksum(for packet: IPPacket) -> UInt16 {
        var checksum = InternetChecksum()
        checksum.add(packet.source)
        checksum.add(packet.destination)
        checksum.add([0, packet.transport.rawValue])
        checksum.add([UInt8(packet.payload.count >> 8), UInt8(packet.payload.count & 0xFF)])
        checksum.add(packet.payload)
        return checksum.finish()
    }

    private func decodeIPv4(_ bytes: [UInt8]) -> IPPacket? {
        guard bytes.count >= Self.ipv4HeaderSize, let total = bytes.readUInt16(at: 2),
            let fragment = bytes.readUInt16(at: 6), fragment & 0x3FFF == 0,
            let transport = IPPacket.TransportProtocol(rawValue: bytes[9])
        else { return nil }
        let headerSize = Int(bytes[0] & 0x0F) * 4
        guard headerSize >= Self.ipv4HeaderSize, Int(total) >= headerSize, bytes.count >= total else { return nil }
        return IPPacket(
            source: Array(bytes[12..<16]), destination: Array(bytes[16..<20]),
            transport: transport, payload: Array(bytes[headerSize..<Int(total)]))
    }

    private func decodeIPv6(_ bytes: [UInt8]) -> IPPacket? {
        guard bytes.count >= Self.ipv6HeaderSize, let length = bytes.readUInt16(at: 4),
            let transport = IPPacket.TransportProtocol(rawValue: bytes[6]),
            bytes.count >= Self.ipv6HeaderSize + Int(length)
        else { return nil }
        return IPPacket(
            source: Array(bytes[8..<24]), destination: Array(bytes[24..<40]),
            transport: transport, payload: Array(bytes[40..<40 + Int(length)]))
    }

    private func encodeIPv4(_ packet: IPPacket) -> [UInt8] {
        var header: [UInt8] = [0x45, 0]
        header.appendBigEndian(UInt16(Self.ipv4HeaderSize + packet.payload.count))
        header += [0, 0, 0x40, 0, Self.timeToLive, packet.transport.rawValue, 0, 0]
        header += packet.source + packet.destination
        var checksum = InternetChecksum()
        checksum.add(header)
        header.writeBigEndian(checksum.finish(), at: 10)
        return header + packet.payload
    }

    private func encodeIPv6(_ packet: IPPacket) -> [UInt8] {
        var header: [UInt8] = [0x60, 0, 0, 0]
        header.appendBigEndian(UInt16(packet.payload.count))
        header += [packet.transport.rawValue, Self.timeToLive]
        return header + packet.source + packet.destination + packet.payload
    }
}
