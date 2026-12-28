import SharedModels

struct RuleBudget: Sendable {
    let maximumRuleCount: Int

    func selectSources(_ sources: [FilterListSource], ruleCounts: [String: Int]) -> [FilterListSource] {
        var remaining = maximumRuleCount
        return Array(sources.prefix { source in
            remaining -= ruleCounts[source.id] ?? 0
            return remaining >= 0
        })
    }

    func admits(
        _ source: FilterListSource, ruleCount: Int, into sources: [FilterListSource], ruleCounts: [String: Int]
    ) -> Bool {
        var changedCounts = ruleCounts
        changedCounts[source.id] = ruleCount
        let current = Set(selectSources(sources, ruleCounts: ruleCounts).map(\.id)).union([source.id])
        return current.isSubset(of: selectSources(sources, ruleCounts: changedCounts).map(\.id))
    }
}
