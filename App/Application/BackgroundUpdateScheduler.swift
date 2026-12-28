import BackgroundTasks
import Foundation

@MainActor
final class BackgroundUpdateScheduler {
    private static let refreshInterval = 86_400.0

    private let identity: AppIdentity
    private let filters: FilterListsModel

    init(identity: AppIdentity, filters: FilterListsModel) {
        self.identity = identity
        self.filters = filters
    }

    func register() {
        for identifier in [identity.refreshTaskIdentifier, identity.maintenanceTaskIdentifier] {
            BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: .main) { [weak self] task in
                MainActor.assumeIsolated { self?.run(task) }
            }
        }
    }

    func schedule() {
        let earliest = Date(timeIntervalSinceNow: Self.refreshInterval)
        let refresh = BGAppRefreshTaskRequest(identifier: identity.refreshTaskIdentifier)
        refresh.earliestBeginDate = earliest
        let maintenance = BGProcessingTaskRequest(identifier: identity.maintenanceTaskIdentifier)
        maintenance.earliestBeginDate = earliest
        maintenance.requiresNetworkConnectivity = true
        try? BGTaskScheduler.shared.submit(refresh)
        try? BGTaskScheduler.shared.submit(maintenance)
    }

    private func run(_ task: BGTask) {
        schedule()
        let work = Task {
            let isSuccessful = await filters.updateAutomatically()
            task.setTaskCompleted(success: isSuccessful)
        }
        task.expirationHandler = { work.cancel() }
    }
}
