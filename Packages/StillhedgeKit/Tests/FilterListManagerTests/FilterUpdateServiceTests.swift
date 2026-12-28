import FilteringCore
import Foundation
import SharedModels
import Storage
import Synchronization
import Testing

@testable import FilterListManager

final class StubFetcher: ListFetching {
    typealias Handler = @Sendable (FetchRequest) throws -> FetchResult

    private let handler: Mutex<Handler>
    private let log = Mutex<[FetchRequest]>([])

    init(_ handler: @escaping Handler) {
        self.handler = Mutex(handler)
    }

    var requests: [FetchRequest] { log.withLock { $0 } }

    func replaceHandler(_ handler: @escaping Handler) {
        self.handler.withLock { $0 = handler }
    }

    func fetch(_ request: FetchRequest) async throws -> FetchResult {
        log.withLock { $0.append(request) }
        return try handler.withLock { $0 }(request)
    }
}

func makeDownload(_ text: String, tag: String? = nil) -> FetchResult {
    .downloaded(data: Data(text.utf8), entityTag: tag, lastModified: nil)
}

func makeContainer() throws -> SharedContainer {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent("stillhedge-\(UUID().uuidString)")
    let container = SharedContainer(root: root)
    try container.prepare()
    return container
}

struct FilterUpdateServiceTests {
    private func update(_ service: FilterUpdateService, from fetcher: StubFetcher, to body: String) async throws {
        fetcher.replaceHandler { _ in makeDownload(body) }
        _ = try await service.update(isUserInitiated: false)
    }

    private func add(_ source: FilterListSource, to settings: SettingsStore) throws {
        _ = try settings.updateConfiguration { configuration in
            configuration.customLists = [source]
            configuration.enabledListIDs.insert(source.id)
        }
    }

    private func isBlocked(_ hostname: String, _ container: SharedContainer) -> Bool {
        EngineLoader(container: container).load().engine.evaluate(hostname).isBlocked
    }

    @Test func downloadsCompilesAndActivates() async throws {
        let container = try makeContainer()
        let service = FilterUpdateService(container: container, fetcher: StubFetcher { _ in makeDownload("||ads.com^") })
        let summary = try await service.update(isUserInitiated: false)
        #expect(summary.updatedListIDs == ["hagezi-normal"])
        #expect(summary.didActivateFilters)
        #expect(isBlocked("x.ads.com", container))
        #expect(await service.loadStates()["hagezi-normal"]?.ruleCount == 1)
    }

    @Test func revalidatesWithEntityTag() async throws {
        let container = try makeContainer()
        let fetcher = StubFetcher { _ in makeDownload("||ads.com^", tag: "v1") }
        let service = FilterUpdateService(container: container, fetcher: fetcher)
        _ = try await service.update(isUserInitiated: false)
        fetcher.replaceHandler { _ in .notModified }
        let summary = try await service.update(isUserInitiated: false)
        #expect(fetcher.requests.last?.entityTag == "v1")
        #expect(summary.unchangedListIDs == ["hagezi-normal"])
        #expect(!summary.didActivateFilters)
    }

    @Test func triesMirrorsWhenPrimaryFails() async throws {
        let container = try makeContainer()
        let fetcher = StubFetcher { request in
            guard request.url.host() == "gitlab.com" else { throw FilterListFailure.unreachable }
            return makeDownload("||ads.com^")
        }
        let summary = try await FilterUpdateService(container: container, fetcher: fetcher).update(isUserInitiated: false)
        #expect(summary.updatedListIDs == ["hagezi-normal"])
        #expect(fetcher.requests.count == 2)
    }

    @Test(arguments: [
        ("<!DOCTYPE html><html>||ads.com^", FilterListFailure.notAFilterList), ("! nothing", .noUsableRules),
        ("a\u{0}b", .notText)
    ])
    func keepsLastGoodFiltersOnBadDownload(body: String, failure: FilterListFailure) async throws {
        let container = try makeContainer()
        let fetcher = StubFetcher { _ in makeDownload("||ads.com^") }
        let service = FilterUpdateService(container: container, fetcher: fetcher)
        _ = try await service.update(isUserInitiated: false)
        fetcher.replaceHandler { _ in makeDownload(body) }
        let summary = try await service.update(isUserInitiated: true)
        #expect(summary.failures == ["hagezi-normal": failure])
        #expect(isBlocked("ads.com", container))
    }

