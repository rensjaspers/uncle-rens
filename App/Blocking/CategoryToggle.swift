import SharedModels
import SwiftUI

struct CategoryToggle: View {
    @Environment(FilterCategoriesModel.self) private var categories
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let category: FilterCategory

    var body: some View {
        Toggle(isOn: isSelected) {
            HStack(alignment: .top, spacing: 14) {
                if !dynamicTypeSize.isAccessibilitySize { CategoryIcon(category: category) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(category.title).font(.headline)
                    if !dynamicTypeSize.isAccessibilitySize { details }
                }
            }
        }
        .accessibilityIdentifier("category-\(category.rawValue)")
        if dynamicTypeSize.isAccessibilitySize { VStack(alignment: .leading, spacing: 4) { details } }
    }

    @ViewBuilder private var details: some View {
        Text(category.explanation).font(.subheadline).foregroundStyle(.explanation)
        CategoryNote(category: category)
    }

    private var isSelected: Binding<Bool> {
        Binding(get: { categories.isSelected(category) }, set: { value in
            Task { await categories.setSelected(value, category: category) }
        })
    }
}

struct CategoryIcon: View {
    let category: FilterCategory
    @ScaledMetric(relativeTo: .headline) private var size = 32

    var body: some View {
        Image(systemName: category.symbolName)
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(category.tint, in: .rect(cornerRadius: size * 0.25))
            .accessibilityHidden(true)
    }
}
