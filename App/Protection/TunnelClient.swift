import Foundation
@preconcurrency import NetworkExtension
import SharedModels

@MainActor
final class TunnelClient: TunnelManaging {
    private static let minimumReloadInterval = Duration.seconds(1)

    private let providerBundleIdentifier: String
    private let serverDescription: String
    private let configurationSignal = SharedSignal(.configuration)
    private var manager: NETunnelProviderManager?
    private var runningRefresh: Task<Void, any Error>?

    init(providerBundleIdentifier: String, serverDescription: String) {
        self.providerBundleIdentifier = providerBundleIdentifier
        self.serverDescription = serverDescription
    }

    var connection: TunnelConnection {
        guard let manager else { return .notInstalled }
        switch manager.connection.status {
        case .connected, .reasserting: return .connected
        case .connecting: return .connecting
        case .disconnecting: return .disconnecting
        default: return classifyDisconnected(manager)
        }
    }

    func refresh() async throws {
        let task = runningRefresh ?? startRefresh()
        try await task.value
    }

    private func startRefresh() -> Task<Void, any Error> {
        let task = Task {
            defer { runningRefresh = nil }
            try await reload()
        }
        runningRefresh = task
        return task
    }

    private func reload() async throws {
        guard let manager else { return try await findInstalledManager() }
        do {
            try await manager.loadFromPreferences()
        } catch {
            try await findInstalledManager()
        }
    }

    private func findInstalledManager() async throws {
        manager = try await NETunnelProviderManager.loadAllFromPreferences().first
    }

    private func findManager() async throws -> NETunnelProviderManager? {
        if manager == nil { try await refresh() }
        return manager
    }

    func enable() async throws {
        let manager = try await findManager() ?? NETunnelProviderManager()
        configure(manager)
        try await manager.saveToPreferences()
        try await manager.loadFromPreferences()
        self.manager = manager
        try manager.connection.startVPNTunnel()
    }

    func disable() async throws {
        guard let manager = try await findManager() else { return }
        manager.isOnDemandEnabled = false
        try await manager.saveToPreferences()
        manager.connection.stopVPNTunnel()
    }

    func send(_ command: TunnelCommand) async -> Bool {
        if connection == .connected, let session = manager?.connection as? NETunnelProviderSession,
            await deliver(command, through: session) { return true }
        configurationSignal.send()
        return false
    }

    private func deliver(_ command: TunnelCommand, through session: NETunnelProviderSession) async -> Bool {
        await withCheckedContinuation { continuation in
            do {
                try session.sendProviderMessage(JSONEncoder().encode(command)) { continuation.resume(returning: $0 != nil) }
            } catch {
                continuation.resume(returning: false)
            }
        }
    }

    func observeChanges() -> AsyncStream<Void> {
        AsyncStream { continuation in
            let tasks = [
                Task { await self.forwardStatusChanges(to: continuation) },
                Task { await self.forwardConfigurationChanges(to: continuation) }
            ]
            continuation.onTermination = { _ in tasks.forEach { $0.cancel() } }
        }
    }

    private func forwardStatusChanges(to continuation: AsyncStream<Void>.Continuation) async {
        var previous = connection
        for await _ in NotificationCenter.default.notifications(named: .NEVPNStatusDidChange).map({ _ in () }) {
            guard connection != previous else { continue }
            previous = connection
            continuation.yield()
        }
    }

    private func forwardConfigurationChanges(to continuation: AsyncStream<Void>.Continuation) async {
        for await _ in makeConfigurationChanges() {
            try? await refresh()
            continuation.yield()
            guard (try? await Task.sleep(for: Self.minimumReloadInterval)) != nil else { return }
        }
    }

    private func makeConfigurationChanges() -> AsyncStream<Void> {
        AsyncStream(bufferingPolicy: .bufferingNewest(1)) { continuation in
            let task = Task {
                for await _ in NotificationCenter.default.notifications(named: .NEVPNConfigurationChange).map({ _ in () }) {
                    continuation.yield()
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func classifyDisconnected(_ manager: NETunnelProviderManager) -> TunnelConnection {
        if manager.isOnDemandEnabled && !manager.isEnabled { return .disabledBySystem }
        return .disconnected
    }

    private func makeProviderProtocol() -> NETunnelProviderProtocol {
        let configuration = NETunnelProviderProtocol()
        configuration.providerBundleIdentifier = providerBundleIdentifier
        configuration.serverAddress = serverDescription
        configuration.disconnectOnSleep = false
        return configuration
    }

    private func configure(_ manager: NETunnelProviderManager) {
        let rule = NEOnDemandRuleConnect()
        rule.interfaceTypeMatch = .any
        manager.protocolConfiguration = makeProviderProtocol()
        manager.localizedDescription = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
        manager.onDemandRules = [rule]
        manager.isOnDemandEnabled = true
        manager.isEnabled = true
    }
}
