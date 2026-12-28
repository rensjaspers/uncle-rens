import SharedModels
import SwiftUI

struct ProtectionOverview: View {
    let chooseCategories: () -> Void

    var body: some View {
        BlockedCategoriesCard(chooseCategories: chooseCategories)
        BlockedTodayCard()
        LimitsCard()
    }
}

struct BlockedCategoriesCard: View {
    @Environment(FilterCategoriesModel.self) private var categories
    let chooseCategories: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("What you chose to block").font(.headline)
            ForEach(categories.selectedCategories, id: \.self) { CategoryStatusRow(category: $0) }
            if categories.enabledCustomListCount > 0 { Label("Your own lists", systemImage: "list.bullet.rectangle") }
            if categories.hasNothingSelected { Text("Nothing").foregroundStyle(.explanation) }
            if !categories.unselectedCategories.isEmpty { unselected }
            chooseButton
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .applyCardBackground()
    }

    @ViewBuilder private var chooseButton: some View {
        if categories.hasNothingSelected {
            ChooseCategoriesButton(action: chooseCategories).buttonStyle(.borderedProminent)
        } else {
            ChooseCategoriesButton(action: chooseCategories).buttonStyle(.bordered)
        }
    }

    private var unselected: some View {
        Text("Turned off: \(categories.unselectedCategories.map { String(localized: $0.title).localizedLowercase }.formatted(.list(type: .and)))")
            .font(.subheadline).foregroundStyle(.explanation)
    }
}

struct ChooseCategoriesButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            BusyLabel(title: "Choose what to block", symbolName: "checklist", isBusy: false)
        }
    }
}

struct CategoryStatusRow: View {
    let category: FilterCategory

    var body: some View {
        HStack(spacing: 12) {
            CategoryIcon(category: category)
            VStack(alignment: .leading, spacing: 2) {
                Text(category.title)
                CategoryNote(category: category)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct BlockedTodayCard: View {
    @Environment(ProtectionModel.self) private var protection

    var body: some View {
        LabeledContent("Requests stopped today") {
            Text(protection.blockedToday, format: .number).font(.title3.bold()).monospacedDigit().foregroundStyle(.primary)
        }
        .padding()
        .applyCardBackground()
    }
}

struct LimitsCard: View {
    var body: some View {
        CardLink {
            BlockingLimitsView()
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                Text("What this app does and does not do").font(.headline)
                Text("For example, ads in YouTube stay visible.").font(.subheadline).foregroundStyle(.explanation)
            }
        }
        .applyCardBackground()
    }
}

struct CardLink<Destination: View, Content: View>: View {
    @ViewBuilder let destination: Destination
    @ViewBuilder let label: Content

    var body: some View {
        NavigationLink { destination } label: { row }.buttonStyle(.plain)
    }

    private var row: some View {
        HStack {
            label.multilineTextAlignment(.leading)
            Spacer(minLength: 8)
            Image(systemName: "chevron.forward").font(.footnote.bold()).foregroundStyle(.tint).accessibilityHidden(true)
        }
        .padding()
        .contentShape(.rect)
    }
}

extension View {
    func applyCardBackground() -> some View { background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 16)) }
}
