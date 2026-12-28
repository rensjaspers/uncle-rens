import Foundation

public struct ActivityRetention: Sendable {
    private static let earlierStatisticsDays = 29

    private let log: ActivityLog
    private let statistics: StatisticsStore
    private let dayFormatter: DayFormatter

    public init(container: SharedContainer, dayFormatter: DayFormatter = DayFormatter()) {
        log = ActivityLog(container: container)
        statistics = StatisticsStore(container: container)
        self.dayFormatter = dayFormatter
    }

    public func removeExpired(logDays: Int, now: Date) throws {
        try log.removeExpired(retentionDays: logDays, now: now)
        try statistics.removeDays(before: dayFormatter.format(now, daysEarlier: Self.earlierStatisticsDays))
    }
}
