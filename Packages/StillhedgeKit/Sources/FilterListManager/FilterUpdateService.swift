import FilteringCore
import Foundation
import SharedModels
import Storage

public actor FilterUpdateService {
    private static let maximumListSize = 32_000_000

    private let settings: SettingsStore
    private let container: SharedContainer
    private let fetcher: any ListFetching
    private let readDate: @Sendable () -> Date
    private let catalog = FilterListCatalog()
    private let validator = ListValidator()
    private let selector: StoredSourceSelector
    private let compiler = FilterCompiler()
    private let writer = FileWriter()
    private let files: ListFileStore
    private let generations: GenerationStore
    private let statesStore: JSONFileStore<[String: FilterListState]>
    private var runningUpdate: Task<UpdateSummary, any Error>?

    public init(
        container: SharedContainer, fetcher: any ListFetching = HTTPListFetcher(),
        maximumRuleCount: Int = FilterDatabaseBuilder.maximumRuleCount,
        readDate: @escaping @Sendable () -> Date = { Date() }
    ) {
        selector = StoredSourceSelector(
            container: container, budget: RuleBudget(maximumRuleCount: maximumRuleCount))
        self.container = container
        self.fetcher = fetcher
        self.readDate = readDate
        settings = SettingsStore(container: container)
        files = ListFileStore(container: container)
        generations = GenerationStore(container: container)
        statesStore = JSONFileStore(url: container.listStatesURL)
    }

    public func loadStates() -> [String: FilterListState] { statesStore.load() ?? [:] }

    public func loadGenerations() -> GenerationIndex { generations.loadIndex() }

    public func update(isUserInitiated: Bool) async throws -> UpdateSummary {
        while let runningUpdate {
            let result = await runningUpdate.result
            if !isUserInitiated { return try result.get() }
        }
        let task = startUpdate(isUserInitiated: isUserInitiated)
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    private func startUpdate(isUserInitiated: Bool) -> Task<UpdateSummary, any Error> {
        let task = Task {
            defer { runningUpdate = nil }
            return try await performUpdate(isUserInitiated: isUserInitiated)
        }
        runningUpdate = task
        return task
    }

    @discardableResult
    public func recompile() throws -> FilterGeneration {
        try activateLists(of: settings.readConfiguration())
    }

    private func activateLists(of configuration: AppConfiguration) throws -> FilterGeneration {
        let available = selector.findAvailableSources(for: configuration)
        let contents = readContents(of: available)
        let lists = available.map { source in
            (id: source.id, loadText: { [files] in try files.load(listID: source.id) })
        }
        return try generations.activate(
            compiler.compile(lists), contents: contents, appliedListIDs: findEnabledIDs(in: configuration),
            createdAt: readDate())
    }

    public func finishInterruptedChange() throws -> Bool {
        let configuration = try settings.readConfiguration()
        let isPending = isRecompilePending(for: configuration)
        if isPending { _ = try activateLists(of: configuration) }
        if !configuration.removedListIDs.isEmpty { try deleteRemovedLists(configuration.removedListIDs) }
        return isPending
    }

    private func isRecompilePending(for configuration: AppConfiguration) -> Bool {
        let index = generations.loadIndex()
        guard index.active != nil else { return false }
        return index.appliedListIDs != findEnabledIDs(in: configuration) || generations.isLatestDamaged()
    }

    private func findEnabledIDs(in configuration: AppConfiguration) -> Set<String> {
        Set(catalog.findEnabledSources(for: configuration).map(\.id))
    }

    private func deleteRemovedLists(_ ids: Set<String>) throws {
        _ = try settings.updateConfiguration { configuration in
            try configuration.removedListIDs.intersection(ids).forEach(deleteList)
            configuration.forgetRemovedLists(ids)
        }
    }

    private func deleteList(id: String) throws {
        try files.remove(listID: id)
        _ = try statesStore.update(defaultValue: [:]) { $0[id] = nil }
    }

    private func readContents(of sources: [FilterListSource]) -> [FilterGeneration.Content] {
        let states = loadStates()
        return sources.map { .init(listID: $0.id, updatedAt: states[$0.id]?.lastUpdatedAt) }
    }

    public func compileUserRules() throws {
        let essentialResult = Result {
            try writer.write(
                compiler.compileEssentialRules(), to: container.essentialRulesURL, protection: .availableAfterBoot)
        }
        try writer.write(
            compiler.compileUserRules(settings.readConfiguration().userRules), to: container.userRulesURL,
            protection: .availableAfterBoot)
        try essentialResult.get()
    }

    public func importList(_ data: Data, name: String) throws -> FilterListSource {
        guard data.count <= Self.maximumListSize else { throw FilterListFailure.tooLarge }
        let report = try validator.validate(data, previousRuleCount: 0)
        let source = FilterListSource(id: "import-" + UUID().uuidString, name: name, kind: .imported, urls: [])
        try save(data, report: report, of: source)
        return source
    }

    private func save(_ data: Data, report: ParseReport, of source: FilterListSource) throws {
        try selector.requireCapacity(
            for: source, ruleCount: report.acceptedRuleCount, configuration: settings.readConfiguration())
        try Task.checkCancellation()
        try updateState(of: source.id) { $0.forgetContents() }
        try files.save(data, forListID: source.id)
        try updateState(of: source.id) { state in
            state.lastUpdatedAt = readDate()
            state.byteCount = data.count
            state.report = report
        }
    }

    public func restoreGeneration(id: String) throws {
        let listIDs = findListIDs(ofGeneration: id, in: try settings.readConfiguration())
        try generations.restore(id, appliedListIDs: listIDs) { try saveSelection(listIDs) }
    }

    private func saveSelection(_ listIDs: Set<String>) throws {
        _ = try settings.updateConfiguration { configuration in
            configuration.enabledListIDs = listIDs
            configuration.pausedListIDs.subtract(listIDs)
        }
    }

    private func findListIDs(ofGeneration id: String, in configuration: AppConfiguration) -> Set<String> {
        let contents = generations.loadIndex().generations.first { $0.id == id }?.contents ?? []
        return Set(contents.map(\.listID)).intersection(catalog.findSources(for: configuration).map(\.id))
    }

    private func performUpdate(isUserInitiated: Bool) async throws -> UpdateSummary {
        var summary = try await refreshEnabledSources()
        let configuration = try settings.readConfiguration()
        try reportListsOverBudget(of: configuration, in: &summary)
        guard shouldActivate(summary, configuration: configuration, isUserInitiated: isUserInitiated) else { return summary }
        _ = try activateLists(of: configuration)
        summary.didActivateFilters = true
        return summary
    }

    private func refreshEnabledSources() async throws -> UpdateSummary {
        var summary = UpdateSummary()
        for source in catalog.findEnabledSources(for: try settings.readConfiguration()) where source.kind != .imported {
            try Task.checkCancellation()
            await refresh(source, summary: &summary)
        }
        try Task.checkCancellation()
        return summary
    }

    private func reportListsOverBudget(of configuration: AppConfiguration, in summary: inout UpdateSummary) throws {
        let stored = selector.findStoredSources(for: configuration)
        let included = Set(selector.selectSources(from: stored).map(\.id))
        for source in stored where !included.contains(source.id) {
            summary.failures[source.id] = .tooLarge
            try updateState(of: source.id) { $0.lastFailure = .tooLarge }
        }
    }

    private func shouldActivate(
        _ summary: UpdateSummary, configuration: AppConfiguration, isUserInitiated: Bool
    ) -> Bool {
        let (index, available) = (generations.loadIndex(), selector.findAvailableSources(for: configuration))
        if index.isPinned && !isUserInitiated { return false }
        if index.active == nil && available.isEmpty { return false }
        return !summary.updatedListIDs.isEmpty || index.isPinned || !isActiveGenerationCurrent(with: available)
    }

    private func isActiveGenerationCurrent(with sources: [FilterListSource]) -> Bool {
        guard let opened = generations.openActiveDatabase()?.generation else { return false }
        return opened.id == generations.loadIndex().activeID && opened.contents == readContents(of: sources)
    }

    private func refresh(_ source: FilterListSource, summary: inout UpdateSummary) async {
        do {
            let didChange = try await download(source)
            if didChange { summary.updatedListIDs.append(source.id) } else { summary.unchangedListIDs.append(source.id) }
        } catch is CancellationError {
        } catch {
            record(error as? FilterListFailure ?? .unreachable, of: source, in: &summary)
        }
    }

    private func record(_ failure: FilterListFailure, of source: FilterListSource, in summary: inout UpdateSummary) {
        guard isConfigured(source) else { return }
        summary.failures[source.id] = failure
        try? updateState(of: source.id) { $0.lastFailure = failure }
    }

    private func isConfigured(_ source: FilterListSource) -> Bool {
        catalog.findSources(for: settings.loadConfiguration()).contains(source)
    }

    private func download(_ source: FilterListSource) async throws -> Bool {
        var lastError: any Error = FilterListFailure.unreachable
        for url in source.urls {
            do {
                return try await download(source, from: url)
            } catch {
                lastError = error
            }
            try Task.checkCancellation()
        }
        throw lastError
    }

    private func download(_ source: FilterListSource, from url: URL) async throws -> Bool {
        switch try await fetch(source, from: url) {
        case .notModified:
            try updateState(of: source.id) { markChecked(&$0) }
            return false
        case .downloaded(let data, let entityTag, let lastModified):
            try store(data, of: source)
            try saveValidators(entityTag: entityTag, lastModified: lastModified, url: url, listID: source.id)
            return true
        }
    }

    private func fetch(_ source: FilterListSource, from url: URL) async throws -> FetchResult {
        guard isConfigured(source) else { throw CancellationError() }
        let result = try await fetcher.fetch(makeRequest(for: source, url: url))
        try Task.checkCancellation()
        guard isConfigured(source) else { throw CancellationError() }
        return result
    }

    private func saveValidators(entityTag: String?, lastModified: String?, url: URL, listID: String) throws {
        try updateState(of: listID) { state in
            state.entityTag = entityTag
            state.lastModified = lastModified
            state.sourceURL = url
        }
    }

    private func makeRequest(for source: FilterListSource, url: URL) -> FetchRequest {
        let state = loadStates()[source.id]
        let isRevalidation = files.contains(listID: source.id) && state?.sourceURL == url
        guard isRevalidation else {
            return FetchRequest(
                url: url, entityTag: nil, lastModified: nil, maximumByteCount: Self.maximumListSize)
        }
        return FetchRequest(
            url: url, entityTag: state?.entityTag, lastModified: state?.lastModified,
            maximumByteCount: Self.maximumListSize)
    }

    private func store(_ data: Data, of source: FilterListSource) throws {
        let report = try validator.validate(data, previousRuleCount: selector.readRuleCount(of: source.id))
        try save(data, report: report, of: source)
        try updateState(of: source.id) { markChecked(&$0) }
    }

    private func markChecked(_ state: inout FilterListState) {
        state.lastCheckedAt = readDate()
        state.lastFailure = nil
    }

    private func updateState(of id: String, _ change: (inout FilterListState) -> Void) throws {
        _ = try statesStore.update(defaultValue: [:]) { states in
            var state = states[id] ?? FilterListState()
            change(&state)
            states[id] = state
        }
    }
}
