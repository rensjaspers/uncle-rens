import Foundation

public struct UpstreamAddressParser: Sendable {
    private static let encryptedPort: UInt16 = 853

    public init() {}

    public func parse(_ text: String) -> UpstreamSettings? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return .system }
        if trimmed.contains("://") { return parseURL(trimmed) }
        let addresses = trimmed.split { $0 == "," || $0.isWhitespace }.map(String.init)
        guard !addresses.isEmpty, addresses.allSatisfy(isIPAddress) else { return nil }
        return .plain(addresses: addresses)
    }

    public func format(_ settings: UpstreamSettings) -> String {
        switch settings {
        case .system: ""
        case .plain(let addresses): addresses.joined(separator: ", ")
        case .https(let url): url.absoluteString
        case .tls(let hostname, let port): "tls://\(hostname)" + formatPort(port)
        case .quic(let hostname, let port): "quic://\(hostname)" + formatPort(port)
        }
    }

    private func parseURL(_ text: String) -> UpstreamSettings? {
        guard let url = URL(string: text), let hostname = url.host(), !hostname.isEmpty else { return nil }
        let port = url.port.flatMap(UInt16.init(exactly:)) ?? Self.encryptedPort
        switch url.scheme?.lowercased() {
        case "https": return .https(url: url)
        case "tls": return .tls(hostname: hostname, port: port)
        case "quic": return .quic(hostname: hostname, port: port)
        default: return nil
        }
    }

    private func formatPort(_ port: UInt16) -> String {
        if port == Self.encryptedPort { return "" }
        return ":\(port)"
    }

    private func isIPAddress(_ text: String) -> Bool {
        var ipv4 = in_addr()
        var ipv6 = in6_addr()
        return inet_pton(AF_INET, text, &ipv4) == 1 || inet_pton(AF_INET6, text, &ipv6) == 1
    }
}
