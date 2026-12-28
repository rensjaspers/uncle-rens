import Foundation

public struct BlockingProbe: Sendable {
    private static let prefix = "stillhedge-check-"

    public init() {}

    public func makeHostname(under domain: String) -> String {
        "\(Self.prefix)\(UUID().uuidString.lowercased()).\(domain)"
    }

    public func recognizes(_ hostname: String) -> Bool {
        guard hostname.hasPrefix(Self.prefix) else { return false }
        return UUID(uuidString: String(hostname.dropFirst(Self.prefix.count).prefix { $0 != "." })) != nil
    }
}
