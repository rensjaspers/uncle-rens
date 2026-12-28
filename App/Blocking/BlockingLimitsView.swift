import SwiftUI

struct BlockingLimitsView: View {
    private static let safariBlockerURL = URL(string: "https://apps.apple.com/app/id6745342698")

    @Environment(SettingsModel.self) private var settings

    var body: some View {
        List {
            Section("How it works") {
                ExplanationRow(symbolName: "list.bullet.rectangle", title: "Known addresses are stopped", detail: "Apps and websites load ads and trackers from internet addresses. If an address is on a list you turned on, this app does not let it load.")
                ExplanationRow(symbolName: "iphone", title: "In apps and browsers", detail: "This works on Wi-Fi and cellular, but only on this device.")
                ExplanationRow(symbolName: "lock", title: "Private", detail: "This app sees which addresses are requested, not what you read or type. The check happens on this device.")
            }
            Section("Still visible or not blocked") {
                ExplanationRow(symbolName: "play.rectangle", title: "Ads in YouTube and social media", detail: "These ads come from the same address as the videos and posts. Blocking them would also block the app.")
                ExplanationRow(symbolName: "rectangle.dashed", title: "Empty spaces and cookie messages", detail: "This app does not change web pages. For Safari you can also install the free app uBlock Origin Lite.")
                if let url = Self.safariBlockerURL { Link(destination: url) { Label("uBlock Origin Lite in the App Store", systemImage: "arrow.up.right.square") } }
                ExplanationRow(symbolName: "arrow.triangle.branch", title: "Apps that go around this app", detail: "Some apps and browsers look up addresses in their own way.")
                privateRelay
                ExplanationRow(symbolName: "sparkle.magnifyingglass", title: "New or unknown websites", detail: "The lists are updated about once a day, but they are never complete. Stay careful with links and messages.")
            }
            Section("Something stopped working?") {
                ExplanationRow(symbolName: "pause.circle", title: "Pause protection", detail: "Does it work during a pause? Then this app blocked something it needs.")
                NavigationLink { UserRulesView() } label: { Label("Always allow a website", systemImage: "checkmark.circle") }
            }
        }
        .navigationTitle("What this app does")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder private var privateRelay: some View {
        if settings.configuration.allowsPrivateRelay {
            ExplanationRow(symbolName: "icloud", title: "iCloud Private Relay", detail: "You allowed Private Relay in Settings. Safari can then go around this app.")
        } else {
            ExplanationRow(symbolName: "icloud", title: "iCloud Private Relay", detail: "Safari can go around this app with Private Relay. That is why this app tries to block it while protection is on or paused. You can change this in Settings.")
        }
    }
}

struct ExplanationRow: View {
    let symbolName: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbolName).font(.title2).foregroundStyle(.explanation).frame(width: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(detail).foregroundStyle(.explanation)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
