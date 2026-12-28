import SharedModels

enum TunnelConnection: Sendable, Equatable {
    case notInstalled
    case disabledBySystem
    case disconnected
    case connecting
    case connected
    case disconnecting
}

@MainActor
protocol TunnelManaging: AnyObject {
    var connection: TunnelConnection { get }

    func refresh() async throws
    func enable() async throws
    func disable() async throws
    @discardableResult func send(_ command: TunnelCommand) async -> Bool
    func observeChanges() -> AsyncStream<Void>
}
