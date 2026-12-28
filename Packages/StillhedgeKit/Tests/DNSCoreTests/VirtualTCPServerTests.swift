import Synchronization
import Testing

@testable import DNSCore

struct VirtualTCPServerTests {
    private let opening = TCPSegment(sequence: 0, acknowledgment: 0, flags: .synchronize, window: 1000)

    private func makeFlow(port: UInt16) -> Flow {
        Flow(clientAddress: [198, 18, 0, 2], clientPort: port, serverAddress: [198, 18, 0, 1], serverPort: 53)
    }

    @Test func boundsConnections() {
        var tcpServer = VirtualTCPServer(maximumPacketSize: 1500)
        for port in 1...UInt16(200) { _ = tcpServer.receive(opening, in: makeFlow(port: port)) }
        #expect(tcpServer.connectionCount == 32)
    }

    @Test func closesIdleConnections() {
        let elapsed = Mutex(Duration.zero)
        let start = ContinuousClock.now
        var tcpServer = VirtualTCPServer(maximumPacketSize: 1500) { start + elapsed.withLock { $0 } }
        _ = tcpServer.receive(opening, in: makeFlow(port: 1))
        elapsed.withLock { $0 = .seconds(20) }
        _ = tcpServer.receive(opening, in: makeFlow(port: 2))
        elapsed.withLock { $0 = .seconds(40) }
        tcpServer.closeIdleConnections()
        #expect(tcpServer.connectionCount == 1)
    }

    @Test func countsNewlySentBytesAsProgress() throws {
        var tcpServer = VirtualTCPServer(maximumPacketSize: 1500)
        let flow = makeFlow(port: 1)
        _ = tcpServer.receive(TCPSegment(sequence: 0, acknowledgment: 0, flags: .synchronize, window: 0), in: flow)
        _ = tcpServer.send([1, 2, 3], over: 1, in: flow)
        let blocked = try #require(tcpServer.findPendingDelivery(over: 1, in: flow))
        let update = TCPSegment(
            sequence: 1, acknowledgment: blocked.acknowledged, flags: .acknowledge, window: 1000)
        _ = tcpServer.receive(update, in: flow)
        #expect(tcpServer.findPendingDelivery(over: 1, in: flow) != blocked)
    }
}
