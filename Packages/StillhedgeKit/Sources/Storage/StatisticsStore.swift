import Foundation
import SharedModels

public struct StatisticsStore: Sendable {
    private let store: JSONFileStore<[DailyStatistics]>

    public init(container: SharedContainer) {
        store = JSONFileStore(url: container.statisticsURL)
    }

    public func load() -> [DailyStatistics] { store.load() ?? [] }

    public func load(day: String) -> DailyStatistics {
        load().first { $0.day == day } ?? DailyStatistics(day: day)
    }

    public func save(_ statistics: DailyStatistics) throws {
        _ = try store.update(defaultValue: []) { days in
            days.removeAll { $0.day == statistics.day }
            days.append(statistics)
            days.sort { $0.day < $1.day }
        }
    }

    public func removeDays(before day: String) throws {
        guard load().contains(where: { $0.day < day }) else { return }
        _ = try store.update(defaultValue: []) { days in days.removeAll { $0.day < day } }
    }

    public func removeAll() throws { try store.remove() }
}
