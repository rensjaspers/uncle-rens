import Foundation
import NetworkExtension

struct TunnelNetworkSettingsBuilder: Sendable {
    static let maximumPacketSize = 1500

    private static let remoteAddress = "127.0.0.1"
    private static let ipv4Client = "198.18.53.2"
    private static let ipv4Server = "198.18.53.1"
    private static let ipv4HostMask = "255.255.255.255"
    private static let ipv6Client = "fd53:7469:6c6c:7761::2"
    private static let ipv6Server = "fd53:7469:6c6c:7761::1"
    private static let ipv6HostPrefix: NSNumber = 128

    var serverAddresses: Set<String> { [Self.ipv4Server, Self.ipv6Server] }

    var serverAddressBytes: Set<[UInt8]> {
        var ipv4 = in_addr()
        var ipv6 = in6_addr()
        inet_pton(AF_INET, Self.ipv4Server, &ipv4)
        inet_pton(AF_INET6, Self.ipv6Server, &ipv6)
        return [withUnsafeBytes(of: ipv4) { Array($0) }, withUnsafeBytes(of: ipv6) { Array($0) }]
    }

    func makeSettings(for coverage: TunnelCoverage) -> sending NEPacketTunnelNetworkSettings? {
        switch coverage {
        case .none: nil
        case .bypassing: makeBypassSettings()
        case .filtering: makeFilteringSettings()
        }
    }

    private func makeFilteringSettings() -> sending NEPacketTunnelNetworkSettings {
        let settings = makeBypassSettings()
        let dns = NEDNSSettings(servers: [Self.ipv4Server, Self.ipv6Server])
        dns.matchDomains = [""]
        dns.matchDomainsNoSearch = true
        settings.dnsSettings = dns
        return settings
    }

    private func makeBypassSettings() -> sending NEPacketTunnelNetworkSettings {
        let settings = NEPacketTunnelNetworkSettings(tunnelRemoteAddress: Self.remoteAddress)
        settings.ipv4Settings = makeIPv4Settings()
        settings.ipv6Settings = makeIPv6Settings()
        settings.mtu = NSNumber(value: Self.maximumPacketSize)
        return settings
    }

    private func makeIPv4Settings() -> NEIPv4Settings {
        let settings = NEIPv4Settings(addresses: [Self.ipv4Client], subnetMasks: [Self.ipv4HostMask])
        settings.includedRoutes = [NEIPv4Route(destinationAddress: Self.ipv4Server, subnetMask: Self.ipv4HostMask)]
        return settings
    }

    private func makeIPv6Settings() -> NEIPv6Settings {
        let settings = NEIPv6Settings(addresses: [Self.ipv6Client], networkPrefixLengths: [Self.ipv6HostPrefix])
        settings.includedRoutes = [
            NEIPv6Route(destinationAddress: Self.ipv6Server, networkPrefixLength: Self.ipv6HostPrefix)
        ]
        return settings
    }
}
