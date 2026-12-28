import Synchronization
import Testing

@testable import DNSCore

final class PacketCollector: Sendable {
    private let packets = Mutex<[[UInt8]]>([])
    var all: [[UInt8]] { packets.withLock { $0 } }

    func collect(_ replies: [[UInt8]]) {
        packets.withLock { $0 += replies }
    }

    func clear() {
        packets.withLock { $0 = [] }
    }

    func waitForPackets(_ count: Int) async -> Bool {
        for _ in 0..<500 where all.count < count { try? await Task.sleep(for: .milliseconds(10)) }
        return all.count >= count
    }

    func takeAll() -> [[UInt8]] {
        packets.withLock { stored in
            defer { stored = [] }
            return stored
        }
    }
}

struct TCPClient {
    let client: [UInt8]
    let server: [UInt8]

    func makePacket(
        sequence: UInt32, acknowledgment: UInt32 = 0, flags: TCPSegment.Flags, window: UInt16 = 65_535,
        payload: [UInt8] = []
    ) -> [UInt8] {
        let flow = Flow(clientAddress: server, clientPort: 53, serverAddress: client, serverPort: 50_000)
        let segment = TCPSegment(
            sequence: sequence, acknowledgment: acknowledgment, flags: flags, window: window, payload: payload)
        return TCPCodec().encodeReply(segment, in: flow)
    }

    func readSegments(_ packets: [[UInt8]]) throws -> [TCPSegment] {
        try packets.map { bytes in
            let packet = try #require(IPPacketCodec().decode(bytes))
            #expect(IPPacketCodec().computeTransportChecksum(for: packet) == 0)
            return try #require(TCPCodec().decode(packet)).segment
        }
    }
}

final class TCPTestConnection: @unchecked Sendable {
    private let pipeline: PacketPipeline
    private let collector: PacketCollector
    private let tcp: TCPClient
    private let window: UInt16
    private var nextSequence: UInt32 = 1
    private(set) var nextAcknowledgment: UInt32 = 0

    init(_ pipeline: PacketPipeline, collector: PacketCollector, tcp: TCPClient, window: UInt16 = 65_535) async throws {
        self.pipeline = pipeline
        self.collector = collector
        self.tcp = tcp
        self.window = window
        await pipeline.process(
            tcp.makePacket(sequence: 0, flags: .synchronize, window: window), reply: collector.collect)
        nextAcknowledgment = try #require(try readSegments().first).sequence &+ 1
    }

    func makePacket(_ payload: [UInt8] = [], flags: TCPSegment.Flags = .acknowledge, window: UInt16? = nil) -> [UInt8] {
        defer { nextSequence += UInt32(payload.count) }
        return tcp.makePacket(
            sequence: nextSequence, acknowledgment: nextAcknowledgment, flags: flags, window: window ?? self.window,
            payload: payload)
    }

    func send(_ payload: [UInt8] = [], flags: TCPSegment.Flags = .acknowledge, window: UInt16? = nil) async {
        await pipeline.process(makePacket(payload, flags: flags, window: window), reply: collector.collect)
    }

    func sendQuery(_ hostname: String = "example.com") async {
        await send(makeStream(makeQuery(hostname)))
    }

    func deliver(_ packet: [UInt8]) async {
        await pipeline.process(packet, reply: collector.collect)
    }

    func readSegments() throws -> [TCPSegment] { try tcp.readSegments(collector.takeAll()) }

    func readStream() throws -> [UInt8] {
        let stream = try readSegments().flatMap(\.payload)
        nextAcknowledgment &+= UInt32(stream.count)
        return stream
    }
}
