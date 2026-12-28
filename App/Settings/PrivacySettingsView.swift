import SharedModels
import SwiftUI

struct PrivacySettingsView: View {
    @Environment(SettingsModel.self) private var settings
    @Environment(ActivityModel.self) private var activity
    @State private var isConfirmingDeletion = false

    var body: some View {
        @Bindable var activity = activity
        Form {
            activitySection
            Section {
                SettingToggle("Find hidden trackers", \.inspectsCanonicalNames)
            } footer: {
                Text("Also blocks trackers that hide behind a domain of the website you visit.").foregroundStyle(.explanation)
            }
            Section {
                SettingToggle("Ask browsers to use this app", \.signalsLocalFiltering)
                SettingToggle("Allow iCloud Private Relay", \.allowsPrivateRelay)
            } footer: {
                StableHeight {
                    PrivateRelayExplanation(isAllowed: true)
                    PrivateRelayExplanation(isAllowed: false)
                } content: {
                    PrivateRelayExplanation(isAllowed: settings.configuration.allowsPrivateRelay)
                }
            }
        }
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
        .presentFailure($activity.failure)
    }

    private var activitySection: some View {
        Section {
            SettingToggle("Activity log", \.isActivityLogEnabled)
            Picker("Keep activity", selection: retentionDays) {
                ForEach(AppConfiguration.retentionDayOptions, id: \.self) { Text("\($0) days").tag($0) }
            }
            deletionButton
        } footer: {
            Text("The log contains the domains your apps contact. It never leaves this device.").foregroundStyle(.explanation)
        }
    }

    private var deletionButton: some View {
        Button("Delete activity and counts", role: .destructive) { isConfirmingDeletion = true }
            .confirmationDialog("Delete all activity and counts?", isPresented: $isConfirmingDeletion, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { Task { await activity.clear() } }
            }
    }

    private var retentionDays: Binding<Int> {
        Binding(get: { settings.configuration.retentionDays }, set: { days in
            Task {
                await settings.update { $0.retentionDays = days }
                activity.removeExpired()
            }
        })
    }
}

struct PrivateRelayExplanation: View {
    let isAllowed: Bool

    var body: some View {
        Text(explanation).foregroundStyle(.explanation).frame(maxWidth: .infinity, alignment: .leading)
    }

    private var explanation: LocalizedStringResource {
        if isAllowed { return "You allow Private Relay. Safari can then go around this app." }
        return "With iCloud Private Relay, Safari can go around this app. That is why this app tries to block Private Relay while protection is on or paused. iOS may show a message about this."
    }
}
