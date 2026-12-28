import Foundation
import Storage
import Testing

@testable import Stillhedge

@MainActor
struct FilterCategoriesModelTests {
    private let environment: AppEnvironment
    private let store: SettingsStore

    init() throws {
        let container = SharedContainer(root: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
        try container.prepare()
        environment = AppEnvironment(container: container, identity: AppIdentity(), tunnel: StubTunnel(connection: .connected))
        store = SettingsStore(container: container)
        try store.saveStatus(.init(condition: .filtering, updatedAt: .now))
    }

    @Test func stopsBlockingDeselectedCategoryWithoutDownload() async {
        await environment.categories.setSelected(false, category: .adsAndTrackers)
        #expect(environment.filters.failure == nil)
        #expect(environment.filters.generations.active?.contents.isEmpty == true)
        #expect(environment.categories.readStatus(of: .adsAndTrackers) == .off)
    }

    @Test func reportsNoProtectionWithoutSelection() async throws {
        await environment.protection.refresh()
        #expect(environment.protection.state == .on)
        await environment.categories.setSelected(false, category: .adsAndTrackers)
        #expect(environment.categories.hasNothingSelected)
        #expect(environment.protection.state == .nothingSelected)
        try store.saveStatus(.init(condition: .missingFilters, updatedAt: .now))
        await environment.protection.refresh()
        #expect(environment.protection.state == .nothingSelected)
    }

    @Test func reportsSelectedCategoryAsNotActiveBeforeDownload() {
        #expect(environment.categories.readStatus(of: .adsAndTrackers) == .ready)
    }

    @Test func restoresChoicesWithPreviousVersion() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".txt")
        try Data("||ads.com^".utf8).write(to: url)
        await environment.filters.importList(from: url)
        let list = try #require(environment.settings.configuration.customLists.first)
        let generation = try #require(environment.filters.generations.active)
        await environment.settings.update { $0.enabledListIDs = [] }
        await environment.filters.applySelection()
        await environment.filters.restoreGeneration(generation.id)
        #expect(environment.settings.configuration.enabledListIDs == [list.id])
    }

    @Test func keepsChoicesWhenPreviousVersionIsDamaged() async throws {
        await environment.categories.setSelected(false, category: .adsAndTrackers)
        let previous = try #require(environment.filters.generations.active)
        await environment.settings.update { $0.enabledListIDs = ["hagezi-social"] }
        await environment.filters.applySelection()
        let url = environment.container.generationsDirectory.appending(path: previous.id + ".swdb")
        try Data([1]).write(to: url)
        await environment.filters.restoreGeneration(previous.id)
        #expect(environment.filters.failure != nil)
        #expect(environment.settings.configuration.enabledListIDs == ["hagezi-social"])
    }
}
