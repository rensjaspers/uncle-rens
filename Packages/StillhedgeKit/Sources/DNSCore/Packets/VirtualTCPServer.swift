struct VirtualTCPServer {
    struct Reception {
        var packets: [[UInt8]] = []
        var messages: [[UInt8]] = []
        var connectionID: UInt64 = 0
    }

    static let idleTimeout = Duration.seconds(30)
    private static let maximumConnections = 32
    private static let ipv4SegmentOverhead = 40
    private static let ipv6SegmentOverhead = 60

    private let codec = TCPCodec()
    private let maximumPacketSize: Int
    private var connections: [Flow: VirtualTCPConnection] = [:]
    private var openingOrder: [Flow] = []
    private var lastActivity: [Flow: ContinuousClock.Instant] = [:]
    private let readInstant: @Sendable () -> ContinuousClock.Instant
    private var lastConnectionID: UInt64 = 0

    init(maximumPacketSize: Int, readInstant: @escaping @Sendable () -> ContinuousClock.Instant = { .now }) {
        self.maximumPacketSize = maximumPacketSize
        self.readInstant = readInstant
    }

    var connectionCount: Int { connections.count }

    mutating func receive(_ segment: TCPSegment, in flow: Flow) -> Reception {
        if segment.flags.contains(.reset) { close(flow) }
        if segment.flags.contains(.reset) { return Reception() }
        if segment.flags.contains(.synchronize) { return Reception(packets: open(flow, with: segment)) }
        guard var connection = connections[flow] else { return Reception(packets: makeReset(for: segment, in: flow)) }
        let result = connection.receive(segment)
        store(connection, for: flow)
        var reception = Reception(packets: encode(result.replies, in: flow), connectionID: connection.id)
        if hasConnection(connection.id, in: flow) { reception.messages = result.messages }
        return reception
    }

    mutating func send(_ message: [UInt8], over connectionID: UInt64, in flow: Flow) -> [[UInt8]] {
        guard var connection = connections[flow], connection.id == connectionID else { return [] }
        let segments = connection.send(message)
        store(connection, for: flow)
        return encode(segments, in: flow)
    }

    func hasConnection(_ connectionID: UInt64, in flow: Flow) -> Bool {
        connections[flow]?.id == connectionID
    }

    func findPendingDelivery(over connectionID: UInt64, in flow: Flow) -> VirtualTCPConnection.Delivery? {
        guard hasConnection(connectionID, in: flow) else { return nil }
        return connections[flow]?.pendingDelivery
    }

    mutating func closeIdleConnections() {
        if connections.isEmpty { return }
        let oldest = readInstant() - Self.idleTimeout
        for (flow, instant) in lastActivity where instant < oldest { close(flow) }
    }

    mutating func close(_ connectionID: UInt64, in flow: Flow) {
        if hasConnection(connectionID, in: flow) { close(flow) }
    }

    func makeUnacknowledgedPackets(over connectionID: UInt64, in flow: Flow) -> [[UInt8]] {
        guard let connection = connections[flow], connection.id == connectionID else { return [] }
        return encode(connection.makeUnacknowledgedSegments(), in: flow)
    }

    private mutating func open(_ flow: Flow, with segment: TCPSegment) -> [[UInt8]] {
        if let existing = connections[flow], existing.isRepeatedOpening(segment) {
            return encode([existing.makeSynchronizeReply()], in: flow)
        }
        close(flow)
        if connections.count >= Self.maximumConnections, let oldest = openingOrder.first { close(oldest) }
        let connection = makeConnection(for: flow, opening: segment)
        connections[flow] = connection
        lastActivity[flow] = readInstant()
        openingOrder.append(flow)
        return encode([connection.makeSynchronizeReply()], in: flow)
    }

    private mutating func makeConnection(for flow: Flow, opening segment: TCPSegment) -> VirtualTCPConnection {
        lastConnectionID += 1
        return VirtualTCPConnection(
            id: lastConnectionID, synchronize: segment, initialSequence: .random(in: .min ... .max),
            segmentSize: computeSegmentSize(for: flow))
    }

    private func encode(_ segments: [TCPSegment], in flow: Flow) -> [[UInt8]] {
        segments.map { codec.encodeReply($0, in: flow) }
    }

    private func computeSegmentSize(for flow: Flow) -> Int {
        if flow.clientAddress.count == 16 { return maximumPacketSize - Self.ipv6SegmentOverhead }
        return maximumPacketSize - Self.ipv4SegmentOverhead
    }

    private mutating func store(_ connection: VirtualTCPConnection, for flow: Flow) {
        if connection.hasFinished || connection.isOverflowing { return close(flow) }
        connections[flow] = connection
        lastActivity[flow] = readInstant()
    }

    private mutating func close(_ flow: Flow) {
        guard connections.removeValue(forKey: flow) != nil else { return }
        lastActivity[flow] = nil
        openingOrder.removeAll { $0 == flow }
    }

    private func makeReset(for segment: TCPSegment, in flow: Flow) -> [[UInt8]] {
        if segment.sequenceLength == 0 { return [] }
        let reset = TCPSegment(
            sequence: segment.acknowledgment, acknowledgment: segment.sequence &+ segment.sequenceLength,
            flags: [.reset, .acknowledge], window: 0)
        return [codec.encodeReply(reset, in: flow)]
    }
}
