import Diagnostics
import Foundation
import SharedModels
import Testing

@testable import Storage

func makeContainer() throws -> SharedContainer {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("stillhedge-\(UUID().uuidString)")
    let container = SharedContainer(root: root)
    try container.prepare()
    return container
}

func makeEvent(_ hostname: String, at date: Date, outcome: QueryOutcome = .blocked) -> ActivityEvent {
    ActivityEvent(date: date, hostname: hostname, outcome: outcome)
}

struct StorageTests {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeRecorder(_ container: SharedContainer, now: Date) -> ActivityRecorder {
        ActivityRecorder(container: container, flushInterval: .seconds(600), readDate: { now })
    }

    @Test func recordsOnlyCountsByDefault() async throws {
        let container = try makeContainer()
        let recorder = makeRecorder(container, now: start)
        await recorder.record(makeEvent("secret.example.com", at: start))
        await recorder.flush()
        #expect(StatisticsStore(container: container).load().map(\.blocked) == [1])
        #expect(ActivityLog(container: container).readEvents(limit: 10, retentionDays: 7, now: start).isEmpty)
        #expect(!(try readAllFiles(in: container)).contains("secret.example.com"))
    }

    private func readAllFiles(in container: SharedContainer) throws -> String {
        try FileManager.default.subpathsOfDirectory(atPath: container.root.path).compactMap { path in
            try? String(contentsOf: container.root.appendingPathComponent(path), encoding: .utf8)
        }.joined()
    }

    @Test func keepsThirtyDaysOfCounts() throws {
        let container = try makeContainer()
        let (statistics, days) = (StatisticsStore(container: container), DayFormatter())
        for index in 0..<40 {
            let date = start.addingTimeInterval(-Double(index) * 86_400)
            try statistics.save(DailyStatistics(day: days.format(date)))
        }
        try ActivityRetention(container: container).removeExpired(logDays: 7, now: start)
        #expect(statistics.load().count == 30)
    }

