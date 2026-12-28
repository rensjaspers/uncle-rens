import FilteringCore
import SharedModels
import SwiftUI

struct ActivityView: View {
    @Environment(ActivityModel.self) private var activity
    @Environment(SettingsModel.self) private var settings
    @State private var selectedEvent: ActivityEvent?
    @State private var filter = ActivityFilter()

    private var visibleEvents: [ActivityEvent] { filter.apply(to: activity.events) }

    var body: some View {
        NavigationStack {
            Group {
                if settings.configuration.isActivityLogEnabled || !activity.events.isEmpty {
                    log
                } else {
                    disabledState
                }
            }
            .navigationTitle("Activity")
            .task { await activity.refresh() }
        }
    }

    private var disabledState: some View {
        ContentUnavailableView {
            Label("Activity log is off", systemImage: "eye.slash")
        } description: {
            Text("Turn it on to see which domains your apps contact. The log stays on this device and is deleted automatically.").foregroundStyle(.explanation)
        } actions: {
            Button("Turn on activity log") { turnOnLog() }
                .buttonStyle(.borderedProminent)
        }
    }

    private var log: some View {
        List {
            if !settings.configuration.isActivityLogEnabled { stoppedNotice }
            ForEach(visibleEvents) { event in
                Button { selectedEvent = event } label: { ActivityRow(event: event) }
                    .buttonStyle(.plain)
                    .swipeActions { ActivityRuleButton(event: event) }
            }
        }
        .overlay { if visibleEvents.isEmpty { emptyState } }
        .searchable(text: $filter.searchText, prompt: "Search domains")
        .refreshable { await activity.refresh() }
        .toolbar { filterMenu }
        .sheet(item: $selectedEvent) { ActivityDetailView(event: $0) }
    }

    private var stoppedNotice: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("Activity log is off", systemImage: "eye.slash").font(.headline)
            Text("New requests are not added. You see what was logged before.").foregroundStyle(.explanation)
            Button("Turn on activity log") { turnOnLog() }
        }
    }

    private func turnOnLog() {
        Task { await settings.update { $0.isActivityLogEnabled = true } }
    }

    @ViewBuilder private var emptyState: some View {
        if activity.events.isEmpty {
            ContentUnavailableView(
                "No activity yet", systemImage: "list.bullet",
                description: Text("Domains appear here while protection is on.").foregroundStyle(.explanation))
        } else {
            ContentUnavailableView.search
        }
    }

    private var filterMenu: some View {
        Picker("Filter", systemImage: "line.3.horizontal.decrease", selection: $filter.scope) {
            Text("All").tag(ActivityFilter.Scope.all)
            Text("Blocked").tag(ActivityFilter.Scope.blocked)
            Text("Allowed").tag(ActivityFilter.Scope.allowed)
        }
        .pickerStyle(.menu)
    }
}

struct ActivityRow: View {
    let event: ActivityEvent

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: event.outcome.symbolName).foregroundStyle(event.outcome.tint).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(HostnameNormalizer().makeDisplayName(for: event.hostname)).lineLimit(2)
                Text(event.outcome.title).font(.caption).foregroundStyle(.explanation)
            }
            Spacer(minLength: 8)
            Text(event.date, format: .dateTime.hour().minute().second()).font(.caption).monospacedDigit()
                .foregroundStyle(.explanation)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

struct ActivityRuleButton: View {
    @Environment(FilterListsModel.self) private var filters
    let event: ActivityEvent

    var body: some View {
        if event.outcome == .blocked {
            Button("Allow", systemImage: "checkmark") { setAction(.allow) }.tint(.green)
        } else {
            Button("Block", systemImage: "nosign") { setAction(.block) }.tint(.red)
        }
    }

    private func setAction(_ action: RuleAction) {
        Task { await filters.setAction(action, for: event.hostname) }
    }
}

struct ActivityDetailView: View {
    @Environment(FilterListsModel.self) private var filters
    @Environment(SettingsModel.self) private var settings
    @Environment(\.dismiss) private var dismiss
    let event: ActivityEvent

    var body: some View {
        NavigationStack {
            List {
                Section { details }
                Section { ruleButton } footer: {
                    Text("Your choice also applies to all subdomains. iOS does not reveal which app made this request.").foregroundStyle(.explanation)
                }
            }
            .navigationTitle(event.hostname)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }

    @ViewBuilder private var details: some View {
        LabeledContent("Result") { Text(event.outcome.title).foregroundStyle(.explanation) }
        LabeledContent("Time") { Text(event.date, format: .dateTime).foregroundStyle(.explanation) }
        if let rule = event.rule { LabeledContent("Rule") { Text(verbatim: rule).foregroundStyle(.explanation) } }
        if let listID = event.listID { LabeledContent("Filter list") { Text(verbatim: makeListName(listID)).foregroundStyle(.explanation) } }
        if let name = event.canonicalName { LabeledContent("Hidden tracker") { Text(verbatim: name).foregroundStyle(.explanation) } }
    }

    @ViewBuilder private var ruleButton: some View {
        if event.outcome == .blocked {
            Button("Always allow") { setAction(.allow) }
        } else {
            Button("Always block", role: .destructive) { setAction(.block) }
        }
    }

    private func makeListName(_ id: String) -> String {
        filters.catalog.findName(forListID: id, configuration: settings.configuration)
            ?? String(localized: "Your rules")
    }

    private func setAction(_ action: RuleAction) {
        Task {
            await filters.setAction(action, for: event.hostname)
            dismiss()
        }
    }
}
