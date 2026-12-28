import FilterListManager
import Observation
import SharedModels

enum FilterCategoryStatus: Equatable {
    case off
    case ready
    case loading
    case active
    case failed
}

@MainActor @Observable
final class FilterCategoriesModel {
    @ObservationIgnored private let settings: SettingsModel
    @ObservationIgnored private let filters: FilterListsModel
    @ObservationIgnored private let selector = FilterCategorySelector()

    init(settings: SettingsModel, filters: FilterListsModel) {
        self.settings = settings
        self.filters = filters
    }

    var selectedCategories: [FilterCategory] { FilterCategory.allCases.filter(isSelected) }

    var unselectedCategories: [FilterCategory] { FilterCategory.allCases.filter { !isSelected($0) } }

    var enabledCustomListCount: Int {
        settings.configuration.customLists.count { settings.configuration.enabledListIDs.contains($0.id) }
    }

    var hasNothingSelected: Bool {
        selectedCategories.isEmpty && enabledCustomListCount == 0
    }

    func isSelected(_ category: FilterCategory) -> Bool {
        selector.isSelected(category, in: settings.configuration)
    }

    func readStatus(of category: FilterCategory) -> FilterCategoryStatus {
        let listIDs = selector.findEnabledListIDs(of: category, in: settings.configuration)
        if listIDs.isEmpty { return .off }
        if !listIDs.isDisjoint(with: filters.activeListIDs) { return .active }
        if filters.isUpdating { return .loading }
        if listIDs.contains(where: { filters.states[$0]?.lastFailure != nil }) { return .failed }
        return .ready
    }

    func setSelected(_ isSelected: Bool, category: FilterCategory) async {
        guard isSelected else { return await deselect(category) }
        await settings.update { selector.select(category, in: &$0) }
        if hasStoredRules(for: category) { return await filters.applySelection() }
        await filters.updateNow()
    }

    private func hasStoredRules(for category: FilterCategory) -> Bool {
        let listIDs = selector.findEnabledListIDs(of: category, in: settings.configuration)
        return listIDs.allSatisfy { (filters.states[$0]?.ruleCount ?? 0) > 0 }
    }

    private func deselect(_ category: FilterCategory) async {
        await settings.update { selector.deselect(category, in: &$0) }
        await filters.applySelection()
    }
}
