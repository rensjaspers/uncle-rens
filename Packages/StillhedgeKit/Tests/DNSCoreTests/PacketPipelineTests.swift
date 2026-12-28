import Synchronization
import Testing

@testable import DNSCore

struct PacketPipelineTests {
    private let server: [UInt8] = [198, 18, 0, 1]
    private let client: [UInt8] = [198, 18, 0, 2]
    private let collector = PacketCollector()
    private let packetCodec = IPPacketCodec()

    private func makePipeline(_ resolver: any DNSResolving = StubResolver(), retransmitDelays: [Duration] = []) -> PacketPipeline {
        let handler = QueryHandler(
            policyStore: FilterPolicyStore(), resolver: resolver, recorder: EventRecorder())
        let ipv6Server = [UInt8](repeating: 0xFD, count: 16)
        return PacketPipeline(
            handler: handler, serverAddresses: [server, ipv6Server], maximumPacketSize: 1500,
            retransmitDelays: retransmitDelays)
    }

    private func makeDatagram(_ payload: [UInt8], from source: [UInt8], to destination: [UInt8]) -> [UInt8] {
        let flow = Flow(clientAddress: destination, clientPort: 53, serverAddress: source, serverPort: 50_000)
        return UDPCodec().encodeReply(payload, in: flow)
    }

    private func readDatagram(_ bytes: [UInt8]) throws -> [UInt8] {
        let packet = try #require(packetCodec.decode(bytes))
        #expect([0, 0xFFFF].contains(packetCodec.computeTransportChecksum(for: packet)))
        return try #require(UDPCodec().decode(packet)).payload
    }

    @Test func answersOverIPv4AndIPv6() async throws {
        let ipv6Server = [UInt8](repeating: 0xFD, count: 16)
        let ipv6Client = [UInt8](repeating: 0xFE, count: 16)
        let pipeline = makePipeline()
        for (source, destination) in [(client, server), (ipv6Client, ipv6Server)] {
            let packet = makeDatagram(makeQuery("example.com"), from: source, to: destination)
            await pipeline.process(packet, reply: collector.collect)
            let reply = try #require(collector.takeAll().first)
            #expect(try #require(packetCodec.decode(reply)).destination == source)
            #expect(try readDatagram(reply).prefix(2) == [0x12, 0x34])
        }
    }

    @Test func ignoresUnrelatedTraffic() async {
        let packet = makeDatagram(makeQuery("example.com"), from: client, to: [1, 1, 1, 1])
        await makePipeline().process(packet, reply: collector.collect)
        #expect(collector.all.isEmpty)
    }

