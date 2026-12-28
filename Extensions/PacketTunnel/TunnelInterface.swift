import Foundation
import NetworkExtension

final class TunnelInterface: @unchecked Sendable {
    private weak var provider: NEPacketTunnelProvider?

    init(provider: NEPacketTunnelProvider) {
        self.provider = provider
    }

    func apply(_ settings: sending NEPacketTunnelNetworkSettings?) async throws {
        guard let provider else { throw CancellationError() }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
            provider.setTunnelNetworkSettings(settings) { error in
                guard let error else { return continuation.resume() }
                continuation.resume(throwing: error)
            }
        }
    }

    func setReasserting(_ isReasserting: Bool) {
        provider?.reasserting = isReasserting
    }

    func readPackets() async -> [Data] {
        guard let provider else { return [] }
        return await withCheckedContinuation { continuation in
            provider.packetFlow.readPackets { packets, _ in continuation.resume(returning: packets) }
        }
    }

    func write(_ packets: [[UInt8]]) {
        guard !packets.isEmpty else { return }
        let families = packets.map { NSNumber(value: selectAddressFamily(of: $0)) }
        provider?.packetFlow.writePackets(packets.map { Data($0) }, withProtocols: families)
    }

    private func selectAddressFamily(of packet: [UInt8]) -> Int32 {
        if packet.first.map({ $0 >> 4 }) == 6 { return AF_INET6 }
        return AF_INET
    }
}
