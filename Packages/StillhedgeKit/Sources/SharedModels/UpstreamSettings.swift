import Foundation

public enum UpstreamSettings: Hashable, Codable, Sendable {
    case system
    case plain(addresses: [String])
    case https(url: URL)
    case tls(hostname: String, port: UInt16)
    case quic(hostname: String, port: UInt16)

    public var bootstrapHostname: String? {
        switch self {
        case .system, .plain: nil
        case .https(let url): normalize(url.host())
        case .tls(let hostname, _), .quic(let hostname, _): normalize(hostname)
        }
    }

    private func normalize(_ hostname: String?) -> String? {
        guard let hostname else { return nil }
        if hostname.hasSuffix(".") { return String(hostname.dropLast()).lowercased() }
        return hostname.lowercased()
    }

    public var isEncrypted: Bool {
        switch self {
        case .system, .plain: false
        case .https, .tls, .quic: true
        }
    }
}
