import Foundation
import SharedModels
import Storage
import Testing

@testable import FilterListManager

struct RuleBudgetTests {
    private func makeService(_ container: SharedContainer, _ fetcher: StubFetcher) -> FilterUpdateService {
        FilterUpdateService(container: container, fetcher: fetcher, maximumRuleCount: 3)
    }

    private func makeText(_ name: String, count: Int) -> String {
        (0..<count).map { "||\(name)\($0).com^" }.joined(separator: "\n")
    }

    private func enable(_ ids: Set<String>, in container: SharedContainer) throws {
        _ = try SettingsStore(container: container).updateConfiguration { $0.enabledListIDs = ids }
    }

    private func update(_ service: FilterUpdateService, enabling id: String, in container: SharedContainer) async throws {
        try enable([id], in: container)
        _ = try await service.update(isUserInitiated: true)
    }

    private func isBlocked(_ hostname: String, _ container: SharedContainer) -> Bool {
        EngineLoader(container: container).load().engine.evaluate(hostname).isBlocked
    }

    @Test func keepsOtherListsWhenOneDoesNotFit() async throws {
        let container = try makeContainer()
        try enable(["hagezi-normal", "oisd-small"], in: container)
        let fetcher = StubFetcher { request in
            if request.url.host() == "small.oisd.nl" { return makeDownload(makeText("b", count: 2)) }
            return makeDownload(makeText("a", count: 2))
        }
        let summary = try await makeService(container, fetcher).update(isUserInitiated: true)
        #expect(summary.failures == ["oisd-small": .tooLarge])
        #expect(isBlocked("a1.com", container))
        #expect(!isBlocked("b1.com", container))
    }

    @Test func leavesOutStoredListThatNoLongerFits() async throws {
        let container = try makeContainer()
        let fetcher = StubFetcher { _ in makeDownload(makeText("a", count: 2), tag: "v1") }
        let service = makeService(container, fetcher)
        try await update(service, enabling: "oisd-small", in: container)
        try await update(service, enabling: "hagezi-normal", in: container)
        try enable(["oisd-small", "hagezi-normal"], in: container)
        fetcher.replaceHandler { _ in .notModified }
        let summary = try await service.update(isUserInitiated: true)
        #expect(summary.failures == ["oisd-small": .tooLarge])
        #expect(await service.loadGenerations().active?.contents.map(\.listID) == ["hagezi-normal"])
    }

    @Test func keepsStoredListWhenUpdateDoesNotFit() async throws {
        let container = try makeContainer()
        let fetcher = StubFetcher { _ in makeDownload(makeText("a", count: 2)) }
        let service = makeService(container, fetcher)
        _ = try await service.update(isUserInitiated: true)
        fetcher.replaceHandler { _ in makeDownload(makeText("b", count: 4)) }
        #expect(try await service.update(isUserInitiated: true).failures == ["hagezi-normal": .tooLarge])
        #expect(isBlocked("a1.com", container))
    }

    @Test func keepsAdmittedListsWhenAnotherShrinks() {
        let sources = ["a", "b", "c", "d"].map { FilterListSource(id: $0, name: $0, kind: .remote, urls: []) }
        let (budget, counts) = (RuleBudget(maximumRuleCount: 20), ["a": 10, "b": 5, "c": 6, "d": 4])
        #expect(budget.selectSources(sources, ruleCounts: counts).map(\.id) == ["a", "b"])
        #expect(budget.admits(sources[1], ruleCount: 3, into: sources, ruleCounts: counts))
        #expect(!budget.admits(sources[0], ruleCount: 16, into: sources, ruleCounts: counts))
    }

    @Test func recountsListAfterInterruptedSave() async throws {
        let container = try makeContainer()
        try enable(["hagezi-normal", "oisd-small"], in: container)
        let service = makeService(container, StubFetcher { _ in makeDownload(makeText("a", count: 1), tag: "v1") })
        _ = try await service.update(isUserInitiated: true)
        try ListFileStore(container: container).save(Data(makeText("b", count: 3).utf8), forListID: "hagezi-normal")
        var states = await service.loadStates()
        states["hagezi-normal"]?.forgetContents()
        try JSONFileStore(url: container.listStatesURL).save(states)
        _ = try await service.recompile()
        #expect(await service.loadGenerations().active?.contents.map(\.listID) == ["hagezi-normal"])
    }

    @Test func rejectsImportThatDoesNotFit() async throws {
        let container = try makeContainer()
        let service = makeService(container, StubFetcher { _ in makeDownload(makeText("a", count: 2)) })
        _ = try await service.update(isUserInitiated: true)
        await #expect(throws: FilterListFailure.tooLarge) {
            try await service.importList(Data(makeText("b", count: 2).utf8), name: "Mine")
        }
    }
}
