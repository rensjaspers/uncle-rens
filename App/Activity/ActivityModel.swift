import Foundation
import Observation
import SharedModels
import Storage

@MainActor @Observable
final class ActivityModel {
    private static let maximumEventCount = 5000

    private(set) var events: [ActivityEvent] = []
    var failure: OperationFailure?

    @ObservationIgnored private let log: ActivityLog
    @ObservationIgnored private let statistics: StatisticsStore
    @ObservationIgnored private let retention: ActivityRetention
    @ObservationIgnored private let settings: SettingsModel
    @ObservationIgnored private let tunnel: any TunnelManaging

    init(container: SharedContainer, settings: SettingsModel, tunnel: any TunnelManaging) {
        log = ActivityLog(container: container)
        statistics = StatisticsStore(container: container)
        retention = ActivityRetention(container: container)
        self.settings = settings
        self.tunnel = tunnel
    }

    func refresh() async {
        await tunnel.send(.flushActivity)
        removeExpired()
        let (log, limit, days) = (log, Self.maximumEventCount, settings.configuration.retentionDays)
        events = await Task.detached { log.readEvents(limit: limit, retentionDays: days, now: .now) }.value
    }

    func removeExpired() {
        do {
            try retention.removeExpired(logDays: settings.configuration.retentionDays, now: .now)
        } catch {
            failure = OperationFailure(error: error)
        }
    }

    func clear() async {
        do {
            try await removeStoredActivity()
            events = []
        } catch {
            failure = OperationFailure(error: error)
        }
    }

    private func removeStoredActivity() async throws {
        if await tunnel.send(.clearActivity) { return }
        guard [.notInstalled, .disabledBySystem, .disconnected].contains(tunnel.connection) else {
            throw CocoaError(.fileWriteUnknown)
        }
        try log.removeAll()
        try statistics.removeAll()
    }
}