    @Test func rejectsSuspiciousShrink() async throws {
        let container = try makeContainer()
        let large = (0..<2000).map { "||h\($0).com^" }.joined(separator: "\n")
        let fetcher = StubFetcher { _ in makeDownload(large) }
        let service = FilterUpdateService(container: container, fetcher: fetcher)
        _ = try await service.update(isUserInitiated: false)
        fetcher.replaceHandler { _ in makeDownload("||only.com^") }
        #expect(try await service.update(isUserInitiated: true).failures == ["hagezi-normal": .suspiciousShrink])
        #expect(isBlocked("h1999.com", container))
    }

    @Test func fallsBackToPreviousGenerationWhenActiveIsCorrupted() async throws {
        let container = try makeContainer()
        let fetcher = StubFetcher { _ in makeDownload("||first.com^") }
        let service = FilterUpdateService(container: container, fetcher: fetcher)
        _ = try await service.update(isUserInitiated: false)
        try await update(service, from: fetcher, to: "||second.com^")
        let activeID = try #require(await service.loadGenerations().activeID)
        let url = container.generationsDirectory.appendingPathComponent(activeID + ".swdb")
        try Data(repeating: 1, count: 100).write(to: url)
        #expect(isBlocked("first.com", container))
    }

    @Test func keepsRestoredGenerationDuringAutomaticUpdates() async throws {
        let container = try makeContainer()
        let fetcher = StubFetcher { _ in makeDownload("||first.com^") }
        let service = FilterUpdateService(container: container, fetcher: fetcher)
        _ = try await service.update(isUserInitiated: false)
        let first = try #require(await service.loadGenerations().activeID)
        try await update(service, from: fetcher, to: "||second.com^")
        try await service.restoreGeneration(id: first)
        try await update(service, from: fetcher, to: "||third.com^")
        #expect(isBlocked("first.com", container))
    }

    @Test func keepsActiveVersionWhenChoicesCannotBeSaved() async throws {
        let container = try makeContainer()
        let fetcher = StubFetcher { _ in makeDownload("||first.com^") }
        let service = FilterUpdateService(container: container, fetcher: fetcher)
        _ = try await service.update(isUserInitiated: false)
        let first = try #require(await service.loadGenerations().activeID)
        try await update(service, from: fetcher, to: "||second.com^")
        try makeSettingsUnwritable(in: container)
        await #expect(throws: CocoaError.self) { try await service.restoreGeneration(id: first) }
        #expect(isBlocked("second.com", container) && !isBlocked("first.com", container))
    }

    private func makeSettingsUnwritable(in container: SharedContainer) throws {
        let lock = container.configurationURL.appendingPathExtension("lock")
        try? FileManager.default.removeItem(at: lock)
        try FileManager.default.createDirectory(at: lock, withIntermediateDirectories: false)
    }

    @Test func leavesRestoredGenerationWhenUserUpdates() async throws {
        let container = try makeContainer()
        let service = FilterUpdateService(container: container, fetcher: StubFetcher { _ in makeDownload("||new.com^") })
        _ = try await service.update(isUserInitiated: false)
        let first = try #require(await service.loadGenerations().activeID)
        try await service.restoreGeneration(id: first)
        _ = try await service.update(isUserInitiated: true)
        #expect(await service.loadGenerations().activeID != first)
    }

    @Test func boundsStoredGenerations() async throws {
        let container = try makeContainer()
        let service = FilterUpdateService(container: container, fetcher: StubFetcher { _ in makeDownload("||a.com^") })
        _ = try await service.update(isUserInitiated: false)
        for _ in 0..<6 { _ = try await service.recompile() }
        let files = try FileManager.default.contentsOfDirectory(atPath: container.generationsDirectory.path)
        #expect(files.count == 4)
    }

    @Test func appliesUserRulesAboveLists() async throws {
        let container = try makeContainer()
        _ = try SettingsStore(container: container).updateConfiguration {
            $0.userRules = ["@@||ads.com^", "||captive.example.com^"]
        }
        let service = FilterUpdateService(
            container: container, fetcher: StubFetcher { _ in makeDownload("||ads.com^\n||captive.apple.com^") })
        _ = try await service.update(isUserInitiated: false)
        try await service.compileUserRules()
        let blocked = ["ads.com", "captive.example.com", "captive.apple.com"].filter { isBlocked($0, container) }
        #expect(blocked == ["captive.example.com"])
    }

