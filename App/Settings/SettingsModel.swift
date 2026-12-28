import Foundation
import Observation
import SharedModels
import Storage

@MainActor @Observable
final class SettingsModel {
    private(set) var configuration: AppConfiguration

    @ObservationIgnored private let store: SettingsStore
    @ObservationIgnored private let tunnel: any TunnelManaging

    init(store: SettingsStore, tunnel: any TunnelManaging) {
        self.store = store
        self.tunnel = tunnel
        configuration = store.loadConfiguration()
    }

    func reload() { configuration = store.loadConfiguration() }

    func update(_ change: (inout AppConfiguration) -> Void) async {
        guard let updated = try? store.updateConfiguration(change) else { return }
        configuration = updated
        await tunnel.send(.reloadConfiguration)
    }

    func replace(with imported: AppConfiguration) async {
        await update { $0.adopt(imported) }
    }

    func loadStatus() -> TunnelStatus? { store.loadStatus() }
}
