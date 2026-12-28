import Foundation
import SharedModels
import Storage

struct ProtectionSnapshot: Sendable {
    enum State: Sendable, Equatable {
        case active
        case paused(until: Date?)
        case notBlocking
        case inactive
    }

    let state: State
    let blockedToday: Int

    var isActive: Bool { state == .active }

    static let placeholder = ProtectionSnapshot(state: .active, blockedToday: 0)
}

struct ProtectionSnapshotReader: Sendable {
    private let settings: SettingsStore
    private let statistics: StatisticsStore

    init(container: SharedContainer) {
        settings = SettingsStore(container: container)
        statistics = StatisticsStore(container: container)
    }

    func read(at date: Date) -> ProtectionSnapshot {
        let blocked = statistics.load(day: DayFormatter().format(date)).blocked
        return ProtectionSnapshot(state: readState(at: date), blockedToday: blocked)
    }

    private func readState(at date: Date) -> ProtectionSnapshot.State {
        guard let status = settings.loadStatus(), status.condition != .stopped else { return .inactive }
        if let pause = settings.loadPause(at: date) { return .paused(until: pause.end) }
        guard status.condition == .filtering else { return .notBlocking }
        return .active
    }
}
