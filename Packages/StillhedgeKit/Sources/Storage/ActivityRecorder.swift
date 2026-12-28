import Foundation
import SharedModels

public actor ActivityRecorder: QueryRecording {
    private static let maximumBufferedEvents = 500

    private let log: ActivityLog
    private let statisticsStore: StatisticsStore
    private let retention: ActivityRetention
    private let settings: SettingsStore
    private let dayFormatter: DayFormatter
    private let flushInterval: Duration
    private let readDate: @Sendable () -> Date
    private var statistics: DailyStatistics
    private var bufferedEvents: [ActivityEvent] = []
    private var pendingFlush: Task<Void, Never>?
    private var isLogEnabled = false
    private var isFinished = false
    private var retentionDays = 7

    public init(
        container: SharedContainer, dayFormatter: DayFormatter = DayFormatter(),
        flushInterval: Duration = .seconds(30), readDate: @escaping @Sendable () -> Date = { Date() }
    ) {
        log = ActivityLog(container: container)
        statisticsStore = StatisticsStore(container: container)
        retention = ActivityRetention(container: container, dayFormatter: dayFormatter)
        settings = SettingsStore(container: container)
        self.dayFormatter = dayFormatter
        self.flushInterval = flushInterval
        self.readDate = readDate
        statistics = statisticsStore.load(day: dayFormatter.format(readDate()))
    }

    public func reloadSettings() {
        let configuration = settings.loadConfiguration()
        isLogEnabled = configuration.isActivityLogEnabled
        retentionDays = configuration.retentionDays
        if !isLogEnabled { bufferedEvents = [] }
        try? retention.removeExpired(logDays: retentionDays, now: readDate())
    }

    public func finish() {
        flush()
        isFinished = true
    }

    public func record(_ event: ActivityEvent) {
        guard !isFinished else { return }
        startNewDayIfNeeded(for: event.date)
        statistics.count(event.outcome)
        if isLogEnabled { bufferedEvents.append(event) }
        if bufferedEvents.count >= Self.maximumBufferedEvents { flush() }
        scheduleFlush()
    }

    public func flush() {
        pendingFlush?.cancel()
        pendingFlush = nil
        try? statisticsStore.save(statistics)
        guard !bufferedEvents.isEmpty else { return }
        if settings.loadConfiguration().isActivityLogEnabled { try? log.append(bufferedEvents) }
        bufferedEvents = []
    }

    public func clear() throws {
        bufferedEvents = []
        statistics = DailyStatistics(day: dayFormatter.format(readDate()))
        try log.removeAll()
        try statisticsStore.removeAll()
    }

    private func startNewDayIfNeeded(for date: Date) {
        let day = dayFormatter.format(date)
        guard day != statistics.day else { return }
        try? statisticsStore.save(statistics)
        statistics = statisticsStore.load(day: day)
        try? retention.removeExpired(logDays: retentionDays, now: date)
    }

    private func scheduleFlush() {
        guard pendingFlush == nil else { return }
        pendingFlush = Task { [flushInterval] in
            try? await Task.sleep(for: flushInterval)
            guard !Task.isCancelled else { return }
            flush()
        }
    }
}
