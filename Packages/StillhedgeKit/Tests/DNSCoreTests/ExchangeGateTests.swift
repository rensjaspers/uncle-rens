import Synchronization
import Testing

@testable import DNSCore

struct ExchangeGateTests {
    @Test func startsNothingAfterClosing() async {
        let gate = ExchangeGate()
        let didStart = Mutex(false)
        gate.close()
        await #expect(throws: CancellationError.self) {
            try await gate.run {
                didStart.withLock { $0 = true }
                return []
            }
        }
        #expect(!didStart.withLock { $0 })
    }

    @Test func startsNothingForCancelledCaller() async {
        let resolver = StubResolver()
        let caller = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            return try await ExchangeGate().run { try await resolver.resolve(#require(DNSQuery(message: makeQuery("a.com")))) }
        }
        await #expect(throws: CancellationError.self) { try await caller.value }
        #expect(resolver.resolvedNames.isEmpty)
    }

    @Test(.timeLimit(.minutes(1))) func cancelsRunningExchangeWhenClosing() async {
        let gate = ExchangeGate()
        await #expect(throws: CancellationError.self) {
            try await gate.run {
                gate.close()
                try await Task.sleep(for: .seconds(600))
                return []
            }
        }
    }

    @Test(.timeLimit(.minutes(1))) func cancelsExchangeOfCancelledCaller() async {
        let gate = ExchangeGate()
        let caller = Task {
            try await gate.run {
                try await Task.sleep(for: .seconds(600))
                return []
            }
        }
        caller.cancel()
        await #expect(throws: CancellationError.self) { try await caller.value }
        #expect(!gate.isClosed)
    }
}
