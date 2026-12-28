public struct FilterRule: Hashable, Codable, Sendable {
    public let pattern: String
    public let scope: RuleScope
    public let action: RuleAction
    public let isImportant: Bool

    public init(pattern: String, scope: RuleScope, action: RuleAction, isImportant: Bool = false) {
        self.pattern = pattern
        self.scope = scope
        self.action = action
        self.isImportant = isImportant
    }

    public var text: String {
        exceptionPrefix + anchoredPattern + importantSuffix
    }

    private var exceptionPrefix: String {
        if action == .allow { return "@@" }
        return ""
    }

    private var importantSuffix: String {
        if isImportant { return "$important" }
        return ""
    }

    private var anchoredPattern: String {
        switch scope {
        case .exact: "|\(pattern)^"
        case .subtree, .anchoredWildcard: "||\(pattern)^"
        case .subdomains: "*.\(pattern)^"
        case .wildcard: "\(pattern)^"
        }
    }
}
