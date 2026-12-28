import Foundation
import SharedModels

public struct SettingsStore: Sendable {
    private let configurationStore: JSONFileStore<AppConfiguration>
    private let pauseStore: JSONFileStore<PauseWindow>
    private let statusStore: JSONFileStore<TunnelStatus>

    public init(container: SharedContainer) {
        configurationStore = JSONFileStore(url: container.configurationURL)
        pauseStore = JSONFileStore(url: container.pauseURL)
        statusStore = JSONFileStore(url: container.statusURL)
    }

    public func loadConfiguration() -> AppConfiguration {
        configurationStore.load() ?? AppConfiguration()
    }

    public func readConfiguration() throws -> AppConfiguration {
        try configurationStore.read() ?? AppConfiguration()
    }

    public func updateConfiguration(_ change: (inout AppConfiguration) throws -> Void) throws -> AppConfiguration {
        try configurationStore.update(defaultValue: AppConfiguration(), change)
    }

    public func loadPause(at date: Date) -> PauseWindow? {
        guard let pause = pauseStore.load(), pause.isActive(at: date) else { return nil }
        return pause
    }

    public func savePause(_ pause: PauseWindow?) throws {
        guard let pause else { return try pauseStore.remove() }
        try pauseStore.save(pause)
    }

    public func loadStatus() -> TunnelStatus? { statusStore.load() }

    public func saveStatus(_ status: TunnelStatus) throws { try statusStore.save(status) }
}
