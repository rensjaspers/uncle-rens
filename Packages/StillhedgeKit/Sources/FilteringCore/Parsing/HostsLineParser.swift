import SharedModels

struct HostsLineParser: Sendable {
    private static let localNames: Set<String> = [
        "localhost", "localhost.localdomain", "local", "broadcasthost", "ip6-localhost", "ip6-loopback",
        "ip6-localnet", "ip6-mcastprefix", "ip6-allnodes", "ip6-allrouters", "ip6-allhosts", "0.0.0.0"
    ]

    private let normalizer = HostnameNormalizer()
    private let addressDetector = IPAddressDetector()

    func parse(_ line: Substring) -> ParsedLine {
        let content = line.prefix { $0 != "#" }
        let fields = content.split { $0 == " " || $0 == "\t" }
        guard let address = fields.first else { return .ignored }
        guard addressDetector.isIPAddress(address), fields.count > 1 else { return .unsupported(.ambiguousPattern) }
        let hostnames = fields.dropFirst().filter { !Self.localNames.contains(String($0)) }
        if hostnames.isEmpty { return .ignored }
        guard addressDetector.isBlockingAddress(address) else { return .unsupported(.redirect) }
        return makeRules(from: hostnames)
    }

    private func makeRules(from hostnames: [Substring]) -> ParsedLine {
        let normalized = hostnames.compactMap { normalizer.normalize(String($0)) }
        guard normalized.count == hostnames.count else { return .unsupported(.invalidHostname) }
        guard normalized.allSatisfy({ $0.contains(".") }) else { return .unsupported(.tooBroad) }
        return .rules(normalized.map { FilterRule(pattern: $0, scope: .exact, action: .block) })
    }
}