    @Test func countsCalendarDaysAcrossClockChange() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Amsterdam"))
        let now = try #require(ISO8601DateFormatter().date(from: "2026-03-30T00:30:00+02:00"))
        #expect(DayFormatter(calendar: calendar).format(now, daysEarlier: 29) == "2026-03-01")
    }

    @Test func recordsNothingAfterFinishing() async throws {
        let container = try makeContainer()
        let recorder = makeRecorder(container, now: start)
        await recorder.finish()
        await recorder.record(makeEvent("late.com", at: start))
        await recorder.flush()
        #expect(StatisticsStore(container: container).load().map(\.blocked) == [0])
    }

    @Test func continuesCountingAfterRestart() async throws {
        let container = try makeContainer()
        for _ in 0..<2 {
            let recorder = makeRecorder(container, now: start)
            await recorder.record(makeEvent("a.com", at: start))
            await recorder.flush()
        }
        #expect(StatisticsStore(container: container).load().map(\.blocked) == [2])
    }

    @Test func confirmsOnlyTheBlockedProbeWithoutCountingIt() async throws {
        let container = try makeContainer()
        let recorder = makeRecorder(container, now: start)
        let verifier = BlockingProbeVerifier(recorder: recorder)
        let (blocked, other) = (BlockingProbe().makeHostname(under: "ads.com"), BlockingProbe().makeHostname(under: "ads.com"))
        await verifier.record(ActivityEvent(date: start, hostname: blocked, outcome: .blocked))
        await verifier.record(ActivityEvent(date: start, hostname: "stillhedge-check-x.ads.com", outcome: .blocked))
        await #expect(throws: BlockingProbeVerifier.ProbeError.notBlocked) { try await verifier.confirm(other) }
        try await verifier.confirm(blocked)
        await #expect(throws: BlockingProbeVerifier.ProbeError.notBlocked) { try await verifier.confirm(blocked) }
        await recorder.flush()
        #expect(StatisticsStore(container: container).load().map(\.blocked) == [1])
    }

    @Test func logsNothingAfterLogIsTurnedOff() async throws {
        let container = try makeContainer()
        let (recorder, settings) = (makeRecorder(container, now: start), SettingsStore(container: container))
        _ = try settings.updateConfiguration { $0.isActivityLogEnabled = true }
        await recorder.reloadSettings()
        await recorder.record(makeEvent("before.com", at: start))
        await recorder.flush()
        _ = try settings.updateConfiguration { $0.isActivityLogEnabled = false }
        await recorder.record(makeEvent("after.com", at: start))
        await recorder.flush()
        #expect(ActivityLog(container: container).readEvents(limit: 5, retentionDays: 7, now: start).map(\.hostname) == ["before.com"])
    }

    @Test func returnsNewestEventsFirstAndClears() async throws {
        let container = try makeContainer()
        let recorder = makeRecorder(container, now: start)
        _ = try SettingsStore(container: container).updateConfiguration { $0.isActivityLogEnabled = true }
        await recorder.reloadSettings()
        for index in 0..<1200 { await recorder.record(makeEvent("h\(index).com", at: start)) }
        await recorder.flush()
        let log = ActivityLog(container: container)
        #expect(log.readEvents(limit: 2, retentionDays: 7, now: start).map(\.hostname) == ["h1199.com", "h1198.com"])
        try await recorder.clear()
        #expect(log.readEvents(limit: 10, retentionDays: 7, now: start).isEmpty && StatisticsStore(container: container).load().isEmpty)
    }

    @Test func removesExpiredSegments() throws {
        let container = try makeContainer()
        let log = ActivityLog(container: container)
        try log.append([makeEvent("old.com", at: start)])
        try log.removeExpired(retentionDays: 7, now: start.addingTimeInterval(6 * 86_400))
        #expect(log.readEvents(limit: 10, retentionDays: 7, now: start).count == 1)
        try log.removeExpired(retentionDays: 7, now: start.addingTimeInterval(8 * 86_400))
        #expect(log.readEvents(limit: 10, retentionDays: 7, now: start).isEmpty)
    }

    @Test func hidesExpiredEventsBeforeRemoval() throws {
        let log = ActivityLog(container: try makeContainer())
        try log.append([makeEvent("old.com", at: start)])
        #expect(log.readEvents(limit: 10, retentionDays: 1, now: start.addingTimeInterval(90_000)).isEmpty)
    }

    @Test func reportsFailedClearing() throws {
        let container = try makeContainer()
        try FileManager.default.removeItem(at: container.activityDirectory)
        #expect(throws: (any Error).self) { try ActivityLog(container: container).removeAll() }
    }

    @Test func removesOldEventsFromMixedSegment() throws {
        let container = try makeContainer()
        let log = ActivityLog(container: container)
        try log.append([makeEvent("old.com", at: start), makeEvent("new.com", at: start.addingTimeInterval(80_000))])
        try log.removeExpired(retentionDays: 1, now: start.addingTimeInterval(90_000))
        #expect(log.readEvents(limit: 10, retentionDays: 7, now: start).map(\.hostname) == ["new.com"])
    }

    @Test func removesOldCounts() throws {
        let container = try makeContainer()
        let statistics = StatisticsStore(container: container)
        try statistics.save(DailyStatistics(day: "2027-01-01"))
        try ActivityRetention(container: container).removeExpired(logDays: 7, now: start)
        #expect(statistics.load().count == 1)
        try ActivityRetention(container: container).removeExpired(logDays: 7, now: start.addingTimeInterval(40 * 86_400))
        #expect(statistics.load().isEmpty)
    }

    @Test func splitsStatisticsByDay() async throws {
        let container = try makeContainer()
        let recorder = makeRecorder(container, now: start)
        await recorder.record(makeEvent("a.com", at: start))
        await recorder.record(makeEvent("a.com", at: start.addingTimeInterval(86_400), outcome: .allowed))
        await recorder.flush()
        let days = StatisticsStore(container: container).load()
        #expect(days.map(\.blocked) == [1, 0])
        #expect(days.map(\.allowed) == [0, 1])
    }

    @Test func recoversFromCorruptedSettings() throws {
        let container = try makeContainer()
        try Data("{broken".utf8).write(to: container.configurationURL)
        #expect(SettingsStore(container: container).loadConfiguration() == AppConfiguration())
        try Data("{\"userRules\":[\"||a.com^\"]}".utf8).write(to: container.configurationURL)
        #expect(SettingsStore(container: container).loadConfiguration().userRules == ["||a.com^"])
    }

    @Test func serializesConcurrentUpdates() async throws {
        let store = SettingsStore(container: try makeContainer())
        await withTaskGroup(of: Void.self) { group in
            for index in 0..<50 {
                group.addTask { _ = try? store.updateConfiguration { $0.userRules.append("||h\(index).com^") } }
            }
        }
        #expect(store.loadConfiguration().userRules.count == 50)
    }

    @Test func expiresPauseWithoutTimers() throws {
        let store = SettingsStore(container: try makeContainer())
        try store.savePause(PauseWindow(start: start, duration: .fiveMinutes))
        #expect(store.loadPause(at: start.addingTimeInterval(299)) != nil)
        #expect(store.loadPause(at: start.addingTimeInterval(300)) == nil)
        #expect(store.loadPause(at: start.addingTimeInterval(-1)) == nil)
    }

    private func makePersonalConfiguration() throws -> AppConfiguration {
        var configuration = AppConfiguration()
        configuration.userRules = ["||private.example.com^"]
        configuration.upstream = .plain(addresses: ["192.0.2.7"])
        let url = try #require(URL(string: "https://lists.private.example/x.txt"))
        configuration.customLists = [FilterListSource(id: "custom-1", name: "Mine", kind: .remote, urls: [url])]
        configuration.enabledListIDs = ["custom-1"]
        return configuration
    }

    @Test func omitsPersonalDataFromDiagnostics() throws {
        let text = DiagnosticReport(
            configuration: try makePersonalConfiguration(), status: nil, listStates: [:], statistics: DailyStatistics(day: "x"),
            environment: [("App", "1.0")]).makeText()
        for secret in ["private", "192.0.2.7", "Mine", "custom-1"] { #expect(!text.contains(secret)) }
        #expect(text.contains("Custom rules: 1"))
    }

    @Test(arguments: [
        ("1.1.1.1, 2606:4700::1111", UpstreamSettings.plain(addresses: ["1.1.1.1", "2606:4700::1111"])),
        ("tls://dns.example", .tls(hostname: "dns.example", port: 853)),
        ("quic://dns.example:8853", .quic(hostname: "dns.example", port: 8853)), ("", .system)
    ])
    func parsesUpstreamAddresses(text: String, expected: UpstreamSettings) {
        #expect(UpstreamAddressParser().parse(text) == expected)
        #expect(UpstreamAddressParser().parse(UpstreamAddressParser().format(expected)) == expected)
    }

    @Test(arguments: ["dns.example", "http://dns.example", "1.2.3", "https://"])
    func rejectsInvalidUpstreamAddresses(text: String) {
        #expect(UpstreamAddressParser().parse(text) == nil)
    }
}
