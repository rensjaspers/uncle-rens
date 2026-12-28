import SharedModels

struct DomainLineParser: Sendable {
    private static let subdomainPrefix = "*."

    private let normalizer = HostnameNormalizer()
    private let addressDetector = IPAddressDetector()

    func parse(_ line: Substring) -> ParsedLine {
        let content = line.prefix { $0 != "#" }.split(whereSeparator: \.isWhitespace)
        guard let field = content.first else { return .ignored }
        guard content.count == 1 else { return .unsupported(.ambiguousPattern) }
        if addressDetector.isIPAddress(field) { return .unsupported(.ipAddress) }
        if field.hasPrefix(Self.subdomainPrefix) {
            return makeRule(from: field.dropFirst(Self.subdomainPrefix.count), scope: .subdomains)
        }
        return makeRule(from: field, scope: .exact)
    }

    private func makeRule(from hostname: Substring, scope: RuleScope) -> ParsedLine {
        guard let normalized = normalizer.normalize(String(hostname)) else { return .unsupported(.invalidHostname) }
        guard normalized.contains(".") else { return .unsupported(.tooBroad) }
        return .rules([FilterRule(pattern: normalized, scope: scope, action: .block)])
    }
}
