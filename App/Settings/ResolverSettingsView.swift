import SharedModels
import SwiftUI

struct ResolverSettingsView: View {
    @Environment(SettingsModel.self) private var settings

    var body: some View {
        Form {
            ResolverAddressSection(
                title: "DNS server", current: settings.configuration.upstream,
                footer: "Leave empty to use the DNS server of your network. You can enter IP addresses, or an address that starts with https://, tls:// or quic://.",
                rejection: "Enter an IP address, or an address that starts with https://, tls:// or quic://.",
                save: { upstream in await settings.update { $0.upstream = upstream } })
            if settings.configuration.upstream != .system { fallback }
        }
        .navigationTitle("DNS server")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var fallback: some View {
        Section {
            SettingToggle("Use the network when it fails", \.fallsBackToNetworkResolver)
        } footer: {
            Text("If your server does not answer, the DNS server of your network gets the request. That keeps you online, but your network can then see the domain.").foregroundStyle(.explanation)
        }
    }
}

struct ResolverAddressSection: View {
    let title: LocalizedStringKey
    let current: UpstreamSettings
    let footer: LocalizedStringKey
    let rejection: LocalizedStringKey
    let save: (UpstreamSettings) async -> Void
    @State private var text = ""
    @State private var isInvalid = false

    private let parser = UpstreamAddressParser()

    var body: some View {
        Section {
            TextField("Network default", text: $text)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .onSubmit { submit() }
            Button("Save") { submit() }.disabled(text == parser.format(current))
            if isInvalid { Text(rejection).foregroundStyle(.red) }
        } header: {
            Text(title)
        } footer: {
            Text(footer).foregroundStyle(.explanation)
        }
        .onAppear { text = parser.format(current) }
    }

    private func submit() {
        guard let upstream = parser.parse(text) else {
            isInvalid = true
            return
        }
        isInvalid = false
        Task { await save(upstream) }
    }
}

struct SettingToggle: View {
    @Environment(SettingsModel.self) private var settings
    private let title: LocalizedStringKey
    private let keyPath: WritableKeyPath<AppConfiguration, Bool> & Sendable

    init(_ title: LocalizedStringKey, _ keyPath: WritableKeyPath<AppConfiguration, Bool> & Sendable) {
        self.title = title
        self.keyPath = keyPath
    }

    var body: some View {
        Toggle(title, isOn: Binding(get: { settings.configuration[keyPath: keyPath] }, set: { change(to: $0) }))
    }

    private func change(to value: Bool) {
        Task { await settings.update { $0[keyPath: keyPath] = value } }
    }
}
