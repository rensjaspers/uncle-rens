import FilteringCore
import Foundation
import SharedModels
import Storage
import Testing

@testable import FilterListManager

struct InterruptedChangeTests {
    private func add(_ source: FilterListSource, to settings: SettingsStore) throws {
        _ = try settings.updateConfiguration { $0.addCustomList(source) }
    }

    private func isBlocked(_ hostname: String, _ container: SharedContainer) -> Bool {
        EngineLoader(container: container).load().engine.evaluate(hostname).isBlocked
    }

    private func makeCustomSource() throws -> FilterListSource {
        let url = try #require(URL(string: "https://example.org/list.txt"))
        return FilterListSource(id: "custom-a", name: "A", kind: .remote, urls: [url])
    }

    private func removeDuringUpdate(from container: SharedContainer, fetch: @escaping StubFetcher.Handler) async throws -> UpdateSummary {
        let settings = SettingsStore(container: container)
        let source = try makeCustomSource()
        try add(source, to: settings)
        let service = FilterUpdateService(container: container, fetcher: StubFetcher { request in
            guard source.urls.contains(request.url) else { return makeDownload("||ads.com^") }
            _ = try settings.updateConfiguration { $0.removeCustomList(id: source.id) }
            return try fetch(request)
        })
        return try await service.update(isUserInitiated: true)
    }

    @Test(arguments: [true, false])
    func forgetsListRemovedDuringDownload(isReachable: Bool) async throws {
        let (container, source) = (try makeContainer(), try makeCustomSource())
        let summary = try await removeDuringUpdate(from: container) { _ in
            guard isReachable else { throw FilterListFailure.unreachable }
            return makeDownload("||b.com^")
        }
        #expect(summary.failures.isEmpty)
        #expect(await FilterUpdateService(container: container).loadStates()[source.id] == nil)
        #expect(!ListFileStore(container: container).contains(listID: source.id))
    }

    @Test func activatesNothingAfterCancellation() async throws {
        let service = FilterUpdateService(container: try makeContainer(), fetcher: StubFetcher { _ in
            withUnsafeCurrentTask { $0?.cancel() }
            throw CancellationError()
        })
        await #expect(throws: CancellationError.self) { try await service.update(isUserInitiated: false) }
    }

    private func activate(_ source: FilterListSource, in container: SharedContainer) async throws -> FilterUpdateService {
        try add(source, to: SettingsStore(container: container))
        let service = FilterUpdateService(container: container, fetcher: StubFetcher { request in
            if source.urls.contains(request.url) { return makeDownload("||custom.com^") }
            return makeDownload("||ads.com^")
        })
        _ = try await service.update(isUserInitiated: true)
        return service
    }

