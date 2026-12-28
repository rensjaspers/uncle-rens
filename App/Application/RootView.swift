import SwiftUI

enum AppTab: Hashable {
    case protection
    case blocking
    case activity
    case settings
}

struct RootView: View {
    @Environment(ProtectionModel.self) private var protection
    @Environment(SettingsModel.self) private var settings
    @State private var selectedTab = AppTab.protection

    var body: some View {
        if settings.configuration.hasCompletedOnboarding {
            tabs
        } else {
            OnboardingView()
        }
    }

    private var tabs: some View {
        TabView(selection: $selectedTab) {
            Tab("Protection", systemImage: "checkmark.shield", value: AppTab.protection) {
                ProtectionView { selectedTab = .blocking }
            }
            Tab("Blocking", systemImage: "nosign", value: AppTab.blocking) { BlockingView() }
            Tab("Activity", systemImage: "list.bullet", value: AppTab.activity) { ActivityView() }
            Tab("Settings", systemImage: "gearshape", value: AppTab.settings) { SettingsView() }
        }
        .task { await protection.observeTunnel() }
        .task { await protection.observeSignals() }
        .task(id: protection.state) { await protection.waitForPauseEnd() }
    }
}
