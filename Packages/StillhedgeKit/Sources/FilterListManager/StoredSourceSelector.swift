import FilteringCore
import SharedModels
import Storage

struct StoredSourceSelector: Sendable {
    private let files: ListFileStore
    private let statesStore: JSONFileStore<[String: FilterListState]>
    private let budget: RuleBudget
    private let catalog = FilterListCatalog()
    private let parser = FilterListParser()

    init(container: SharedContainer, budget: RuleBudget) {
        self.budget = budget
        files = ListFileStore(container: container)
        statesStore = JSONFileStore(url: container.listStatesURL)
    }

    func findAvailableSources(for configuration: AppConfiguration) -> [FilterListSource] {
        selectSources(from: findStoredSources(for: configuration))
    }

    func selectSources(from stored: [FilterListSource]) -> [FilterListSource] {
        budget.selectSources(stored, ruleCounts: readRuleCounts(of: stored))
    }

    func findStoredSources(for configuration: AppConfiguration) -> [FilterListSource] {
        catalog.findEnabledSources(for: configuration).filter { files.contains(listID: $0.id) }
    }

    private func readRuleCounts(of sources: [FilterListSource]) -> [String: Int] {
        sources.reduce(into: [:]) { $0[$1.id] = readRuleCount(of: $1.id) }
    }

    func readRuleCount(of id: String) -> Int {
        if let report = (statesStore.load() ?? [:])[id]?.report { return report.acceptedRuleCount }
        guard let text = try? files.load(listID: id) else { return 0 }
        return parser.parse(text) { _ in }.acceptedRuleCount
    }

    func requireCapacity(for source: FilterListSource, ruleCount: Int, configuration: AppConfiguration) throws {
        let sources = findSources(including: source, configuration: configuration)
        guard budget.admits(source, ruleCount: ruleCount, into: sources, ruleCounts: readRuleCounts(of: sources)) else {
            throw FilterListFailure.tooLarge
        }
    }

    private func findSources(including source: FilterListSource, configuration: AppConfiguration) -> [FilterListSource] {
        let enabled = catalog.findEnabledSources(for: configuration)
        let selected = enabled.filter { $0.id == source.id || files.contains(listID: $0.id) }
        if selected.contains(where: { $0.id == source.id }) { return selected }
        return selected + [source]
    }
}