    @Test func finishesRemovalFromRestoredVersion() async throws {
        let (container, source) = (try makeContainer(), try makeCustomSource())
        let service = try await activate(source, in: container)
        try await service.restoreGeneration(id: try #require(await service.loadGenerations().activeID))
        #expect(try await !service.finishInterruptedChange())
        _ = try SettingsStore(container: container).updateConfiguration { $0.removeCustomList(id: source.id) }
        #expect(try await service.finishInterruptedChange())
        #expect(!isBlocked("custom.com", container))
        #expect(isBlocked("ads.com", container))
        #expect(!ListFileStore(container: container).contains(listID: source.id))
    }

    @Test func keepsRestoredVersionWithRemovedList() async throws {
        let (container, source) = (try makeContainer(), try makeCustomSource())
        let service = try await activate(source, in: container)
        let previousID = try #require(await service.loadGenerations().activeID)
        _ = try SettingsStore(container: container).updateConfiguration { $0.removeCustomList(id: source.id) }
        _ = try await service.finishInterruptedChange()
        try await service.restoreGeneration(id: previousID)
        #expect(try await !service.finishInterruptedChange())
        #expect(isBlocked("custom.com", container))
    }

    @Test func finishesInterruptedChange() async throws {
        let container = try makeContainer()
        let service = FilterUpdateService(container: container, fetcher: StubFetcher { _ in makeDownload("||ads.com^") })
        _ = try await service.update(isUserInitiated: true)
        #expect(try await !service.finishInterruptedChange())
        _ = try SettingsStore(container: container).updateConfiguration { $0.enabledListIDs = [] }
        #expect(isBlocked("ads.com", container))
        #expect(try await service.finishInterruptedChange())
        #expect(try await !service.finishInterruptedChange())
        #expect(!isBlocked("ads.com", container))
    }

    @Test func keepsVersionRestoredAfterInterruptedRemoval() async throws {
        let (container, source) = (try makeContainer(), try makeCustomSource())
        let service = try await activate(source, in: container)
        let previousID = try #require(await service.loadGenerations().activeID)
        _ = try SettingsStore(container: container).updateConfiguration { $0.removeCustomList(id: source.id) }
        try await service.recompile()
        #expect(ListFileStore(container: container).contains(listID: source.id))
        try await service.restoreGeneration(id: previousID)
        #expect(try await !service.finishInterruptedChange())
        #expect(!ListFileStore(container: container).contains(listID: source.id))
        #expect(isBlocked("custom.com", container))
    }

    @Test func ignoresDownloadOfCancelledUpdate() async throws {
        let (container, source) = (try makeContainer(), try makeCustomSource())
        let service = try await activate(source, in: container)
        try ListFileStore(container: container).remove(listID: source.id)
        try await service.recompile()
        try ListFileStore(container: container).save(Data("||custom.com^".utf8), forListID: source.id)
        #expect(try await !service.finishInterruptedChange())
        #expect(!isBlocked("custom.com", container))
    }

    @Test func deletesFileOfRemovedDisabledList() async throws {
        let (container, source) = (try makeContainer(), try makeCustomSource())
        let (service, settings) = (try await activate(source, in: container), SettingsStore(container: container))
        _ = try settings.updateConfiguration { $0.enabledListIDs.remove(source.id) }
        _ = try await service.finishInterruptedChange()
        #expect(ListFileStore(container: container).contains(listID: source.id))
        _ = try settings.updateConfiguration { $0.removeCustomList(id: source.id) }
        #expect(try await !service.finishInterruptedChange())
        #expect(!ListFileStore(container: container).contains(listID: source.id))
    }

    @Test func keepsActiveVersionWhileSettingsAreUnreadable() async throws {
        let (container, source) = (try makeContainer(), try makeCustomSource())
        let service = try await activate(source, in: container)
        try Data("{".utf8).write(to: container.configurationURL)
        await #expect(throws: DecodingError.self) { try await service.finishInterruptedChange() }
        await #expect(throws: DecodingError.self) { try await service.compileUserRules() }
        await #expect(throws: DecodingError.self) { try await service.update(isUserInitiated: true) }
        let activeID = try #require(await service.loadGenerations().activeID)
        await #expect(throws: DecodingError.self) { try await service.restoreGeneration(id: activeID) }
        #expect(isBlocked("custom.com", container))
    }

    @Test func keepsListFilesAfterSettingsWereLost() async throws {
        let (container, source) = (try makeContainer(), try makeCustomSource())
        let service = try await activate(source, in: container)
        try Data("{".utf8).write(to: container.configurationURL)
        _ = try SettingsStore(container: container).updateConfiguration { $0.isActivityLogEnabled = true }
        #expect(try await service.finishInterruptedChange())
        #expect(ListFileStore(container: container).contains(listID: source.id))
    }

    @Test func rebuildsDamagedVersion() async throws {
        let (container, source) = (try makeContainer(), try makeCustomSource())
        let service = try await activate(source, in: container)
        _ = try SettingsStore(container: container).updateConfiguration { $0.removeCustomList(id: source.id) }
        let id = try await service.recompile().id
        try Data().write(to: container.generationsDirectory.appendingPathComponent(id + ".swdb"))
        #expect(isBlocked("custom.com", container))
        #expect(try await service.finishInterruptedChange())
        #expect(!isBlocked("custom.com", container))
    }

    @Test func keepsFileOfListAddedAgain() async throws {
        let (container, source) = (try makeContainer(), try makeCustomSource())
        let service = try await activate(source, in: container)
        _ = try SettingsStore(container: container).updateConfiguration { configuration in
            configuration.removeCustomList(id: source.id)
            configuration.addCustomList(source)
        }
        #expect(try await !service.finishInterruptedChange())
        #expect(ListFileStore(container: container).contains(listID: source.id))
    }

    @Test func keepsImportedListsWhenSettingsAreReplaced() throws {
        let imported = FilterListSource(id: "import-a", name: "File", kind: .imported, urls: [])
        var configuration = AppConfiguration()
        configuration.addCustomList(try makeCustomSource())
        configuration.addCustomList(imported)
        let archive = ConfigurationArchive()
        configuration.adopt(try archive.restore(from: archive.export(AppConfiguration())))
        #expect(configuration.customLists == [imported])
        #expect(configuration.enabledListIDs == AppConfiguration.defaultListIDs.union([imported.id]))
        #expect(configuration.removedListIDs == ["custom-a"])
    }
}
