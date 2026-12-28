public enum RuleScope: UInt8, Codable, Sendable, CaseIterable {
    case exact = 0
    case subtree = 1
    case subdomains = 2
    case wildcard = 3
    case anchoredWildcard = 4
}