    @Test func reportsFailedFirstDownloadWithoutActivating() async throws {
        let container = try makeContainer()
        let fetcher = StubFetcher { _ in throw FilterListFailure.unreachable }
        let service = FilterUpdateService(container: container, fetcher: fetcher)
        let summary = try await service.update(isUserInitiated: true)
        #expect(!summary.didActivateFilters)
        #expect(await service.loadGenerations().active == nil)
    }

    @Test func compilesStoredListAfterInterruptedActivation() async throws {
        let container = try makeContainer()
        let fetcher = StubFetcher { _ in makeDownload("||first.com^", tag: "v1") }
        let service = FilterUpdateService(container: container, fetcher: fetcher)
        _ = try await service.update(isUserInitiated: false)
        let interrupted = try Data(contentsOf: container.activeGenerationURL)
        try await update(service, from: fetcher, to: "||second.com^")
        try interrupted.write(to: container.activeGenerationURL)
        fetcher.replaceHandler { _ in .notModified }
        #expect(try await service.update(isUserInitiated: false).didActivateFilters)
        #expect(isBlocked("second.com", container))
    }

    @Test func includesListAddedDuringRunningUpdate() async throws {
        let container = try makeContainer()
        let url = try #require(URL(string: "https://lists.example/a.txt"))
        let source = FilterListSource(id: FilterListSource.makeCustomID(), name: "Mine", kind: .remote, urls: [url])
        let fetcher = StubFetcher { request in
            if request.url == url { return makeDownload("||added.com^") }
            try add(source, to: SettingsStore(container: container))
            return makeDownload("||ads.com^")
        }
        try await updateTwice(FilterUpdateService(container: container, fetcher: fetcher), fetcher: fetcher)
        #expect(isBlocked("added.com", container))
    }

    private func updateTwice(_ service: FilterUpdateService, fetcher: StubFetcher) async throws {
        async let automatic = service.update(isUserInitiated: false)
        while fetcher.requests.isEmpty { await Task.yield() }
        _ = try await service.update(isUserInitiated: true)
        _ = try await automatic
    }

    @Test func rejectsListWithTooManyWildcards() {
        let text = (0..<20_001).map { "||a\($0)*.com^" }.joined(separator: "\n")
        #expect(throws: FilterListFailure.tooLarge) {
            try ListValidator().validate(Data(text.utf8), previousRuleCount: 0)
        }
    }

    @Test func rejectsUnsafeImports() throws {
        let insecure = try #require(URL(string: "http://dns.example/dns-query"))
        let url = try #require(URL(string: "https://lists.example/a.txt"))
        let collision = FilterListSource(id: "hagezi-normal", name: "Fake", kind: .remote, urls: [url])
        #expect(isRejected { $0.upstream = .https(url: insecure) })
        #expect(isRejected { $0.customLists = [collision] })
        #expect(!isRejected { $0.upstream = .tls(hostname: "dns.example", port: 853) })
    }

    private func isRejected(_ change: (inout AppConfiguration) -> Void) -> Bool {
        var configuration = AppConfiguration()
        change(&configuration)
        let archive = ConfigurationArchive()
        return (try? archive.restore(from: archive.export(configuration))) == nil
    }

    @Test func rejectsInsecureAddress() async throws {
        let url = try #require(URL(string: "http://example.com/list.txt"))
        let request = FetchRequest(url: url, entityTag: nil, lastModified: nil, maximumByteCount: 10)
        await #expect(throws: FilterListFailure.insecureAddress) { try await HTTPListFetcher().fetch(request) }
    }

    @Test func editsUserRules() {
        let editor = UserRuleEditor()
        #expect(editor.makeRule(for: "Ads.Example.com", action: .allow) == "@@||ads.example.com^")
        #expect(editor.add("@@||a.com^", to: ["||a.com^", "||b.com^"]) == ["||b.com^", "@@||a.com^"])
        #expect(editor.normalizeInput(" bücher.example ") == .success("||xn--bcher-kva.example^"))
        #expect(editor.normalizeInput("||a.com^$popup") == .failure(.contextModifier))
    }

    @Test func roundTripsConfigurationArchive() throws {
        var configuration = AppConfiguration()
        configuration.userRules = ["||a.com^", "@@||b.com^", "|c.com^", "*.d.com^", "||e*.com^$important"]
        configuration.isActivityLogEnabled = true
        let archive = ConfigurationArchive()
        #expect(try archive.restore(from: archive.export(configuration)) == configuration)
        #expect(throws: ConfigurationArchive.ArchiveError.unreadable) { try archive.restore(from: Data("{}".utf8)) }
    }
}
