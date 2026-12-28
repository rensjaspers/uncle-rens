import Foundation
import Storage
import Testing

@testable import Stillhedge

@MainActor
struct FilterListsModelTests {
    private let environment: AppEnvironment
    private let tunnel = StubTunnel(connection: .notInstalled)

    init() throws {
        let container = SharedContainer(root: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
        try container.prepare()
        environment = AppEnvironment(container: container, identity: AppIdentity(), tunnel: tunnel)
    }

    private func importList(_ text: String) async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".txt")
        try Data(text.utf8).write(to: url)
        await environment.filters.importList(from: url)
    }

    @Test func removesImportedList() async throws {
        let filters = environment.filters
        try await importList("||ads.com^")
        let source = try #require(environment.settings.configuration.customLists.first)
        #expect(filters.generations.active?.contents.map(\.listID) == [source.id])
        await filters.removeList(source)
        #expect(filters.failure == nil)
        #expect(!filters.sources.contains(source))
        #expect(filters.states[source.id] == nil)
        #expect(filters.generations.active?.contents.isEmpty == true)
    }

    @Test func ignoresUnknownList() async {
        await environment.filters.setEnabled(true, listID: "removed")
        #expect(!environment.settings.configuration.enabledListIDs.contains("removed"))
    }

    @Test func finishesInterruptedChange() async throws {
        try await importList("||ads.com^")
        await environment.settings.update { $0.enabledListIDs = [] }
        await environment.filters.finishInterruptedChanges()
        #expect(environment.filters.generations.active?.contents.isEmpty == true)
    }
}
