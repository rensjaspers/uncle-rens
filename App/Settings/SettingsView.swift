import SwiftUI

struct SettingsView: View {
    private static let sourceCodeURL = URL(string: "https://github.com/rensjaspers/uncle-rens")

    var body: some View {
        NavigationStack {
            List {
                Section {
                    link("DNS server", "network") { ResolverSettingsView() }
                    link("Privacy", "hand.raised") { PrivacySettingsView() }
                }
                Section {
                    link("Import and export", "square.and.arrow.up.on.square") { ConfigurationTransferView() }
                    link("Diagnostics", "stethoscope") { DiagnosticsView() }
                }
                Section {
                    link("Privacy policy", "lock.doc") { PrivacyPolicyView() }
                    link("Licenses", "doc.text") { LicensesView() }
                    if let url = Self.sourceCodeURL { Link(destination: url) { Label("Source code", systemImage: "chevron.left.forwardslash.chevron.right") } }
                }
            }
            .navigationTitle("Settings")
        }
    }

    private func link(
        _ title: LocalizedStringKey, _ symbolName: String, @ViewBuilder destination: () -> some View
    ) -> some View {
        NavigationLink { destination() } label: { Label(title, systemImage: symbolName) }
    }
}
