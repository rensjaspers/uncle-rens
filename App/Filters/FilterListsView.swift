import SharedModels
import SwiftUI
import UniformTypeIdentifiers

struct FilterListsView: View {
    @Environment(FilterListsModel.self) private var filters
    @State private var isAddingList = false
    @State private var isImportingFile = false

    var body: some View {
        @Bindable var filters = filters
        List {
            updateSection
            ForEach(FilterCategory.allCases, id: \.self) { makeCategorySection($0) }
            customSection
            Section { NavigationLink("Previous versions") { GenerationsView() } }
        }
        .navigationTitle("Filter lists")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $isAddingList) { AddFilterListView() }
        .fileImporter(isPresented: $isImportingFile, allowedContentTypes: [.plainText, .data]) { importFile($0) }
        .task { await filters.refresh() }
        .presentFailure($filters.failure)
    }

    private func makeCategorySection(_ category: FilterCategory) -> some View {
        let listIDs = filters.catalog.findListIDs(in: category)
        return Section {
            ForEach(filters.sources.filter { listIDs.contains($0.id) }) { FilterListRow(source: $0) }
        } header: {
            Text(category.title)
        } footer: {
            if category == .adsAndTrackers {
                Text("One list is enough for most people. More lists mostly overlap and can break apps.").foregroundStyle(.explanation)
            }
        }
    }

    private var updateSection: some View {
        Section {
            Button { Task { await filters.updateNow() } } label: {
                HStack {
                    Text("Update now")
                    Spacer()
                    ProgressView().opacity(filters.isUpdating ? 1 : 0).accessibilityHidden(!filters.isUpdating)
                }
            }
            .disabled(filters.isUpdating)
        } footer: {
            StableHeight {
                UpdateFooter(date: nil)
                UpdateFooter(date: .now.addingTimeInterval(-3_540))
            } content: {
                UpdateFooter(date: filters.lastCheckedAt)
            }
        }
    }

    private var customSection: some View {
        Section("Your lists") {
            ForEach(filters.sources.filter { $0.kind != .builtIn }) { FilterListRow(source: $0) }
            Button("Add from web address", systemImage: "link") { isAddingList = true }
            Button("Import file", systemImage: "doc.badge.plus") { isImportingFile = true }
        }
    }

    private func importFile(_ result: Result<URL, any Error>) {
        guard case .success(let url) = result else { return }
        Task { await filters.importList(from: url) }
    }
}

struct UpdateFooter: View {
    let date: Date?

    var body: some View {
        text.foregroundStyle(.explanation).frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder private var text: some View {
        if let date {
            Text("Last checked \(date, format: .relative(presentation: .named)).")
        } else {
            Text("Not checked yet.")
        }
    }
}

struct FilterListRow: View {
    @Environment(FilterListsModel.self) private var filters
    @Environment(SettingsModel.self) private var settings
    let source: FilterListSource

    var body: some View {
        NavigationLink { FilterListDetailView(source: source) } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: source.name)
                    Text("\(state?.ruleCount ?? 0) rules").font(.caption).foregroundStyle(.explanation)
                        .opacity(hasRules ? 1 : 0).accessibilityHidden(!hasRules)
                }
                Spacer()
                if state?.lastFailure != nil {
                    Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
                        .accessibilityLabel("Update failed")
                }
                Text(isEnabled ? "On" : "Off").foregroundStyle(.explanation)
            }
        }
    }

    private var state: FilterListState? { filters.states[source.id] }
    private var hasRules: Bool { (state?.ruleCount ?? 0) > 0 }
    private var isEnabled: Bool { settings.configuration.enabledListIDs.contains(source.id) }
}

struct FilterListDetailView: View {
    @Environment(FilterListsModel.self) private var filters
    @Environment(SettingsModel.self) private var settings
    @Environment(\.dismiss) private var dismiss
    let source: FilterListSource
    @State private var isConfirmingRemoval = false
    @State private var isRemovalIncomplete = false

    var body: some View {
        List {
            Section { Toggle("Use this list", isOn: isEnabled).disabled(filters.isUpdating || !filters.sources.contains(source)) }
            Section { metadata }
            if let report = state?.report, report.unsupportedRuleCount > 0 { UnsupportedRulesSection(report: report) }
            if source.kind != .builtIn { removalSection }
        }
        .navigationTitle(source.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var removalSection: some View {
        Section {
            Button("Remove list", role: .destructive) { isConfirmingRemoval = true }
                .confirmationDialog("Remove “\(source.name)”?", isPresented: $isConfirmingRemoval, titleVisibility: .visible) {
                    Button("Remove", role: .destructive) { remove() }
                }
        } footer: {
            if isRemovalIncomplete {
                Text("The list is not removed completely yet. Tap “Remove list” to try again.").foregroundStyle(.explanation)
            }
        }
    }

    @ViewBuilder private var metadata: some View {
        if let state {
            LabeledContent("Rules") { Text(state.ruleCount, format: .number).foregroundStyle(.explanation) }
            LabeledContent("Size") { Text(Int64(state.byteCount), format: .byteCount(style: .file)).foregroundStyle(.explanation) }
            if let date = state.lastUpdatedAt { LabeledContent("Updated") { Text(date, format: .dateTime).foregroundStyle(.explanation) } }
            if let failure = state.lastFailure { Text(FailureDescriber().describe(failure)).foregroundStyle(.orange) }
        }
        if let license = source.license { LabeledContent("License") { Text(verbatim: license).foregroundStyle(.explanation) } }
        if let homepage = source.homepage { Link("Website", destination: homepage) }
        if let url = source.urls.first { Text(verbatim: url.absoluteString).font(.footnote).textSelection(.enabled) }
    }

    private var state: FilterListState? { filters.states[source.id] }

    private var isEnabled: Binding<Bool> {
        Binding(get: { settings.configuration.enabledListIDs.contains(source.id) }, set: { value in
            Task { await filters.setEnabled(value, listID: source.id) }
        })
    }

    private func remove() {
        Task {
            if await filters.removeList(source) { return dismiss() }
            isRemovalIncomplete = !filters.sources.contains(source)
        }
    }
}

struct UnsupportedRulesSection: View {
    let report: ParseReport

    var body: some View {
        Section {
            ForEach(reasons, id: \.self) { reason in
                LabeledContent {
                    Text(report.unsupportedCounts[reason] ?? 0, format: .number).foregroundStyle(.explanation)
                } label: {
                    Text(reason.explanation)
                }
            }
        } header: {
            Text("Skipped rules")
        } footer: {
            Text("These rules cannot work with DNS blocking. They are skipped, so they never block too much.").foregroundStyle(.explanation)
        }
    }

    private var reasons: [UnsupportedRuleReason] {
        UnsupportedRuleReason.allCases.filter { report.unsupportedCounts[$0] != nil }
    }
}
