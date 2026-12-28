import SharedModels

public struct FilterCategorySelector: Sendable {
    private let catalog = FilterListCatalog()

    public init() {}

    public func isSelected(_ category: FilterCategory, in configuration: AppConfiguration) -> Bool {
        !findEnabledListIDs(of: category, in: configuration).isEmpty
    }

    public func findEnabledListIDs(of category: FilterCategory, in configuration: AppConfiguration) -> Set<String> {
        configuration.enabledListIDs.intersection(catalog.findListIDs(in: category))
    }

    public func select(_ category: FilterCategory, in configuration: inout AppConfiguration) {
        guard !isSelected(category, in: configuration) else { return }
        let paused = configuration.pausedListIDs.intersection(catalog.findListIDs(in: category))
        configuration.pausedListIDs.subtract(paused)
        configuration.enabledListIDs.formUnion(paused)
        if paused.isEmpty { configuration.enabledListIDs.insert(catalog.findRecommendedListID(for: category)) }
    }

    public func deselect(_ category: FilterCategory, in configuration: inout AppConfiguration) {
        let enabled = findEnabledListIDs(of: category, in: configuration)
        guard !enabled.isEmpty else { return }
        configuration.pausedListIDs.subtract(catalog.findListIDs(in: category))
        configuration.pausedListIDs.formUnion(enabled)
        configuration.enabledListIDs.subtract(enabled)
    }
}
