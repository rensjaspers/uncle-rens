import SwiftUI

@main
struct StillhedgeApp: App {
    @UIApplicationDelegateAdaptor private var delegate: AppDelegate
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            content
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            Task { await delegate.environment?.refreshOnActivation() }
        }
    }

    @ViewBuilder private var content: some View {
        if let environment = delegate.environment {
            RootView()
                .environment(environment)
                .environment(environment.settings)
                .environment(environment.protection)
                .environment(environment.filters)
                .environment(environment.categories)
                .environment(environment.activity)
                .environment(environment.blockingCheck)
        } else {
            ContentUnavailableView(
                "Storage is not available", systemImage: "externaldrive.badge.exclamationmark",
                description: Text("Reinstall the app to repair its storage."))
        }
    }
}
