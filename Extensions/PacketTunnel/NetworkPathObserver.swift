import Foundation
import Network

struct NetworkSignature: Hashable, Sendable {
    let isUsable: Bool
    let interfaces: [String]
    let gateways: [String]
    let supportsIPv4: Bool
    let supportsIPv6: Bool

    init(path: NWPath) {
        isUsable = path.status != .unsatisfied
        interfaces = path.availableInterfaces.filter { $0.type != .other }.map(\.name)
        gateways = path.gateways.map { String(describing: $0) }.sorted()
        supportsIPv4 = path.supportsIPv4
        supportsIPv6 = path.supportsIPv6
    }
}

struct NetworkPathObserver: Sendable {
    func observeChanges() -> AsyncStream<NetworkSignature> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let monitor = NWPathMonitor()
            monitor.pathUpdateHandler = { continuation.yield(NetworkSignature(path: $0)) }
            continuation.onTermination = { _ in monitor.cancel() }
            monitor.start(queue: DispatchQueue(label: "stillhedge.path"))
        }
    }
}
