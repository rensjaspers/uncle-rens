import SwiftUI

struct PrivacyPolicyView: View {
    var body: some View {
        List {
            Text("This app does not collect data about you. There is no account, no analytics, no advertising and no server run by the developer.")
            PolicySection(title: "What stays on your device", paragraphs: [
                "Your settings, your rules and the number of requests per day, for at most 30 days.",
                "The activity log, only if you turn it on. You choose how long it is kept. It is not in backups.",
                "You can delete activity and counts under Settings, Privacy. If you delete the app, its data is gone too."
            ])
            PolicySection(title: "The local VPN profile", paragraphs: [
                "Through this profile the app receives only the names that apps look up, such as example.com. Other traffic does not pass through the app. Nothing goes to a VPN server.",
                "The developer does not sell, use or share any data from the app."
            ])
            PolicySection(title: "Connections the app makes", paragraphs: [
                "Filter lists: when you turn on protection, about once a day and when you update them yourself. The server sees your IP address and which list you download. Built-in lists are at GitHub, GitLab, jsDelivr, AdGuard, OISD and EasyList.",
                "Allowed names go to the DNS server of your network, or to a server you enter yourself. That server sees those names.",
                "The test in Diagnostics looks up www.apple.com and a random name under a blocked domain, only when you tap the button."
            ])
        }
        .navigationTitle("Privacy policy")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct PolicySection: View {
    let title: LocalizedStringResource
    let paragraphs: [LocalizedStringResource]

    var body: some View {
        Section {
            ForEach(paragraphs, id: \.key) { Text($0) }
        } header: {
            Text(title)
        }
    }
}
