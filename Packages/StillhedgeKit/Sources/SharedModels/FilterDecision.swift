public enum FilterDecision: Hashable, Sendable {
    case unmatched
    case allowed(RuleMatch)
    case blocked(RuleMatch)

    public var isBlocked: Bool {
        if case .blocked = self { return true }
        return false
    }

    public var match: RuleMatch? {
        switch self {
        case .unmatched: nil
        case .allowed(let match), .blocked(let match): match
        }
    }
}
