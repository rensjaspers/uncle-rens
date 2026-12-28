import SharedModels

struct AdblockPatternParser: Sendable {
    struct Pattern: Equatable {
        let text: String
        let scope: RuleScope
    }

    private static let subdomainPrefix = "*."

    private let normalizer = HostnameNormalizer()
    private let addressDetector = IPAddressDetector()

    func parse(_ text: Substring) throws(UnsupportedRuleReason) -> Pattern {
        if text.contains("/") || text.contains("?") || text.contains("=") { throw .urlPath }
        if text.hasPrefix("||") { return try parseDomainAnchored(removeTerminator(from: text.dropFirst(2))) }
        if text.hasPrefix("|") { return try parseStartAnchored(removeTerminator(from: text.dropFirst())) }
        return try parseUnanchored(text)
    }

    func parsePlainHostname(_ hostname: String) -> String? {
        guard hostname.utf8.contains(UInt8(ascii: ".")), !addressDetector.isIPAddress(hostname) else { return nil }
        return normalizer.normalize(hostname)
    }

    private func parseDomainAnchored(_ body: Substring) throws(UnsupportedRuleReason) -> Pattern {
        if body.hasPrefix(Self.subdomainPrefix), !body.dropFirst(2).contains("*") {
            return try makeHostnamePattern(body.dropFirst(2), scope: .subdomains)
        }
        if body.contains("*") { return try makeWildcardPattern(body, scope: .anchoredWildcard) }
        return try makeHostnamePattern(body, scope: .subtree)
    }

    private func parseStartAnchored(_ body: Substring) throws(UnsupportedRuleReason) -> Pattern {
        if body.contains("*") { return try makeWildcardPattern(body, scope: .wildcard) }
        return try makeHostnamePattern(body, scope: .exact)
    }

    private func parseUnanchored(_ text: Substring) throws(UnsupportedRuleReason) -> Pattern {
        let body = removeTerminator(from: text)
        if text.hasPrefix(Self.subdomainPrefix), !body.dropFirst(2).contains("*") {
            return try makeHostnamePattern(body.dropFirst(2), scope: .subdomains)
        }
        if normalizer.normalize(String(body)) != nil { return try makeHostnamePattern(body, scope: .exact) }
        guard body.count < text.count else { throw .ambiguousPattern }
        if body.first == ".", !body.contains("*") { return try makeHostnamePattern(body.dropFirst(), scope: .subdomains) }
        return try makeWildcardPattern("*" + body.drop { $0 == "*" }, scope: .wildcard)
    }

    private func makeHostnamePattern(
        _ hostname: Substring, scope: RuleScope
    ) throws(UnsupportedRuleReason) -> Pattern {
        if addressDetector.isIPAddress(hostname) { throw .ipAddress }
        guard let normalized = normalizer.normalize(String(hostname)) else { throw .invalidHostname }
        guard normalized.contains(".") else { throw .tooBroad }
        return Pattern(text: normalized, scope: scope)
    }

    private func makeWildcardPattern(
        _ body: Substring, scope: RuleScope
    ) throws(UnsupportedRuleReason) -> Pattern {
        guard let normalized = normalizer.normalizePattern(String(body)) else { throw .invalidHostname }
        guard isSpecific(normalized) else { throw .tooBroad }
        return Pattern(text: normalized, scope: scope)
    }

    private func isSpecific(_ pattern: String) -> Bool {
        let literalLabels = pattern.split(separator: ".").filter { !$0.contains("*") }
        let longestLiteral = pattern.split(separator: "*").map(\.count).max() ?? 0
        return literalLabels.count >= 1 && longestLiteral >= 4
    }

    private func removeTerminator(from text: Substring) -> Substring {
        var body = text
        if body.last == "|" { body = body.dropLast() }
        if body.last == "^" { body = body.dropLast() }
        return body
    }
}
