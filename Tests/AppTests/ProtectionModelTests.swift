import Foundation
import SharedModels
import Storage
import Testing

@testable import Stillhedge

@MainActor
final class StubTunnel: TunnelManaging {
    var connection: TunnelConnection
    private(set) var enableCount = 0
    private(set) var disableCount = 0
    private(set) var commands: [TunnelCommand] = []

    init(connection: TunnelConnection) {
        self.connection = connection
    }

    func refresh() async throws {}

    func enable() async throws {
        enableCount += 1
        connection = .connected
    }

    func disable() async throws {
        disableCount += 1
        connection = .disconnected
    }

    func send(_ command: TunnelCommand) async -> Bool {
        commands.append(command)
        return connection == .connected
    }

    func observeChanges() -> AsyncStream<Void> { AsyncStream { $0.finish() } }
}

@MainActor
struct ProtectionModelTests {
    private func makeEnvironment(_ connection: TunnelConnection) throws -> (AppEnvironment, StubTunnel) {
        let root = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let container = SharedContainer(root: root)
        try container.prepare()
        let tunnel = StubTunnel(connection: connection)
        return (AppEnvironment(container: container, identity: AppIdentity(), tunnel: tunnel), tunnel)
    }

    @Test(arguments: [
        (TunnelConnection.notInstalled, ProtectionState.off), (.disconnected, .off), (.connecting, .turningOn),
        (.connected, .turningOn), (.disabledBySystem, .replacedByOtherVPN)
    ])
    func describesTunnel(connection: TunnelConnection, expected: ProtectionState) async throws {
        let (environment, _) = try makeEnvironment(connection)
        environment.protection.updateState()
        #expect(environment.protection.state == expected)
    }

    @Test(arguments: [
        (TunnelStatus.Condition.bypassing, ProtectionState.notFiltering), (.missingFilters, .notFiltering),
        (.waitingForNetwork, .waitingForNetwork), (.connecting, .turningOn), (.resolverUnreachable, .resolverUnreachable), (.filtering, .on)
    ])
    func neverClaimsProtectionWhenNotFiltering(condition: TunnelStatus.Condition, expected: ProtectionState) throws {
        let (environment, _) = try makeEnvironment(.connected)
        try SettingsStore(container: environment.container).saveStatus(
            TunnelStatus(condition: condition, updatedAt: .now))
        environment.protection.updateState()
        #expect(environment.protection.state == expected)
    }

    @Test func doesNotCompeteWithAnotherVPN() async throws {
        let (environment, tunnel) = try makeEnvironment(.disabledBySystem)
        await environment.protection.refresh()
        await environment.refreshOnActivation()
        #expect(tunnel.enableCount == 0)
    }

    @Test func pausesAndResumes() async throws {
        let (environment, _) = try makeEnvironment(.connected)
        try SettingsStore(container: environment.container).saveStatus(
            TunnelStatus(condition: .filtering, updatedAt: .now))
        await environment.protection.pause(for: .fiveMinutes)
        let end = try #require(SettingsStore(container: environment.container).loadPause(at: .now)?.end)
        #expect(environment.protection.state == .paused(until: end))
        #expect(abs(end.timeIntervalSinceNow - 300) < 5)
        await environment.protection.resume()
        #expect(environment.protection.state == .on)
    }
}
