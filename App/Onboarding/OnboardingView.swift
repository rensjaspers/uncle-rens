import SwiftUI

struct OnboardingView: View {
    @Environment(SettingsModel.self) private var settings
    @Environment(ProtectionModel.self) private var protection
    @Environment(FilterListsModel.self) private var filters
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        @Bindable var protection = protection
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                header
                if dynamicTypeSize.isAccessibilitySize { actions }
                OnboardingRow(symbolName: "hand.raised", title: "Blocks in your apps", detail: "Many ads and trackers are stopped before they load. Some ads stay, such as those in YouTube. Later you can also block other things, such as gambling.")
                OnboardingRow(symbolName: "iphone", title: "Stays on this device", detail: "Your browsing is not collected, shared or sent to us. There is no account.")
                OnboardingRow(symbolName: "network.badge.shield.half.filled", title: "Uses a local VPN profile", detail: "iOS asks for permission and shows a VPN icon. Your traffic does not go through a VPN server. It does not work together with another VPN or iCloud Private Relay.")
            }
            .padding(28)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .safeAreaInset(edge: .bottom) { if !dynamicTypeSize.isAccessibilitySize { pinnedActions } }
        .presentFailure($protection.failure)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "checkmark.shield.fill").font(.system(size: 56)).foregroundStyle(.green)
                .accessibilityHidden(true)
            Text("Block ads and trackers").font(.largeTitle.bold())
        }
        .padding(.top, 12)
    }

    private var actions: some View {
        VStack(spacing: 12) {
            Button { Task { await turnOn() } } label: {
                BusyLabel(title: "Turn on protection", symbolName: "power", isBusy: protection.isBusy)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(protection.isBusy)
            StableHeight {
                DownloadNote(isDownloading: true)
                DownloadNote(isDownloading: false)
            } content: {
                DownloadNote(isDownloading: protection.isBusy && filters.isUpdating)
            }
            Button("Not now") { Task { await finish() } }.disabled(protection.isBusy)
        }
        .frame(maxWidth: 560)
    }

    private var pinnedActions: some View { actions.padding().frame(maxWidth: .infinity).background(.bar) }

    private func turnOn() async {
        await protection.enable()
        if protection.failure == nil { await finish() }
    }

    private func finish() async {
        await settings.update { $0.hasCompletedOnboarding = true }
    }
}

struct DownloadNote: View {
    let isDownloading: Bool

    var body: some View {
        Text(text).font(.subheadline).foregroundStyle(.explanation).multilineTextAlignment(.center)
    }

    private var text: LocalizedStringResource {
        if isDownloading { return "Downloading the lists. This can take a minute." }
        return "The app then downloads a list of about 5 MB."
    }
}

struct OnboardingRow: View {
    let symbolName: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbolName).font(.title2).foregroundStyle(.tint).frame(width: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.explanation)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
