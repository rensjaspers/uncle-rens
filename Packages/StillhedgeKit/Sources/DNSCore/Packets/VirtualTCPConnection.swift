struct VirtualTCPConnection {
    struct Delivery: Equatable {
        let acknowledged: UInt32
        let sentCount: Int
    }

    private static let receiveWindow: UInt16 = 65_535
    private static let maximumReceivedBytes = 65_537
    private static let maximumOutboundBytes = 131_074
    private static let maximumPendingAnswers = 32

    let id: UInt64
    private let segmentSize: Int
    private let opening: TCPSegment
    private var nextReceive: UInt32
    private var unacknowledged: UInt32
    private var peerWindow: Int
    private var received: [UInt8] = []
    private var outbound: [UInt8] = []
    private var sentCount = 0
    private var pendingAnswers = 0
    private var hasPeerFinished = false
    private var isFinishSent = false
    private(set) var hasFinished = false

    init(id: UInt64, synchronize segment: TCPSegment, initialSequence: UInt32, segmentSize: Int) {
        self.id = id
        self.segmentSize = segmentSize
        opening = segment
        nextReceive = segment.sequence &+ 1
        unacknowledged = initialSequence &+ 1
        peerWindow = Int(segment.window)
    }

    var isOverflowing: Bool {
        received.count > Self.maximumReceivedBytes || outbound.count > Self.maximumOutboundBytes
            || pendingAnswers > Self.maximumPendingAnswers
    }

    var pendingDelivery: Delivery? {
        if outbound.isEmpty && (!isFinishSent || hasFinished) { return nil }
        return Delivery(acknowledged: unacknowledged, sentCount: sentCount)
    }

    func isRepeatedOpening(_ segment: TCPSegment) -> Bool {
        segment.sequence == opening.sequence && nextReceive == opening.sequence &+ 1 && outbound.isEmpty
    }

    func makeSynchronizeReply() -> TCPSegment {
        let size = UInt16(segmentSize)
        return TCPSegment(
            sequence: unacknowledged &- 1, acknowledgment: nextReceive, flags: [.synchronize, .acknowledge],
            window: Self.receiveWindow, options: [2, 4, UInt8(size >> 8), UInt8(size & 0xFF)])
    }

    mutating func receive(_ segment: TCPSegment) -> (replies: [TCPSegment], messages: [[UInt8]]) {
        acknowledge(segment)
        guard segment.sequence == nextReceive else {
            return (makeAcknowledgmentIfNeeded(for: segment) + flush(), [])
        }
        nextReceive &+= segment.sequenceLength
        received += segment.payload
        if segment.flags.contains(.finish) { hasPeerFinished = true }
        let messages = extractMessages()
        pendingAnswers += messages.count
        return (makeAcknowledgmentIfNeeded(for: segment) + flush(), messages)
    }

    mutating func send(_ message: [UInt8]) -> [TCPSegment] {
        pendingAnswers = max(0, pendingAnswers - 1)
        outbound.appendBigEndian(UInt16(message.count))
        outbound += message
        return flush()
    }

    func makeUnacknowledgedSegments() -> [TCPSegment] {
        var segments = stride(from: 0, to: sentCount, by: segmentSize).map { start in
            makeDataSegment(from: start, to: min(start + segmentSize, sentCount))
        }
        if isFinishSent && !hasFinished { segments.append(makeFinishSegment()) }
        return segments
    }

    private mutating func acknowledge(_ segment: TCPSegment) {
        guard segment.flags.contains(.acknowledge) else { return }
        peerWindow = Int(segment.window)
        let advance = Int(segment.acknowledgment &- unacknowledged)
        guard advance <= sentCount || (isFinishSent && advance == sentCount + 1) else { return }
        if advance > sentCount { hasFinished = true }
        let acknowledgedCount = min(advance, sentCount)
        outbound.removeFirst(acknowledgedCount)
        sentCount -= acknowledgedCount
        unacknowledged &+= UInt32(acknowledgedCount)
    }

    private func makeAcknowledgmentIfNeeded(for segment: TCPSegment) -> [TCPSegment] {
        if segment.sequenceLength == 0 { return [] }
        return [makeSegment(sequence: nextSend, flags: .acknowledge)]
    }

    private mutating func extractMessages() -> [[UInt8]] {
        var messages: [[UInt8]] = []
        while let length = received.readUInt16(at: 0).map(Int.init), received.count >= length + 2 {
            messages.append(Array(received[2..<length + 2]))
            received.removeFirst(length + 2)
        }
        return messages
    }

    private mutating func flush() -> [TCPSegment] {
        var segments: [TCPSegment] = []
        while sentCount < min(outbound.count, peerWindow) {
            let end = min(outbound.count, peerWindow, sentCount + segmentSize)
            segments.append(makeDataSegment(from: sentCount, to: end))
            sentCount = end
        }
        return segments + finishIfNeeded()
    }

    private mutating func finishIfNeeded() -> [TCPSegment] {
        guard shouldFinish else { return [] }
        isFinishSent = true
        return [makeFinishSegment()]
    }

    private var shouldFinish: Bool {
        hasPeerFinished && !isFinishSent && pendingAnswers == 0 && sentCount == outbound.count
    }

    private var nextSend: UInt32 {
        let position = unacknowledged &+ UInt32(sentCount)
        if isFinishSent { return position &+ 1 }
        return position
    }

    private func makeDataSegment(from start: Int, to end: Int) -> TCPSegment {
        makeSegment(
            sequence: unacknowledged &+ UInt32(start), flags: [.acknowledge, .push],
            payload: Array(outbound[start..<end]))
    }

    private func makeFinishSegment() -> TCPSegment {
        makeSegment(sequence: unacknowledged &+ UInt32(sentCount), flags: [.acknowledge, .finish])
    }

    private func makeSegment(sequence: UInt32, flags: TCPSegment.Flags, payload: [UInt8] = []) -> TCPSegment {
        TCPSegment(
            sequence: sequence, acknowledgment: nextReceive, flags: flags, window: Self.receiveWindow, payload: payload)
    }
}
