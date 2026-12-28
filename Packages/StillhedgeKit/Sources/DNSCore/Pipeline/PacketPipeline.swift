public actor PacketPipeline {
    private struct QueryKey: Hashable {
        let flow: Flow
        let id: UInt16
        let hostname: String
        let type: UInt16
    }

    private static let dnsPort: UInt16 = 53
    private static let maximumInFlight = 512
    private static let ipv6DatagramOverhead = 48
    public static let defaultRetransmitDelays: [Duration] = [.seconds(1), .seconds(2), .seconds(4), .seconds(8)]

    private let handler: QueryHandler
    private let serverAddresses: Set<[UInt8]>
    private let packetCodec = IPPacketCodec()
    private let udpCodec = UDPCodec()
    private let tcpCodec = TCPCodec()
    private let responseBuilder = DNSResponseBuilder()
    private let datagramLimit: Int
    private let retransmitDelays: [Duration]
    private var tcpServer: VirtualTCPServer
    private var inFlight: Set<QueryKey> = []
    private var inFlightCount = 0
    private var watchedConnections: Set<UInt64> = []
    private var isStopped = false

    public init(
        handler: QueryHandler, serverAddresses: Set<[UInt8]>, maximumPacketSize: Int,
        retransmitDelays: [Duration] = defaultRetransmitDelays
    ) {
        self.handler = handler
        self.retransmitDelays = retransmitDelays
        self.serverAddresses = serverAddresses
        datagramLimit = maximumPacketSize - Self.ipv6DatagramOverhead
        tcpServer = VirtualTCPServer(maximumPacketSize: maximumPacketSize)
    }

    public func process(_ bytes: [UInt8], reply: @escaping @Sendable ([[UInt8]]) -> Void) async {
        guard let packet = packetCodec.decode(bytes), serverAddresses.contains(packet.destination) else { return }
        guard !isStopped, inFlightCount < Self.maximumInFlight else { return }
        tcpServer.closeIdleConnections()
        switch packet.transport {
        case .udp: await processDatagram(packet, reply: reply)
        case .tcp: await processSegment(packet, reply: reply)
        }
    }

    public func stop() {
        isStopped = true
    }

    private func processDatagram(_ packet: IPPacket, reply: @escaping @Sendable ([[UInt8]]) -> Void) async {
        guard let (flow, payload) = udpCodec.decode(packet), flow.serverPort == Self.dnsPort else { return }
        guard let query = DNSQuery(message: payload) else { return reply(makeFormatError(to: payload, in: flow)) }
        inFlightCount += 1
        defer { inFlightCount -= 1 }
        let key = QueryKey(flow: flow, id: query.id, hostname: query.hostname, type: query.type)
        guard inFlight.insert(key).inserted else { return }
        defer { inFlight.remove(key) }
        let response = await makeDatagramResponse(to: query)
        guard !isStopped else { return }
        reply([udpCodec.encodeReply(response, in: flow)])
    }

    private func makeFormatError(to payload: [UInt8], in flow: Flow) -> [[UInt8]] {
        guard let response = responseBuilder.makeFormatError(to: payload) else { return [] }
        return [udpCodec.encodeReply(response, in: flow)]
    }

    private func makeDatagramResponse(to query: DNSQuery) async -> [UInt8] {
        responseBuilder.truncateIfNeeded(await handler.answer(query), for: query, pathLimit: datagramLimit)
    }

    private func processSegment(_ packet: IPPacket, reply: @escaping @Sendable ([[UInt8]]) -> Void) async {
        guard let (flow, segment) = tcpCodec.decode(packet), flow.serverPort == Self.dnsPort else { return }
        let reception = tcpServer.receive(segment, in: flow)
        if !reception.packets.isEmpty { reply(reception.packets) }
        await answer(reception, in: flow, reply: reply)
        await watchDelivery(over: reception.connectionID, in: flow, reply: reply)
    }

    private func answer(
        _ reception: VirtualTCPServer.Reception, in flow: Flow, reply: @escaping @Sendable ([[UInt8]]) -> Void
    ) async {
        await withDiscardingTaskGroup { group in
            for message in reception.messages where canServe(reception.connectionID, in: flow) {
                guard let response = await makeStreamResponse(to: message), !isStopped else { continue }
                reply(tcpServer.send(response, over: reception.connectionID, in: flow))
                group.addTask { await self.watchDelivery(over: reception.connectionID, in: flow, reply: reply) }
            }
        }
    }

    private func canServe(_ connectionID: UInt64, in flow: Flow) -> Bool {
        !isStopped && !Task.isCancelled && tcpServer.hasConnection(connectionID, in: flow)
    }

    private func makeStreamResponse(to message: [UInt8]) async -> [UInt8]? {
        inFlightCount += 1
        defer { inFlightCount -= 1 }
        return await handler.answer(message)
    }

    private func watchDelivery(
        over connectionID: UInt64, in flow: Flow, reply: @escaping @Sendable ([[UInt8]]) -> Void
    ) async {
        guard !retransmitDelays.isEmpty, watchedConnections.insert(connectionID).inserted else { return }
        defer { watchedConnections.remove(connectionID) }
        await repeatLostPackets(over: connectionID, in: flow, reply: reply)
    }

    private func repeatLostPackets(
        over connectionID: UInt64, in flow: Flow, reply: @escaping @Sendable ([[UInt8]]) -> Void
    ) async {
        while let delivery = tcpServer.findPendingDelivery(over: connectionID, in: flow), !Task.isCancelled {
            for (index, delay) in retransmitDelays.enumerated() {
                guard (try? await Task.sleep(for: delay)) != nil, !isStopped else { return }
                guard tcpServer.findPendingDelivery(over: connectionID, in: flow) == delivery else { break }
                if index == retransmitDelays.count - 1 { return tcpServer.close(connectionID, in: flow) }
                reply(tcpServer.makeUnacknowledgedPackets(over: connectionID, in: flow))
            }
        }
    }
}
