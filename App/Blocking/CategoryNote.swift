import SharedModels
import SwiftUI

enum CategoryNoteKind: CaseIterable {
    case off
    case planned
    case loading
    case blocked
    case failed
}

struct CategoryNote: View {
    @Environment(FilterCategoriesModel.self) private var categories
    @Environment(ProtectionModel.self) private var protection
    let category: FilterCategory

    var body: some View {
        StableHeight {
            ForEach(CategoryNoteKind.allCases, id: \.self) { CategoryNoteText(kind: $0) }
        } content: {
            CategoryNoteText(kind: kind)
        }
    }

    private var kind: CategoryNoteKind {
        switch categories.readStatus(of: category) {
        case .off: .off
        case .loading: .loading
        case .failed: .failed
        case .ready: .planned
        case .active: activeKind
        }
    }

    private var activeKind: CategoryNoteKind {
        if protection.state == .on { return .blocked }
        return .planned
    }
}

struct CategoryNoteText: View {
    let kind: CategoryNoteKind

    var body: some View {
        Label { Text(text) } icon: { Image(systemName: symbolName).foregroundStyle(tint).accessibilityHidden(true) }
            .labelStyle(CompactLabelStyle())
            .font(.footnote)
            .foregroundStyle(.explanation)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var text: LocalizedStringResource {
        switch kind {
        case .off: "This list is off"
        case .planned: "Not blocked now"
        case .loading: "Getting ready"
        case .blocked: "Blocked now"
        case .failed: "Failed. Turn it off and on."
        }
    }

    private var symbolName: String {
        switch kind {
        case .off: "circle"
        case .planned: "pause.circle"
        case .loading: "arrow.down.circle"
        case .blocked: "checkmark.circle.fill"
        case .failed: "exclamationmark.triangle.fill"
        }
    }

    private var tint: Color {
        switch kind {
        case .off, .planned, .loading: .explanation
        case .blocked: .green
        case .failed: .orange
        }
    }
}

struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            configuration.icon
            configuration.title
        }
    }
}