    @Test func coalescesRetransmittedQueries() async {
        let resolver = makeSlowResolver()
        let pipeline = makePipeline(resolver)
        let packet = makeDatagram(makeQuery("example.com"), from: client, to: server)
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<5 { group.addTask { await pipeline.process(packet, reply: collector.collect) } }
        }
        #expect(resolver.resolvedNames.count == 1)
        #expect(collector.all.count == 1)
    }

    @Test func truncatesOversizedDatagrams() async throws {
        let resolver = StubResolver { makeAnswer(to: $0, padding: 3000) }
        let packet = makeDatagram(makeQuery("example.com", responseSize: 4096), from: client, to: server)
        await makePipeline(resolver).process(packet, reply: collector.collect)
        let response = try readDatagram(try #require(collector.all.first))
        #expect(DNSResponseInspector().isTruncated(response))
    }

    private func connect(_ pipeline: PacketPipeline, window: UInt16 = 65_535) async throws -> TCPTestConnection {
        try await TCPTestConnection(
            pipeline, collector: collector, tcp: TCPClient(client: client, server: server), window: window)
    }

    private func makeBatch(_ hostnames: String...) -> [UInt8] { hostnames.flatMap { makeStream(makeQuery($0)) } }

    private func makePaddedResolver(_ padding: Int) -> StubResolver {
        StubResolver { makeAnswer(to: $0, padding: padding) }
    }

    private func makeHeldResolver(until release: AsyncStream<Void>) -> StubResolver {
        StubResolver { query in
            for await _ in release {}
            return makeAnswer(to: query)
        }
    }

    private func makeSlowResolver() -> StubResolver {
        StubResolver { query in
            try await Task.sleep(for: .milliseconds(100))
            return makeAnswer(to: query)
        }
    }

    @Test func servesLargeResponsesOverTCP() async throws {
        let connection = try await connect(makePipeline(makePaddedResolver(9000)))
        let payload = makeStream(makeQuery("example.com"))
        await connection.send(Array(payload[..<10]))
        await connection.send(Array(payload[10...]))
        let stream = try connection.readStream()
        #expect(stream.count > 9000)
        #expect(stream.readUInt16(at: 0).map(Int.init) == stream.count - 2)
        await connection.send(flags: [.acknowledge, .finish])
        #expect(try connection.readSegments().last?.flags.contains(.finish) == true)
    }

    @Test func limitsSegmentSize() async throws {
        let connection = try await connect(makePipeline(makePaddedResolver(9000)))
        await connection.sendQuery()
        #expect(try connection.readSegments().allSatisfy { $0.payload.count <= 1460 })
    }

    @Test func respectsPeerWindow() async throws {
        let connection = try await connect(makePipeline(makePaddedResolver(5000)), window: 1000)
        await connection.sendQuery()
        var stream = try connection.readStream()
        #expect(stream.count == 1000)
        for _ in 0..<10 {
            await connection.send()
            stream += try connection.readStream()
        }
        #expect(stream.readUInt16(at: 0).map(Int.init) == stream.count - 2)
    }

    @Test func repeatsLostSegments() async throws {
        let pipeline = makePipeline(makePaddedResolver(3000), retransmitDelays: [.zero, .zero, .zero])
        let connection = try await connect(pipeline)
        await connection.sendQuery()
        let segments = try connection.readSegments().filter { !$0.payload.isEmpty }
        #expect(segments.filter { $0.sequence == connection.nextAcknowledgment }.count == 3)
        #expect(Set(segments.map(\.sequence)).count == segments.count / 3)
    }

    @Test func repeatsSegmentsSentAfterWindowUpdate() async throws {
        let delays = [Duration](repeating: .milliseconds(300), count: 2)
        let connection = try await connect(makePipeline(makePaddedResolver(100), retransmitDelays: delays), window: 0)
        let query = connection.makePacket(makeStream(makeQuery("example.com")))
        async let answer: Void = connection.deliver(query)
        try await Task.sleep(for: .milliseconds(30))
        await connection.send(window: 65_535)
        await answer
        #expect(try connection.readSegments().filter { !$0.payload.isEmpty }.count == 2)
    }

    @Test func repeatsFirstAnswerWhileSecondQueryWaits() async throws {
        let didRepeat = Mutex(false)
        let resolver = StubResolver { [collector] query in
            if query.hostname == "slow.com", await collector.waitForPackets(3) { didRepeat.withLock { $0 = true } }
            return makeAnswer(to: query)
        }
        let connection = try await connect(makePipeline(resolver, retransmitDelays: [.milliseconds(10), .seconds(1)]))
        await connection.send(makeBatch("fast.com", "slow.com"))
        #expect(didRepeat.withLock { $0 })
    }

    @Test func ignoresPacketsAfterStopping() async {
        let resolver = StubResolver()
        let pipeline = makePipeline(resolver)
        await pipeline.stop()
        await pipeline.process(
            makeDatagram(makeQuery("example.com"), from: client, to: server), reply: collector.collect)
        #expect(resolver.resolvedNames.isEmpty)
    }

    @Test func startsNoLookupAfterStoppingDuringBatch() async throws {
        let (release, releaser) = AsyncStream.makeStream(of: Void.self)
        let resolver = makeHeldResolver(until: release)
        let pipeline = makePipeline(resolver)
        let connection = try await connect(pipeline)
        async let answers: Void = connection.deliver(connection.makePacket(makeBatch("first.com", "second.com")))
        while resolver.resolvedNames.isEmpty { await Task.yield() }
        await pipeline.stop()
        releaser.finish()
        await answers
        #expect(resolver.resolvedNames == ["first.com"])
    }

    @Test func closesConnectionWithoutProgress() async throws {
        let connection = try await connect(makePipeline(retransmitDelays: [.zero, .zero]))
        await connection.sendQuery()
        _ = try connection.readSegments()
        await connection.sendQuery()
        #expect(try connection.readSegments().last?.flags.contains(.reset) == true)
    }

    @Test func answersOthersWhileWaitingForAcknowledgment() async throws {
        let pipeline = makePipeline(retransmitDelays: [.seconds(30)])
        let connection = try await connect(pipeline)
        let packet = connection.makePacket(makeStream(makeQuery("slow.com")))
        let waiting = Task { [collector] in await pipeline.process(packet, reply: collector.collect) }
        try await Task.sleep(for: .milliseconds(30))
        collector.clear()
        await pipeline.process(
            makeDatagram(makeQuery("example.com"), from: client, to: server), reply: collector.collect)
        #expect(collector.all.count == 1)
        waiting.cancel()
    }

    @Test func repeatsHandshakeForRepeatedOpening() async throws {
        let pipeline = makePipeline()
        let first = try await connect(pipeline)
        let second = try await connect(pipeline)
        #expect(first.nextAcknowledgment == second.nextAcknowledgment)
    }

    private func makeOpening(sequence: UInt32) -> [UInt8] {
        TCPClient(client: client, server: server).makePacket(sequence: sequence, flags: .synchronize)
    }

    @Test func dropsAnswersOfReplacedConnection() async throws {
        let (release, releaser) = AsyncStream.makeStream(of: Void.self)
        let resolver = makeHeldResolver(until: release)
        let pipeline = makePipeline(resolver)
        let connection = try await connect(pipeline)
        async let answer: Void = connection.deliver(connection.makePacket(makeStream(makeQuery("example.com"))))
        while resolver.resolvedNames.isEmpty { await Task.yield() }
        await pipeline.process(makeOpening(sequence: 9000), reply: collector.collect)
        releaser.finish()
        await answer
        #expect(try connection.readSegments().allSatisfy { $0.payload.isEmpty })
    }

    @Test func closesConnectionThatNeverReads() async throws {
        let connection = try await connect(makePipeline(makePaddedResolver(60_000)), window: 0)
        for _ in 0..<4 { await connection.sendQuery() }
        #expect(try connection.readSegments().last?.flags.contains(.reset) == true)
    }

    @Test func resolvesNothingForOverflowingConnection() async throws {
        let resolver = StubResolver()
        let connection = try await connect(makePipeline(resolver))
        await connection.send((0..<33).flatMap { _ in makeStream(makeQuery("example.com")) })
        #expect(resolver.resolvedNames.isEmpty)
    }

}
