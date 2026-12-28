#if DEBUG && targetEnvironment(simulator)
    import FilterListManager
    import Foundation
    import SharedModels
    import Storage

    struct PreviewHostResolver: HostResolving {
        func resolve(_ hostname: String) async -> [String] {
            if BlockingProbe().recognizes(hostname) { return ["0.0.0.0"] }
            return ["192.0.2.1"]
        }
    }

    final class PreviewTunnelClient: TunnelManaging {
        private let settings: SettingsStore
        private(set) var connection = TunnelConnection.disconnected
        private var observers: [AsyncStream<Void>.Continuation] = []

        init(settings: SettingsStore) {
            self.settings = settings
        }

        func refresh() async throws {}

        func enable() async throws { try change(to: .connected, condition: .filtering) }

        func disable() async throws { try change(to: .disconnected, condition: .stopped) }

        func send(_ command: TunnelCommand) async -> Bool { connection == .connected }

        func observeChanges() -> AsyncStream<Void> {
            let (stream, continuation) = AsyncStream<Void>.makeStream()
            observers.append(continuation)
            return stream
        }

        private func change(to connection: TunnelConnection, condition: TunnelStatus.Condition) throws {
            try settings.saveStatus(TunnelStatus(condition: condition, updatedAt: .now))
            self.connection = connection
            observers.forEach { $0.yield() }
        }
    }
#endif
