import SharedModels

public actor BlockingProbeVerifier: QueryRecording {
    public enum ProbeError: Error {
        case notBlocked
    }

    private static let maximumProbeCount = 8

    private let recorder: any QueryRecording
    private let probe = BlockingProbe()
    private var blockedProbes: [String] = []

    public init(recorder: any QueryRecording) {
        self.recorder = recorder
    }

    public func record(_ event: ActivityEvent) async {
        guard probe.recognizes(event.hostname) else { return await recorder.record(event) }
        guard event.outcome == .blocked else { return }
        blockedProbes = Array((blockedProbes + [event.hostname]).suffix(Self.maximumProbeCount))
    }

    public func confirm(_ hostname: String) throws {
        guard blockedProbes.contains(hostname) else { throw ProbeError.notBlocked }
        blockedProbes.removeAll { $0 == hostname }
    }
}
