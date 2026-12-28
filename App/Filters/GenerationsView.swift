import FilterListManager
import SwiftUI

struct GenerationsView: View {
    @Environment(FilterListsModel.self) private var filters

    var body: some View {
        List {
            Section {
                ForEach(filters.generations.generations.reversed()) { makeRow(for: $0) }
            } footer: {
                Text("Go back if an update breaks something. This also restores what you had chosen to block. Automatic updates then wait until you choose Update now.").foregroundStyle(.explanation)
            }
        }
        .navigationTitle("Previous versions")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func makeRow(for generation: FilterGeneration) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(generation.createdAt, format: .dateTime)
                Text("\(generation.ruleCount) rules").font(.caption).foregroundStyle(.explanation)
            }
            Spacer()
            makeStatus(of: generation)
        }
    }

    @ViewBuilder private func makeStatus(of generation: FilterGeneration) -> some View {
        if generation.id == filters.generations.activeID {
            Text("Active").foregroundStyle(.explanation)
        } else {
            Button("Restore") { Task { await filters.restoreGeneration(generation.id) } }
        }
    }
}
