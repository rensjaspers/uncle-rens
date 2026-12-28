import SwiftUI

struct ProtectionIssues: View {
    @Environment(FilterListsModel.self) private var filters

    var body: some View {
        VStack(spacing: 12) {
            if filters.hasMissingList {
                IssueRow(
                    title: "A filter list could not be loaded", detail: "It does not block anything yet. Try again.",
                    symbolName: "arrow.clockwise") { FilterListsView() }
            }
            if filters.hasOutdatedList {
                IssueRow(
                    title: "A filter list could not be updated", detail: "The previous version is kept.",
                    symbolName: "arrow.clockwise") { FilterListsView() }
            }
        }
    }
}

struct IssueRow<Destination: View>: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let symbolName: String
    @ViewBuilder let destination: Destination

    var body: some View {
        NavigationLink {
            destination
        } label: {
            HStack(spacing: 14) {
                Image(systemName: symbolName).font(.title3).foregroundStyle(.orange).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.headline)
                    Text(detail).font(.subheadline).foregroundStyle(.explanation)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.forward").foregroundStyle(.tertiary).accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading)
            .padding()
            .applyCardBackground()
        }
        .buttonStyle(.plain)
    }
}
