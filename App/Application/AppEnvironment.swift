import FilterListManager
import Foundation
import Observation
import Storage

@MainActor @Observable
final class AppEnvironment {
    let container: SharedContainer
    let settings: SettingsModel
    let protection: ProtectionModel
    let filters: FilterListsModel
    let categories: FilterCategoriesModel
    let activity: ActivityModel
    let blockingCheck: BlockingCheckModel
    @ObservationIgnored let backgroundUpdates: BackgroundUpdateScheduler

    init(
        container: SharedContainer, identity: AppIdentity, tunnel: any TunnelManaging,
        resolver: any HostResolving = SystemHostResolver()
    ) {
        self.container = container
        let store = SettingsStore(container: container)
        settings = SettingsModel(store: store, tunnel: tunnel)
        filters = FilterListsModel(
            updateService: FilterUpdateService(container: container), settings: settings, tunnel: tunnel)
        categories = FilterCategoriesModel(settings: settings, filters: filters)
        protection = ProtectionModel(
            tunnel: tunnel, settings: settings, filters: filters,
            store: store, pauseController: PauseController(settings: store),
            snapshotReader: ProtectionSnapshotReader(container: container))
        blockingCheck = BlockingCheckModel(
            check: BlockingCheck(container: container, resolver: resolver), tunnel: tunnel)
        activity = ActivityModel(container: container, settings: settings, tunnel: tunnel)
        backgroundUpdates = BackgroundUpdateScheduler(identity: identity, filters: filters)
    }

    static func make() -> AppEnvironment? {
        let identity = AppIdentity()
        resetStorageIfRequested(identity: identity)
        guard let container = identity.openContainer() else { return nil }
        #if DEBUG && targetEnvironment(simulator)
            if ProcessInfo.processInfo.arguments.contains("-previewTunnel") { return makePreview(container, identity) }
        #endif
        return AppEnvironment(container: container, identity: identity, tunnel: makeTunnel(identity: identity))
    }

    #if DEBUG && targetEnvironment(simulator)
        private static func makePreview(_ container: SharedContainer, _ identity: AppIdentity) -> AppEnvironment {
            let tunnel = PreviewTunnelClient(settings: SettingsStore(container: container))
            return AppEnvironment(container: container, identity: identity, tunnel: tunnel, resolver: PreviewHostResolver())
        }
    #endif

    func refreshOnActivation() async {
        await protection.refresh()
        await activity.refresh()
        await filters.refresh()
        await filters.finishInterruptedChanges()
        await filters.updateIfStale()
        await protection.refresh()
    }

    private static func resetStorageIfRequested(identity: AppIdentity) {
        #if DEBUG && targetEnvironment(simulator)
            guard ProcessInfo.processInfo.arguments.contains("-resetStorage") else { return }
            if let root = identity.openContainer()?.root { try? FileManager.default.removeItem(at: root) }
        #endif
    }

    private static func makeTunnel(identity: AppIdentity) -> any TunnelManaging {
        return TunnelClient(
            providerBundleIdentifier: identity.tunnelBundleIdentifier, serverDescription: String(localized: "On this device"))
    }
}
