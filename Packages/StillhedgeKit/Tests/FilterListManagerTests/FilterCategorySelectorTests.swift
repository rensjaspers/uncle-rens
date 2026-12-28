import SharedModels
import Testing

@testable import FilterListManager

struct FilterCategorySelectorTests {
    private let selector = FilterCategorySelector()
    private let catalog = FilterListCatalog()

    @Test func startsWithAdsAndTrackers() {
        let selected = FilterCategory.allCases.filter { selector.isSelected($0, in: AppConfiguration()) }
        #expect(selected == [.adsAndTrackers])
    }

    @Test func assignsEveryBuiltInListToOneCategory() {
        let listIDs = FilterCategory.allCases.flatMap { catalog.findListIDs(in: $0) }
        #expect(listIDs.sorted() == catalog.builtInLists.map(\.id).sorted())
    }

    @Test(arguments: FilterCategory.allCases)
    func selectsRecommendedList(category: FilterCategory) {
        var configuration = AppConfiguration()
        configuration.enabledListIDs = []
        selector.select(category, in: &configuration)
        #expect(configuration.enabledListIDs == [catalog.findRecommendedListID(for: category)])
    }

    @Test func restoresChosenListsOfCategory() {
        var configuration = AppConfiguration()
        configuration.enabledListIDs = ["hagezi-pro", "oisd-small", "hagezi-social", "custom-a"]
        selector.deselect(.adsAndTrackers, in: &configuration)
        #expect(configuration.enabledListIDs == ["hagezi-social", "custom-a"])
        selector.select(.adsAndTrackers, in: &configuration)
        #expect(configuration.enabledListIDs == ["hagezi-pro", "oisd-small", "hagezi-social", "custom-a"])
        #expect(configuration.pausedListIDs.isEmpty)
    }

    @Test func keepsOnlyKnownPausedListsOnImport() throws {
        var configuration = AppConfiguration()
        configuration.pausedListIDs = ["hagezi-pro", "unknown"]
        let archive = ConfigurationArchive()
        #expect(try archive.restore(from: archive.export(configuration)).pausedListIDs == ["hagezi-pro"])
    }
}
